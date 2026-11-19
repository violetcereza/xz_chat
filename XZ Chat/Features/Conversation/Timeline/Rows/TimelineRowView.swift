import SwiftUI

struct TimelineRowView: View {
    let record: TimelineRecord
    let presentation: TimelinePresentation?
    let placement: TimelinePlacement
    let width: CGFloat
    private var bubbleWidth: CGFloat { min(480, max(0, width - 72) * 0.85) }
    let currentUserID: Int?
    let baseURL: URL
    let reduceMotion: Bool
    let measuresGeometry: Bool
    let onNavigate: (String?, TimelineID?) -> Void

    private var message: Message { presentation?.row.message ?? record.message }
    private var outgoing: Bool { message.sender_id == currentUserID }
    private var expandedPresentation: TimelinePresentation {
        if let presentation, !presentation.row.isSummary { return presentation }
        return TimelinePresentation(
            row: .init(message: message, summarizedMessages: []), header: nil,
            joinsPrevious: false, joinsNext: false, topSpacing: 12
        )
    }

    private var summaryRow: TimelineRow {
        if let presentation, presentation.row.isSummary { return presentation.row }
        return .init(message: message, summarizedMessages: [message])
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            expandedContent
                .fixedSize(horizontal: false, vertical: true)
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(key: TimelineSizesKey.self, value: measuresGeometry ? TimelineSizes(
                            values: [record.id: TimelineNaturalSize(height: proxy.size.height)]
                        ) : TimelineSizes())
                    }
                }
                .coordinateSpace(name: record.id)
                .modifier(TimelineRowVisibility(visible: placement.expanded, scales: true, reduceMotion: reduceMotion))

            TopicActivitySummaryView(
                row: summaryRow,
                baseURL: baseURL,
                onOpenFeed: { onNavigate(nil, presentation?.navigationAnchorID) }
            )
            .padding(.vertical, 15)
            .fixedSize(horizontal: false, vertical: true)
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(key: TimelineSizesKey.self, value: measuresGeometry ? TimelineSizes(
                        values: [.summary(message.id): TimelineNaturalSize(height: proxy.size.height)]
                    ) : TimelineSizes())
                }
            }
            .modifier(TimelineRowVisibility(visible: placement.summary, scales: false, reduceMotion: reduceMotion))
        }
        .frame(width: width, height: placement.height, alignment: .topLeading)
        .clipped()
    }

    private var expandedContent: some View {
        let item = expandedPresentation
        return VStack(alignment: .leading, spacing: 0) {
            if let header = item.header, !header.isEmpty {
                HStack(spacing: 0) {
                    if outgoing { Spacer(minLength: 0) }
                    Button { onNavigate(header, record.id) } label: {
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
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(key: TimelineSizesKey.self, value: measuresGeometry ? TimelineSizes(
                        values: [record.id: TimelineNaturalSize(
                            bubbleMidY: proxy.frame(in: .named(record.id)).midY,
                            bubbleHeight: proxy.size.height
                        )]
                    ) : TimelineSizes())
                }
            }
            .padding(.top, item.topSpacing)
        }
        .padding(.horizontal, 16)
        .frame(width: width, alignment: .leading)
    }
}
