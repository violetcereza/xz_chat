import SwiftUI

struct MessageComposerView: View {
    @State private var draft = ""
    @State private var draftTopic: String?
    @State private var isEditingTopic = false
    @FocusState private var isMessageFocused: Bool
    @Binding var isExternallyFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    let suggestedTopic: String
    let onSend: (_ text: String, _ topic: String) -> Void

    init(suggestedTopic: String, isExternallyFocused: Binding<Bool>, onSend: @escaping (_ text: String, _ topic: String) -> Void) {
        self._isExternallyFocused = isExternallyFocused
        self.suggestedTopic = suggestedTopic
        self.onSend = onSend
    }

    private var topic: String { draftTopic ?? normalizedTopic(suggestedTopic) }
    private var showsTopic: Bool { isMessageFocused || !draft.isEmpty || isEditingTopic }
    private var canSend: Bool { !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var composerGlass: Glass {
        .regular.tint(colorScheme == .dark ? .black.opacity(0.2) : .white.opacity(0.12))
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            // Visual placeholders until attachment and recording actions are implemented.
            Image(systemName: "plus")
                .font(.title2)
                .frame(width: 44, height: 44)
                .glassEffect(composerGlass, in: Circle())
                .accessibilityHidden(true)

            VStack(spacing: 0) {
                if showsTopic {
                    ComposerTopicBanner(topic: topic) {
                        pinTopic()
                        isEditingTopic = true
                        isMessageFocused = false
                    }
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
                messageField
            }
            .glassEffect(composerGlass.interactive(), in: RoundedRectangle(cornerRadius: 22))

            if canSend {
                Button { send() } label: {
                    Image(systemName: "arrow.up")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(Color.accentColor, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Send message")
                .transition(reduceMotion ? .opacity : .scale(scale: 0.5).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .smooth(duration: 0.25), value: showsTopic)
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .smooth(duration: 0.25), value: canSend)
        .onChange(of: isMessageFocused) { _, focused in
            if focused {
                pinTopic()
            } else {
                releaseTopicIfIdle()
            }
            isExternallyFocused = focused
        }
        .onChange(of: draft) { _, value in
            if !value.isEmpty { pinTopic() }
            releaseTopicIfIdle()
        }
        .onChange(of: isExternallyFocused) { _, value in
            isMessageFocused = value
        }
        .sheet(isPresented: $isEditingTopic, onDismiss: {
            isMessageFocused = true
        }) {
            ComposerTopicEditor(topic: topic) { value in
                draftTopic = normalizedTopic(value)
            }
            .presentationDetents([.height(180)])
            .presentationDragIndicator(.visible)
        }
    }

    private var messageField: some View {
        HStack(alignment: .bottom, spacing: 0) {
            TextField("Message", text: $draft, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.body)
                .lineLimit(1...5)
                .focused($isMessageFocused)
                .padding(.vertical, 11)
                .padding(.leading, 16)
                .padding(.trailing, canSend ? 16 : 0)
                .frame(maxWidth: .infinity, minHeight: 44)
                .onKeyPress(.return, phases: .down) { press in
                    // Let the editor insert Shift-Return at the current selection.
                    guard !press.modifiers.contains(.shift) else { return .ignored }
                    send()
                    return .handled
                }
                .onKeyPress(.escape) {
                    isMessageFocused = false
                    return .handled
                }

            if !canSend {
                Image(systemName: "mic")
                    .font(.title2)
                    .frame(width: 44, height: 44)
                    .accessibilityHidden(true)
            }
        }
    }

    private func pinTopic() {
        if draftTopic == nil { draftTopic = normalizedTopic(suggestedTopic) }
    }

    private func releaseTopicIfIdle() {
        if !isMessageFocused && draft.isEmpty && !isEditingTopic {
            draftTopic = nil
        }
    }

    private func normalizedTopic(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "general chat" : trimmed
    }

    private func send() {
        guard canSend else { return }
        onSend(draft, topic)
        draft = ""
        draftTopic = nil
        if isMessageFocused { pinTopic() }
    }
}

struct MessageComposerView_Previews: PreviewProvider {
    static var previews: some View {
        ConversationPreview.previews
    }
}
