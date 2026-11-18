import SwiftUI

typealias TimelineID = MessageListModel.TimelineRow.ID

struct TimelineViewport: Equatable {
    var size: CGSize = .zero
    var contentOffset: CGFloat = 0
    var insets: EdgeInsets = EdgeInsets()
    var isSettling = false
}

struct TimelineSnapshot: Equatable {
    var messages: [Message]
    var topic: String?
}

struct TimelineRecord: Identifiable {
    var message: Message
    var isActive = true
    var collapsed = true
    var id: TimelineID { .message(message.id) }
}

/// Retains identity across filtering; incoming membership remains authoritative.
struct TimelineRecords {
    var records: [TimelineRecord] = []

    mutating func merge(_ snapshot: TimelineSnapshot) {
        var byID = Dictionary(uniqueKeysWithValues: records.map { ($0.id, $0) })
        for id in Array(byID.keys) { byID[id]?.isActive = false }
        for message in snapshot.messages {
            let id = TimelineID.message(message.id)
            if var existing = byID[id] {
                existing.message = message
                existing.isActive = true
                byID[id] = existing
            } else {
                byID[id] = TimelineRecord(message: message)
            }
        }
        records = byID.values.sorted {
            ($0.message.timestamp, $0.message.id) < ($1.message.timestamp, $1.message.id)
        }
    }

    func presentations(topic: String?) -> [TimelineID: TimelinePresentation] {
        let rows = MessageListModel.timelineRows(
            messages: records.filter(\.isActive).map(\.message), topic: topic
        )
        var result: [TimelineID: TimelinePresentation] = [:]
        for (index, row) in rows.enumerated() {
            let previous = index > 0 ? rows[index - 1] : nil
            let next = index + 1 < rows.count ? rows[index + 1] : nil
            let joinsPrevious = previous?.isSummary == false
                && previous?.message.sender_id == row.message.sender_id
                && previous?.message.subject == row.message.subject
            let joinsNext = next?.isSummary == false
                && next?.message.sender_id == row.message.sender_id
                && next?.message.subject == row.message.subject
            result[.message(row.message.id)] = TimelinePresentation(
                row: row,
                header: topic == nil && (previous == nil || previous?.message.subject != row.message.subject)
                    ? row.message.subject : nil,
                joinsPrevious: joinsPrevious, joinsNext: joinsNext,
                topSpacing: previous?.isSummary == true ? 0 : joinsPrevious ? 2 : 12,
                navigationAnchorID: row.isSummary
                    ? (next ?? previous).map { .message($0.message.id) }
                    : .message(row.message.id)
            )
        }
        return result
    }
}

struct TimelinePresentation {
    let row: MessageListModel.TimelineRow
    let header: String?
    let joinsPrevious: Bool
    let joinsNext: Bool
    let topSpacing: CGFloat
    var navigationAnchorID: TimelineID? = nil
}

struct TimelineNaturalSize: Equatable {
    var height: CGFloat = 0
    var bubbleMidY: CGFloat = 0
    var bubbleHeight: CGFloat = 0
}

struct TimelinePlacement: Equatable {
    var y: CGFloat = 0
    var height: CGFloat = 0
    var bubbleMidY: CGFloat = 0
    var expanded = false
    var summary = false
}

struct TimelineLayout: Equatable {
    var placements: [TimelineID: TimelinePlacement] = [:]
    var bubbles: [TimelineID: CGRect] = [:]
    var height: CGFloat = 0

    static func make(records: [TimelineRecord], presentations: [TimelineID: TimelinePresentation],
                     sizes: [TimelineID: TimelineNaturalSize], width: CGFloat) -> Self {
        var result = Self()
        for record in records {
            let presentation = presentations[record.id]
            let summary = presentation?.row.isSummary == true
            let expanded = presentation != nil && !summary
            let sizeID = summary ? TimelineID.summary(record.message.id) : record.id
            let size = sizes[sizeID] ?? TimelineNaturalSize()
            let height = presentation == nil ? 0 : size.height
            result.placements[record.id] = TimelinePlacement(
                y: result.height, height: height, bubbleMidY: size.bubbleMidY, expanded: expanded, summary: summary
            )
            if expanded {
                result.bubbles[record.id] = CGRect(
                    x: 0, y: result.height + size.bubbleMidY - size.bubbleHeight / 2,
                    width: width, height: size.bubbleHeight
                )
            }
            result.height += height
        }
        result.height += 8
        return result
    }
}

struct TimelineLayoutChange {
    let previous: TimelineLayout
    let next: TimelineLayout
    let anchor: TimelineID?
    let initial: Bool

