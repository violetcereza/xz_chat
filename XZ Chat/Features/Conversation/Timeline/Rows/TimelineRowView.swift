import SwiftUI

struct TimelineRowView: View {
    let presentation: TimelinePresentation
    let width: CGFloat
    let currentUserID: Int?
    let baseURL: URL
    let onNavigate: (String?, TimelineID?) -> Void
    var onBubbleFrame: ((CGRect) -> Void)? = nil

    var body: some View {
        VStack(spacing: 0) {
            if presentation.row.isSummary {
                TopicActivitySummaryView(
                    row: presentation.row, baseURL: baseURL,
                    onOpenFeed: { onNavigate(nil, presentation.navigationAnchorID) }
                )
                .padding(.vertical, 15)
            } else {
                ExpandedMessageRow(
                    presentation: presentation, width: width, currentUserID: currentUserID,
                    baseURL: baseURL, onNavigate: onNavigate, onBubbleFrame: onBubbleFrame
                )
            }
        }
        .frame(width: width)
        .fixedSize(horizontal: false, vertical: true)
        .clipped()
    }

}

private struct ExpandedMessageRow: View {
    let presentation: TimelinePresentation
    let width: CGFloat
    let currentUserID: Int?
    let baseURL: URL
    let onNavigate: (String?, TimelineID?) -> Void
    let onBubbleFrame: ((CGRect) -> Void)?

    private var bubbleWidth: CGFloat { min(480, max(0, width - 72) * 0.95) }
    private var message: Message { presentation.row.message }
    private var outgoing: Bool { message.sender_id == currentUserID }

    var body: some View {
        let item = presentation
        return VStack(alignment: .leading, spacing: 0) {
            if let header = item.header, !header.isEmpty {
                HStack(spacing: 0) {
                    if outgoing { Spacer(minLength: 0) }
                    Button { onNavigate(header, presentation.row.id) } label: {
                        TopicPill(text: header.lowercased())
                            .padding(.top, 12)
                            .padding(outgoing ? .trailing : .leading, outgoing ? 0 : 32+12)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Focuses this topic")
                    if !outgoing { Spacer(minLength: 0) }
                }
            }
            HStack(alignment: .bottom, spacing: 8) {
                if outgoing { Spacer(minLength: 0) }
                if !outgoing {
                    MessageAvatarView(message: message, baseURL: baseURL)
                        .opacity(item.joinsNext ? 0 : 1)
                }
                MessageBubbleView(
                    message: message, joinsPrevious: item.joinsPrevious, joinsNext: item.joinsNext,
                    isOutgoing: outgoing, maxWidth: bubbleWidth
                )
                if !outgoing { Spacer(minLength: 0) }
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("conversationViewport")) } action: {
                onBubbleFrame?($0)
            }
            .padding(.top, item.topSpacing)
        }
        .padding(.horizontal, 16)
        .frame(width: width, alignment: .leading)
    }
}
