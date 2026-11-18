import SwiftUI

// Reusable topic pill with no background, gray stroke, and gray text.
struct TopicPill: View {
    let text: String
    var body: some View {
        Text(text.isEmpty ? "general chat" : text)
            .font(.system(size: 11)) // similar to footnote/caption scale used elsewhere
            .foregroundStyle(.secondary)
            .fixedSize()
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .overlay(
                Capsule()
                    .stroke(Color.secondary.opacity(0.4), lineWidth: 1)
            )
    }
}

struct ConversationView: View {
    @State var model: MessageListModel
    @State private var selectedTopic: String?
    @State private var currentUserID: Int?
    @State private var centerMessageID: TimelineID?
    @State private var navigationAnchorID: TimelineID?
    @State private var position = ScrollPosition()
    @State private var viewport = TimelineViewport()
    @State private var layout = TimelineLayout()
    @State private var timelineOrigin: CGFloat = 0
    @State private var contentExtent: CGFloat = 0
    @State private var isTransitioning = false
    @State private var settlement: TimelineScrollSettlement?
    @State private var hasPositionedInitially = false

    init(model: MessageListModel) {
        _model = State(initialValue: model)
        _selectedTopic = State(initialValue: model.topic)
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                MessageTimelineView(
                    messages: model.messages, topic: selectedTopic,
                    geometry: timelineGeometry(size: geometry.size),
                    anchorMessageID: navigationAnchorID ?? centerMessageID,
                    currentUserID: currentUserID, baseURL: model.client.baseURL,
                    onNavigate: switchMode, onPrepare: prepareLayout,
                    onApply: applyLayout, onComplete: completeLayout
                )
                .offset(y: displayedOrigin)
                .frame(height: max(geometry.size.height, contentExtent), alignment: .top)
            }
            .scrollPosition($position)
            .scrollDisabled(isTransitioning || navigationAnchorID != nil || settlement != nil)
            .scrollDismissesKeyboard(.immediately)
            .transaction { $0.scrollContentOffsetAdjustmentBehavior = .disabled }
            .onScrollGeometryChange(for: TimelineScrollGeometry.self) { value in
                TimelineScrollGeometry(
                    offset: value.contentOffset.y, size: value.containerSize,
                    contentHeight: value.contentSize.height, insets: value.contentInsets
                )
            } action: { _, value in
                viewport.contentOffset = value.offset
                viewport.size = value.size
                viewport.insets = value.insets
                advanceSettlement(value)
                updateCenter()
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            MessageComposerView(
                suggestedTopic: composerTopic, allowsTopicEditing: selectedTopic == nil,
                onSend: sendMessage
            )
        }
        .navigationTitle(selectedTopic ?? "#\(model.channel.name)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if selectedTopic != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("All messages") { switchMode(to: nil, fixedMessageID: firstVisibleMessageID) }
                        .disabled(isTransitioning || navigationAnchorID != nil || settlement != nil)
                }
            }
        }
        .onAppear { model.startPolling() }
        .task { currentUserID = try? await model.client.currentUserID() }
        .onDisappear {
            model.stopPolling()
            isTransitioning = false
        }
        .background(Color(.systemBackground))
    }

    private var displayedOrigin: CGFloat {
        // During rebasing, compensate the *observed* offset, not a requested offset.
        // This keeps content stationary even if SwiftUI applies scrolling a layout later.
        if let settlement, settlement.preservesPosition {
            return settlement.screenOrigin + viewport.contentOffset
        }
        return timelineOrigin
    }

    private func timelineGeometry(size: CGSize) -> TimelineViewport {
        var result = viewport
        result.size = size
        result.isSettling = settlement != nil
        return result
    }

    private var composerTopic: String {
        let message = model.messages.first { TimelineID.message($0.id) == centerMessageID }
        let topic = selectedTopic ?? message?.subject
        return topic?.isEmpty == false ? topic ?? "general chat" : "general chat"
    }

    private func screenY(_ frame: CGRect) -> CGFloat {
        displayedOrigin + frame.midY - viewport.contentOffset - viewport.insets.top
    }

    private func updateCenter() {
        guard !isTransitioning, settlement == nil else { return }
        let center = viewport.size.height / 2
        centerMessageID = layout.bubbles.min {
            abs(screenY($0.value) - center) < abs(screenY($1.value) - center)
        }?.key
    }

    private var firstVisibleMessageID: TimelineID? {
        layout.bubbles.filter {
            screenY($0.value) + $0.value.height / 2 >= 0
                && screenY($0.value) - $0.value.height / 2 <= viewport.size.height
        }.min {
            $0.value.minY < $1.value.minY
        }?.key
    }

    private func switchMode(to topic: String?, fixedMessageID: TimelineID?) {
        guard !isTransitioning, navigationAnchorID == nil,
              settlement == nil, topic != selectedTopic else { return }
        // The tapped control chooses its adjacent message. Keep that request separate
        // from center tracking so geometry updates cannot replace it before measurement.
        navigationAnchorID = fixedMessageID ?? firstVisibleMessageID
        selectedTopic = topic
    }

    private func prepareLayout(_ change: TimelineLayoutChange) {
        isTransitioning = true
        // Keep the old scroll bounds until both layout and translation have finished.
        contentExtent = max(contentExtent, change.next.height + max(0, timelineOrigin),
                            viewport.contentOffset + viewport.insets.top + viewport.size.height)
    }

    private func applyLayout(_ change: TimelineLayoutChange) {
        timelineOrigin += change.anchorDisplacement
        layout = change.next
        if let anchor = change.anchor { centerMessageID = anchor }
    }

    private func completeLayout() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        transaction.scrollContentOffsetAdjustmentBehavior = .disabled
        withTransaction(transaction) {
            if !hasPositionedInitially, let last = layout.bubbles.max(by: { $0.value.midY < $1.value.midY }) {
                hasPositionedInitially = true
                centerMessageID = last.key
                let offset = max(-viewport.insets.top, last.value.midY - viewport.size.height / 2 - viewport.insets.top)
                beginSettlement(offset: offset, origin: 0, preservesPosition: false)
            } else if timelineOrigin < 0 {
                // Move a negative timeline origin into the native scroll offset once.
                let offset = viewport.contentOffset - timelineOrigin
                beginSettlement(offset: offset, origin: 0, preservesPosition: true)
            } else {
                contentExtent = max(timelineOrigin + layout.height,
                                    viewport.contentOffset + viewport.insets.top + viewport.size.height)
            }
            isTransitioning = false
            navigationAnchorID = nil
        }
    }

    private func beginSettlement(offset: CGFloat, origin: CGFloat, preservesPosition: Bool) {
        contentExtent = max(origin + layout.height, offset + viewport.insets.top + viewport.size.height)
        settlement = TimelineScrollSettlement(
            offset: offset, origin: origin,
            screenOrigin: timelineOrigin - viewport.contentOffset,
            preservesPosition: preservesPosition
        )
        // ScrollPosition points include the top content inset; ScrollGeometry offsets do not.
        Task { @MainActor in
            await Task.yield()
            guard let settlement else { return }
            if abs(viewport.contentOffset - settlement.offset) < 0.5 {
                finishSettlement()
            } else {
                position.scrollTo(y: settlement.offset + viewport.insets.top)
            }
        }
    }

    private func advanceSettlement(_ metrics: TimelineScrollGeometry) {
        guard let settlement else { return }
        if abs(metrics.offset - settlement.offset) < 0.5 {
            finishSettlement()
        } else if metrics.contentHeight - metrics.size.height - metrics.insets.top >= settlement.offset - 0.5 {
            position.scrollTo(y: settlement.offset + viewport.insets.top)
        }
    }

    private func finishSettlement() {
        guard let settlement else { return }
        timelineOrigin = settlement.origin
        self.settlement = nil
        position.isPositionedByUser = true
        contentExtent = max(timelineOrigin + layout.height,
                            viewport.contentOffset + viewport.insets.top + viewport.size.height)
    }

    private func sendMessage(_ text: String, topic: String) {
        Task { try? await model.client.send(channel: model.channel.name, topic: topic, content: text) }
    }
}