    var anchorDisplacement: CGFloat {
        guard let anchor, let old = previous.bubbles[anchor], let new = next.bubbles[anchor] else { return 0 }
        return old.midY - new.midY
    }
}

private struct TimelineSizes: Equatable {
    var revision = 0
    var values: [TimelineID: TimelineNaturalSize] = [:]
}

private struct TimelineSizesKey: PreferenceKey {
    static var defaultValue: TimelineSizes { TimelineSizes() }

    static func reduce(value: inout TimelineSizes, nextValue: () -> TimelineSizes) {
        let next = nextValue()
        value.revision = max(value.revision, next.revision)
        value.values.merge(next.values) { old, new in
            TimelineNaturalSize(height: max(old.height, new.height),
                                bubbleMidY: max(old.bubbleMidY, new.bubbleMidY),
                                bubbleHeight: max(old.bubbleHeight, new.bubbleHeight))
        }
    }
}

struct MessageTimelineView: View {
    let messages: [Message]
    let topic: String?
    let geometry: TimelineViewport
    let anchorMessageID: TimelineID?
    let currentUserID: Int?
    let baseURL: URL
    let onNavigate: (String?, TimelineID?) -> Void
    let onPrepare: (TimelineLayoutChange) -> Void
    let onApply: (TimelineLayoutChange) -> Void
    let onComplete: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var storage = TimelineRecords()
    @State private var presentations: [TimelineID: TimelinePresentation] = [:]
    @State private var displayedPresentations: [TimelineID: TimelinePresentation] = [:]
    @State private var layout = TimelineLayout()
    @State private var received: TimelineSnapshot?
    @State private var measuredWidth: CGFloat = 0
    @State private var needsRemeasure = false
    @State private var displayedCurrentUserID: Int?
    @State private var revision = 0
    @State private var measuring = false
    @State private var animating = false
    @State private var pendingSizes = TimelineSizes()
    @State private var lockedAnchor: TimelineID?

    private var snapshot: TimelineSnapshot { TimelineSnapshot(messages: messages, topic: topic) }
    private var bubbleWidth: CGFloat { min(480, max(0, geometry.size.width - 72) * 0.85) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(storage.records) { record in
                let placement = layout.placements[record.id] ?? TimelinePlacement()
                TimelinePersistentRow(
                    record: record, presentation: displayedPresentations[record.id], placement: placement,
                    width: geometry.size.width, bubbleWidth: bubbleWidth,
                    currentUserID: displayedCurrentUserID, baseURL: baseURL, reduceMotion: reduceMotion,
                    measuresGeometry: false, onNavigate: onNavigate
                )
                .modifier(TimelineRowPosition(
                    y: placement.y, bubbleMidY: placement.bubbleMidY,
                    naturalBubbleMidY: placement.bubbleMidY
                ))
                .background(alignment: .topLeading) {
                    // Measure the destination without replacing or moving the visible row.
                    TimelinePersistentRow(
                        record: record, presentation: presentations[record.id],
                        placement: TimelinePlacement(), width: geometry.size.width,
                        bubbleWidth: bubbleWidth, currentUserID: currentUserID,
                        baseURL: baseURL, reduceMotion: true, measuresGeometry: true,
                        onNavigate: { _, _ in }
                    )
                    .hidden()
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
                    .transaction { $0.animation = nil; $0.disablesAnimations = true }
                }
            }
        }
        .frame(width: geometry.size.width, height: layout.height, alignment: .topLeading)
        .transformPreference(TimelineSizesKey.self) { $0.revision = revision }
        .onPreferenceChange(TimelineSizesKey.self) { sizes in
            pendingSizes = sizes
        }
        .task(id: pendingSizes) { commitMeasuredLayout(pendingSizes) }
        .onAppear { receive(force: true) }
        .onChange(of: snapshot, initial: true) { _, _ in receive() }
        .onChange(of: geometry.size) { _, _ in receive(force: true) }
        .onChange(of: currentUserID) { _, _ in receive(force: true) }
        .onChange(of: dynamicTypeSize) { _, _ in receive(force: true) }
        .onChange(of: geometry.isSettling) { _, settling in
            if !settling { receive() }
        }
        .onDisappear {
            revision += 1
            animating = false
            measuring = false
        }
    }

    private func receive(force: Bool = false) {
        if force { needsRemeasure = true }
        // The input itself holds the latest snapshot while a transition is active.
        guard !animating, !measuring, !geometry.isSettling, geometry.size.width > 0 else { return }
        guard needsRemeasure || received != snapshot || measuredWidth != geometry.size.width else { return }
        needsRemeasure = false
        lockedAnchor = anchorMessageID
        received = snapshot
        measuredWidth = geometry.size.width
        storage.merge(snapshot)
        presentations = storage.presentations(topic: topic)
        revision += 1
        measuring = true
    }

    private func commitMeasuredLayout(_ sizes: TimelineSizes) {
        guard measuring, sizes.revision == revision else { return }
        guard storage.records.allSatisfy({
            sizes.values[$0.id]?.height ?? 0 > 0
                && sizes.values[.summary($0.message.id)]?.height ?? 0 > 0
        }) else { return }
        let next = TimelineLayout.make(
            records: storage.records, presentations: presentations,
            sizes: sizes.values, width: geometry.size.width
        )
        let oldAnchorY = lockedAnchor.flatMap { layout.bubbles[$0]?.midY } ?? 0
        let anchor = lockedAnchor.flatMap { next.bubbles[$0] != nil ? $0 : nil }
            ?? next.bubbles.keys.filter { layout.bubbles[$0] != nil }.min {
                abs((layout.bubbles[$0]?.midY ?? 0) - oldAnchorY)
                    < abs((layout.bubbles[$1]?.midY ?? 0) - oldAnchorY)
            }
        let change = TimelineLayoutChange(previous: layout, next: next, anchor: anchor,
                                          initial: layout.bubbles.isEmpty)
        let token = revision
        measuring = false
        animating = true
        onPrepare(change)
        let animation: Animation? = change.initial || reduceMotion ? nil : .easeInOut(duration: 0.35)
        withAnimation(animation, completionCriteria: .removed) {
            displayedCurrentUserID = currentUserID
            displayedPresentations = presentations
            layout = next
            for index in storage.records.indices {
                storage.records[index].collapsed = next.placements[storage.records[index].id]?.expanded != true
            }
            onApply(change)
        } completion: {
            guard revision == token else { return }
            animating = false
            onComplete()
            // A new snapshot or width may have arrived during the animation.
            Task { @MainActor in
                await Task.yield()
                receive()
            }
        }
    }
}

