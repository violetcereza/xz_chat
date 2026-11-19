import SwiftUI

struct ConversationNavigationBar: View {
    let channel: String
    let selectedTopic: String?
    let feedTopic: String?
    let navigationDisabled: Bool
    let onToggle: () -> Void
    let onStickyPosition: (CGFloat) -> Void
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
            .accessibilityLabel("Back to channels")

            ChannelTopicCapsuleLayout {
                Button(action: onToggle) {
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
                }
                .buttonStyle(.plain)
                .allowsHitTesting(!navigationDisabled)
                .accessibilityHint(selectedTopic == nil ? "Opens the current topic" : "Opens the channel feed")

                if selectedTopic == nil, let feedTopic {
                    Button(action: onToggle) {
                        Text(feedTopic)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .frame(minWidth: 100)
                            .glassEffect(.regular, in: Capsule())
                            .accessibilityLabel("Open topic: \(feedTopic)")
                            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { onStickyPosition($0) }
                    }
                    .buttonStyle(.plain)
                    .allowsHitTesting(!navigationDisabled)
                }
            }
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .frame(height: 88, alignment: .top)
    }
}

/// Positions the topic from the channel's measured edge in the same layout pass.
private struct ChannelTopicCapsuleLayout: Layout {
    private let overlap: CGFloat = 50
    private let verticalOverlap: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let channel = subviews.first else { return .zero }
        let channelSize = channel.sizeThatFits(proposal)
        let topicX = max(0, channelSize.width - overlap)
        let topicProposal = ProposedViewSize(
            width: proposal.width.map { max(0, $0 - topicX) }, height: nil
        )
        let topicSize = subviews.count > 1 ? subviews[1].sizeThatFits(topicProposal) : .zero
        return CGSize(
            width: proposal.width ?? max(channelSize.width, topicX + topicSize.width),
            height: channelSize.height + max(0, topicSize.height - verticalOverlap)
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let channel = subviews.first else { return }
        let channelProposal = ProposedViewSize(width: bounds.width, height: nil)
        let channelSize = channel.sizeThatFits(channelProposal)
        channel.place(at: bounds.origin, anchor: .topLeading, proposal: channelProposal)
        if subviews.count > 1 {
            let topicX = max(0, channelSize.width - overlap)
            subviews[1].place(
                at: CGPoint(x: bounds.minX + topicX, y: bounds.minY + channelSize.height - verticalOverlap),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: max(0, bounds.width - topicX), height: nil)
            )
        }
    }
}