private struct TimelineScrollSettlement {
    let offset: CGFloat
    let origin: CGFloat
    let screenOrigin: CGFloat
    let preservesPosition: Bool
}

private struct TimelineScrollGeometry: Equatable {
    let offset: CGFloat
    let size: CGSize
    let contentHeight: CGFloat
    let insets: EdgeInsets
}

struct TopicActivitySummaryView: View {
    let row: MessageListModel.TimelineRow
    let baseURL: URL
    let onOpenFeed: () -> Void
    @ScaledMetric(relativeTo: .subheadline) private var textSize: CGFloat = 10.5

    var body: some View {
        ScrollView(.horizontal) {
            Button(action: onOpenFeed) {
                HStack(spacing: 8.4) {
                    count
                    HStack(spacing: 5.6) {
                        ForEach(row.topics, id: \.self) { topic in
                            TopicPill(text: topic)
                        }
                    }
                    participants

                }
                .padding(.horizontal, 16)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the channel feed")
        }
        .scrollIndicators(.hidden)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var participants: some View {
        HStack(spacing: -7) {
            ForEach(Array(row.participants.prefix(4)), id: \.sender_id) { message in
                MessageAvatarView(message: message, baseURL: baseURL)
                    .scaleEffect(0.7)
                    .frame(width: 22.4, height: 22.4)
                    .saturation(0)
                    .brightness(0.1) // this should be reversed for dark mode
                    .overlay(Circle().stroke(Color(.systemBackground), lineWidth: 1.4))
            }
        }
    }

    private var count: some View {
        Text(row.summarizedMessages.count == 1 ? "1 message" : "\(row.summarizedMessages.count) messages")
            .font(.system(size: textSize))
            .foregroundStyle(.secondary)
            .fixedSize()
    }
}

struct MessageBubbleView: View {
    let message: Message
    let joinsPrevious: Bool
    let joinsNext: Bool
    let isOutgoing: Bool
    let maxWidth: CGFloat

    private var senderColor: Color {
        // Use the server's stable sender ID so colors survive launches and refreshes.
        let colors: [Color] = [.blue, .purple, .teal, .indigo, .pink, .brown]
        return colors[Int(message.sender_id.magnitude % UInt(colors.count))]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !joinsPrevious && !isOutgoing {
                Text(message.sender_full_name)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isOutgoing ? .white : senderColor)
            }

            let attributed = try? AttributedString(
                markdown: message.content,
                options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
            )
            Text(attributed ?? AttributedString(message.content))
                .font(.body)
                .foregroundStyle(isOutgoing ? Color.white : Color.primary)
                .tint(isOutgoing ? .white : .accentColor)

            Text(Date(timeIntervalSince1970: TimeInterval(message.timestamp)),
                 format: .dateTime.hour().minute())
                .font(.caption2)
                .foregroundStyle(isOutgoing ? Color.white.opacity(0.8) : Color.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background {
            // Only the sender-side corners join adjacent messages.
            UnevenRoundedRectangle(
                topLeadingRadius: !isOutgoing && joinsPrevious ? 3 : 18,
                bottomLeadingRadius: !isOutgoing && joinsNext ? 3 : 18,
                bottomTrailingRadius: isOutgoing && joinsNext ? 3 : 18,
                topTrailingRadius: isOutgoing && joinsPrevious ? 3 : 18
            )
            .fill(isOutgoing ? Color(red: 0.05, green: 0.32, blue: 0.78) : Color(.secondarySystemBackground))
        }
        // Apply the limit outside the background so short bubbles hug their content.
        .frame(maxWidth: maxWidth, alignment: isOutgoing ? .trailing : .leading)
    }
}

struct MessageAvatarView: View {
    let message: Message
    let baseURL: URL

    private var avatarURL: URL? {
        guard let path = message.avatar_url, !path.isEmpty else { return nil }
        return URL(string: path, relativeTo: baseURL)?.absoluteURL
    }

    private var initials: String {
        message.sender_full_name.split(separator: " ").prefix(2)
            .compactMap { $0.first }.map(String.init).joined().uppercased()
    }

    var body: some View {
        AsyncImage(url: avatarURL) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                Circle()
                    .fill(Color(hue: Double(message.sender_id.magnitude % 12) / 12,
                                saturation: 0.35, brightness: 0.85))
                    .overlay {
                        Text(initials)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.black)
                    }
            }
        }
        .frame(width: 32, height: 32)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

// TimelineID and timeline machinery are assumed to be in MessageTimelineView.swift
// Below is only the preview for ConversationView.

struct ConversationView_Previews: PreviewProvider {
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

