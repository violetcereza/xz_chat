import SwiftUI

struct ConversationNavigationBar: View {
    let channel: String
    let selectedTopic: String?
    let feedTopic: String?
    let navigationDisabled: Bool
    let onBack: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.title3.weight(.semibold))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: Circle())
            .disabled(navigationDisabled)
            .accessibilityLabel(selectedTopic == nil ? "Back to topics" : "All messages")

            VStack(alignment: .trailing, spacing: -8) {
                VStack(spacing: 2) {
                    Text("#\(channel)")
                        .font(.headline)
                        .lineLimit(1)
                    if let selectedTopic {
                        Text(selectedTopic.isEmpty ? "general chat" : selectedTopic)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 20)
                .frame(minHeight: 44)
                .padding(.vertical, selectedTopic == nil ? 0 : 6)
                .glassEffect(.regular, in: Capsule())
                .frame(maxWidth: .infinity, alignment: .leading)

                if selectedTopic == nil, let feedTopic {
                    Text(feedTopic)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .glassEffect(.regular, in: Capsule())
                        .accessibilityLabel("Current topic: \(feedTopic)")
                }
            }
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .frame(height: 88, alignment: .top)
    }
}