private struct TimelinePersistentRow: View {
    let record: TimelineRecord
    let presentation: TimelinePresentation?
    let placement: TimelinePlacement
    let width: CGFloat
    let bubbleWidth: CGFloat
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

    private var summaryRow: MessageListModel.TimelineRow {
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
                .opacity(placement.expanded ? 1 : 0)
                .animation(.easeInOut(duration: reduceMotion ? 0.15 : 0.35), value: placement.expanded)
                .scaleEffect(reduceMotion || placement.expanded ? 1 : 0.85, anchor: .top)
                .allowsHitTesting(placement.expanded)
                .accessibilityHidden(!placement.expanded)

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
            .opacity(placement.summary ? 1 : 0)
            .animation(.easeInOut(duration: reduceMotion ? 0.15 : 0.35), value: placement.summary)
            .allowsHitTesting(placement.summary)
            .accessibilityHidden(!placement.summary)
        }
        .frame(width: width, height: placement.height, alignment: .topLeading)
//        .clipped()
    }

    private var expandedContent: some View {
        let item = expandedPresentation
        return VStack(alignment: .leading, spacing: 0) {
            if let header = item.header, !header.isEmpty {
                Button { onNavigate(header, record.id) } label: {
                    TopicPill(text: header.lowercased())
                    .padding(.top, 12)
                    .padding(.leading, 32+12)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Focuses this topic")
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


/// Interpolate the bubble's position independently of its intrinsic content layout.
/// A header or sender-name change can alter the natural midpoint immediately; this
/// compensates that change while keeping the rendered bubble on the same path.
private struct TimelineRowPosition: AnimatableModifier {
    var y: CGFloat
    var bubbleMidY: CGFloat
    var naturalBubbleMidY: CGFloat

    var animatableData: AnimatableValues<CGFloat, CGFloat> {
        get { AnimatableValues(y, bubbleMidY) }
        set {
            y = newValue.value.0
            bubbleMidY = newValue.value.1
        }
    }

    func body(content: Content) -> some View {
        content.offset(y: y + bubbleMidY - naturalBubbleMidY)
    }
}

struct TimelineViewPreview: PreviewProvider {
    static var previews: some View {
        Group {
            NavigationStack {
                ConversationView(model: MessageListModel(
                    client: .preview, channel: Channel.samples[0],
                    topic: "general chat", messages: Message.samples))
            }
            .previewDisplayName("Topic view")

            NavigationStack {
                ConversationView(model: MessageListModel(
                    client: .preview, channel: Channel.samples[0],
                    topic: nil, messages: Message.samples))
            }
            .previewDisplayName("Channel feed")
        }
    }
}

