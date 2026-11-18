import SwiftUI

struct MessageComposerView: View {
    @State private var draft = ""
    @State private var newTopic = ""
    @FocusState private var isComposing: Bool
    let showsTopicField: Bool
    struct Actions {
        let isComposing: () -> Bool
        let setComposing: (Bool) -> Void
        let appendNewline: () -> Void
        let submit: () -> Void
    }

    let onActionsChange: (Actions?) -> Void
    let onSend: (_ text: String, _ topic: String) -> Void

    var body: some View {
        VStack(spacing: 8) {
            if showsTopicField {
                // New topic field above the capsule when in channel feed mode
                TextField("Topic", text: $newTopic)
                    .textFieldStyle(.roundedBorder)
                    .padding(.horizontal, 4)
            }
            HStack(spacing: 8) {
                // Plus capsule
                Button(action: { /* attach action */ }) {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .semibold))
                        .padding(.vertical, 8)
                        .padding(.horizontal, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .background(liquidGlassOverlay)
                        .clipShape(Capsule())
                }

                // Floating glass capsule text field
                HStack {
                    TextField("Message", text: $draft, axis: .vertical)
                        .textFieldStyle(.plain)
                        .padding(.vertical, 10)
                        .focused($isComposing)
                    Spacer(minLength: 8)
                    Button(action: { /* voice memo action */ }) {
                        Image(systemName: "waveform")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 12)
                .background(.ultraThinMaterial, in: Capsule())
                .background(liquidGlassOverlay)
                .clipShape(Capsule())
                .contentShape(Rectangle())
                .onTapGesture { isComposing = true }

                if isComposing {
                    Button(action: sendIfAllowed) {
                        Image(systemName: "paperplane.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .padding(8)
                    }
                    .disabled(!canSend)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
        }
        .padding(.top, 8)
        .animation(.snappy, value: isComposing)
        .onAppear {
            onActionsChange(Actions(
                isComposing: { isComposing },
                setComposing: { isComposing = $0 },
                appendNewline: { draft.append("\n") },
                submit: sendIfAllowed
            ))
        }
        .onDisappear { onActionsChange(nil) }
    }

    private var canSend: Bool {
        !draft.isEmpty && (!showsTopicField || !newTopic.isEmpty)
    }

    private func sendIfAllowed() {
        guard canSend else { return }
        let text = draft
        draft = ""
        isComposing = false
        onSend(text, newTopic)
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
