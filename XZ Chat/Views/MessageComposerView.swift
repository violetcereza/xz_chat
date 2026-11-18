import SwiftUI
import UIKit

struct MessageComposerView: View {
    @State private var draft = ""
    @State private var topic = "general chat"
    @State private var isComposing = false

    let suggestedTopic: String
    let allowsTopicEditing: Bool
    let onSend: (_ text: String, _ topic: String) -> Void

    var body: some View {
        CollapsedRow(
            draft: draft,
            onTapCompose: { isComposing = true },
            onAttach: { /* attach action */ },
            onVoice: { isComposing = true }
        )
        .onChange(of: suggestedTopic, initial: true) { _, value in
            topic = value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "general chat" : value
        }
        .sheet(isPresented: $isComposing) {
            ExpandedSheet(
                draft: $draft,
                topic: $topic,
                allowsTopicEditing: allowsTopicEditing,
                onCancel: { isComposing = false },
                onSend: { text, topic in
                    isComposing = false
                    onSend(text, topic)
                }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }
}

private struct CollapsedRow: View {
    let draft: String
    let onTapCompose: () -> Void
    let onAttach: () -> Void
    let onVoice: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            // Attach
            Button(action: onAttach) {
                Image(systemName: "plus")
                    .font(.system(size: 16, weight: .semibold))
                    .padding(.vertical, 8)
                    .padding(.horizontal, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlayGlass()
            }
            .accessibilityLabel("Attach")

            // Compose capsule with embedded voice icon (taps open sheet)
            Button(action: onTapCompose) {
                HStack(spacing: 8) {
                    Text(draft.isEmpty ? "Message" : draft)
                        .foregroundStyle(draft.isEmpty ? .secondary : .primary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "waveform")
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
                .background(.ultraThinMaterial, in: Capsule())
                .overlayGlass()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Message")
            .accessibilityHint("Opens the message composer")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

private struct ExpandedSheet: View {
    @Binding var draft: String
    @Binding var topic: String

    let allowsTopicEditing: Bool
    let onCancel: () -> Void
    let onSend: (_ text: String, _ topic: String) -> Void

    private enum Field { case topic, message }
    @FocusState private var focused: Field?

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                // Topic
                HStack(spacing: 8) {
                    Text("Topic")
                        .font(.subheadline.weight(.semibold))
                    TextField("Topic", text: $topic)
                        .textFieldStyle(.plain)
                        .focused($focused, equals: .topic)
                        .disabled(!allowsTopicEditing)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Color(.systemGray5), in: Capsule())
                    Spacer(minLength: 0)
                }

                // Message
                TextField("Message", text: $draft, axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(3...8)
                    .focused($focused, equals: .message)
                    .padding(.vertical, 10)
                    .padding(.horizontal, 12)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlayGlassRounded()

                HStack {
                    Spacer()
                    Button(action: sendIfAllowed) {
                        Label("Send", systemImage: "paperplane.fill")
                    }
                    .disabled(!canSend)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
            .navigationTitle("New message")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
            }
            .task {
                // Small delay ensures field exists before focusing
                try? await Task.sleep(nanoseconds: 50_000_000)
                focused = .message
            }
            .onKeyPress(.return, phases: .down) { press in
                if press.modifiers.contains(.shift) {
                    draft.append("\n")
                } else if canSend {
                    sendIfAllowed()
                }
                return .handled
            }
            .onKeyPress(.escape) {
                onCancel()
                return .handled
            }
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
        onSend(text, destination)
    }
}

private extension View {
    func overlayGlass() -> some View {
        self
            .overlay(
                Capsule()
                    .strokeBorder(Color.white.opacity(0.15), lineWidth: 0.5)
            )
            .shadow(color: Color.black.opacity(0.12), radius: 10, x: 0, y: 6)
            .clipShape(Capsule())
    }

    func overlayGlassRounded() -> some View {
        self
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.15), lineWidth: 0.5)
            )
            .shadow(color: Color.black.opacity(0.12), radius: 10, x: 0, y: 6)
    }
}

#Preview("Composer") {
    MessageComposerView(
        suggestedTopic: "general chat",
        allowsTopicEditing: true,
        onSend: { _, _ in }
    )
}
