import SwiftUI
import UIKit

struct MessageComposerView: View {
    @State private var draft = ""
    @State private var topic = "general chat"
    @State private var isComposing = false
    @GestureState private var dragOffset: CGFloat = 0

    let suggestedTopic: String
    let allowsTopicEditing: Bool
    let onSend: (_ text: String, _ topic: String) -> Void

    var body: some View {
        // Keep one editor and its draft alive across expansion and dismissal.
        ComposerFields(
            draft: $draft, topic: $topic, isComposing: $isComposing,
            isExpanded: isComposing, allowsTopicEditing: allowsTopicEditing,
            onSend: onSend
        )
        .frame(maxWidth: .infinity)
        .background {
            if isComposing {
                UnevenRoundedRectangle(
                    topLeadingRadius: 28,
                    bottomLeadingRadius: 0,
                    bottomTrailingRadius: 0,
                    topTrailingRadius: 28
                )
                .fill(.white)
                .ignoresSafeArea(.container, edges: .bottom)
                .shadow(color: .black.opacity(0.08), radius: 12, y: -4)
                .transition(.move(edge: .bottom))
            }
        }
        .overlay(alignment: .top) {
            if isComposing {
                Capsule()
                    .fill(.gray)
                    .frame(width: 36, height: 5)
                    .frame(maxWidth: .infinity)
                    .frame(height: 28)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 4)
                            .updating($dragOffset) { value, offset, _ in
                                offset = max(0, value.translation.height)
                            }
                            .onEnded { value in
                                if value.translation.height > 35
                                    || value.predictedEndTranslation.height > 80 {
                                    isComposing = false
                                }
                            }
                    )
                    .accessibilityLabel("Close composer")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { isComposing = false }
            }
        }
        .offset(y: dragOffset)
        .animation(.snappy, value: isComposing)
        .animation(.snappy, value: dragOffset)
        .onChange(of: suggestedTopic, initial: true) { _, value in
            topic = value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "general chat" : value
        }
    }
}

private struct ComposerFields: View {
    @Binding var draft: String
    @Binding var topic: String
    @Binding var isComposing: Bool

    let isExpanded: Bool
    let allowsTopicEditing: Bool
    let onSend: (_ text: String, _ topic: String) -> Void

    private enum Field: Hashable {
        case topic
        case message
    }

    @FocusState private var focusedField: Field?

    var body: some View {
        VStack(spacing: 8) {
            if isExpanded {
                HStack(spacing: 8) {
                    Text("Topic")
                        .font(.subheadline.weight(.semibold))

                    Text(topic.isEmpty ? "general chat" : topic)
                        .lineLimit(1)
                        .hidden()
                        .frame(minWidth: 60)
                        .overlay {
                            TextField("Topic", text: $topic)
                                .textFieldStyle(.plain)
                                .focused($focusedField, equals: .topic)
                                .disabled(!allowsTopicEditing)
                                .accessibilityLabel("Topic")
                                .onSubmit { focusedField = .message }
                        }
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Color(.systemGray5), in: Capsule())

                    Spacer(minLength: 0)
                    Button("Done") { isComposing = false }
                }
            }

            HStack(spacing: 8) {
                Button(action: { /* attach action */ }) {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .semibold))
                        .padding(.vertical, 8)
                        .padding(.horizontal, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .background(liquidGlassOverlay)
                        .clipShape(Capsule())
                }
                .accessibilityLabel("Attach")

                HStack {
                    if isExpanded {
                        TextField("Message", text: $draft, axis: .vertical)
                            .textFieldStyle(.plain)
                            .lineLimit(1...4)
                            .focused($focusedField, equals: .message)
                    } else {
                        // Activate the sheet before focusing an editor, avoiding two keyboards.
                        Button {
                            isComposing = true
                        } label: {
                            Text(draft.isEmpty ? "Message" : draft)
                                .foregroundStyle(draft.isEmpty ? .secondary : .primary)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Message")
                        .accessibilityHint("Opens the message composer")
                    }

                    Button(action: { /* voice memo action */ }) {
                        Image(systemName: "waveform")
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Voice message")
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
                .background(.ultraThinMaterial, in: Capsule())
                .background(liquidGlassOverlay)
                .clipShape(Capsule())

                if isExpanded {
                    Button(action: sendIfAllowed) {
                        Image(systemName: "paperplane.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .padding(8)
                    }
                    .disabled(!canSend)
                    .accessibilityLabel("Send message")
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, isExpanded ? 28 : 8)
        .padding(.bottom, 8)
        .task(id: isExpanded) {
            focusedField = isExpanded ? .message : nil
            guard isExpanded else { return }

            // Keyboard dismissal (including a downward swipe on the feed)
            // also ends composing instead of leaving an empty panel open.
            for await _ in NotificationCenter.default.notifications(named: UIResponder.keyboardDidHideNotification) {
                guard !Task.isCancelled else { return }
                isComposing = false
            }
        }
        .onKeyPress(.return, phases: .down) { press in
            guard isExpanded, focusedField == .message else { return .ignored }
            if press.modifiers.contains(.shift) {
                draft.append("\n")
            } else {
                sendIfAllowed()
            }
            return .handled
        }
        .onKeyPress(.escape) {
            guard isExpanded else { return .ignored }
            isComposing = false
            return .handled
        }
    }

    private var canSend: Bool {
        !draft.isEmpty && !topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func sendIfAllowed() {
        guard canSend else { return }
        let text = draft
        let destination = topic
        draft = ""
        isComposing = false
        onSend(text, destination)
    }

    private var liquidGlassOverlay: some View {
        Capsule()
            .fill(.thinMaterial)
            .overlay(
                Capsule()
                    .strokeBorder(Color.white.opacity(0.15), lineWidth: 0.5)
            )
            .shadow(color: Color.black.opacity(0.12), radius: 10, x: 0, y: 6)
    }
}
