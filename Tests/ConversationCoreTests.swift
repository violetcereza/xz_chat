import Foundation
import Testing
@testable import ConversationCore

private func message(_ id: Int, topic: String = "a", sender: Int = 1, text: String = "hello", timestamp: Int? = nil) -> Message {
    Message(id: id, sender_full_name: "Sender", sender_id: sender, content: text,
            timestamp: timestamp ?? id, subject: topic, avatar_url: nil)
}

@Test func summariesCombineTopicsAndPreserveBoundaries() {
    let messages = [message(1), message(2, topic: "b"), message(3, topic: "c"),
                    message(4, topic: "b", sender: 2), message(5)]
    let rows = timelineRows(messages: messages, topic: "a")
    #expect(rows.count == 3)
    #expect(rows[1].summarizedMessages.map(\.id) == [2, 3, 4])
    #expect(rows[1].topics == ["b", "c"])
    #expect(rows[1].participants.map(\.sender_id) == [1, 2])
    #expect(timelineRows(messages: messages, topic: nil).allSatisfy { !$0.isSummary })
    #expect(timelineRows(messages: [], topic: "a").isEmpty)
}

@Test func presentationFactoryUsesLatestMembershipAndStableIDs() {
    let original = TimelinePresentation.make(messages: [message(2), message(1)], topic: nil)
    #expect(original.map(\.row.id) == [.message(1), .message(2)])
    let refreshed = TimelinePresentation.make(
        messages: [message(3), message(2), message(2, text: "edited")], topic: nil
    )
    #expect(refreshed.map(\.row.id) == [.message(2), .message(3)])
    #expect(refreshed[0].row.message.content == "edited")
    #expect(refreshed[0].row.id == original[1].row.id)
    let topic = TimelinePresentation.make(messages: [message(2), message(3, topic: "b")], topic: "a")
    #expect(topic.map(\.row.id) == [.message(2), .summary(3)])
    #expect(TimelinePresentation.make(messages: [], topic: nil).isEmpty)
}

@Test func joiningAndNavigationAnchors() {
    let messages = [message(1), message(2), message(3, topic: "b"), message(4), message(5, topic: "c")]
    let feed = TimelinePresentation.make(messages: messages, topic: nil)
    #expect(feed[0].joinsNext)
    #expect(feed[1].joinsPrevious)
    #expect(!feed[1].joinsNext)
    #expect(feed[2].header == "b")
    #expect(feed[2].navigationAnchorID == .message(3))
    let topic = TimelinePresentation.make(messages: messages, topic: "a")
    #expect(topic[2].navigationAnchorID == .message(4))
    #expect(topic[4].navigationAnchorID == .message(4))
    #expect(!topic[3].joinsPrevious)
}

@Test func viewportCenterIgnoresOffscreenRows() {
    var scroll = ConversationScrollState()
    scroll.viewportHeight = 600
    scroll.frames = [
        .message(1): CGRect(x: 0, y: -200, width: 320, height: 100),
        .message(2): CGRect(x: 0, y: 250, width: 320, height: 100),
        .message(3): CGRect(x: 0, y: 700, width: 320, height: 100)
    ]
    #expect(scroll.centerMessageID == .message(2))
}

@Test func composerUsesStickyTopicExceptAtBottom() {
    var scroll = ConversationScrollState()
    let messages = [message(1), message(2, topic: "b")]
    scroll.isAtBottom = false
    #expect(scroll.composerTopic(messages: messages, selectedTopic: nil, stickyTopic: "a") == "a")
    scroll.isAtBottom = true
    #expect(scroll.composerTopic(messages: messages, selectedTopic: nil, stickyTopic: "a") == "b")
    #expect(scroll.composerTopic(messages: messages, selectedTopic: "c", stickyTopic: "a") == "c")
    #expect(scroll.composerTopic(messages: [], selectedTopic: nil, stickyTopic: nil) == "general chat")
}

@Test func stickyTopicCrossesCapsuleInBothDirections() {
    let rows = TimelinePresentation.make(messages: [message(1), message(2, topic: "b")], topic: nil)
    var scroll = ConversationScrollState()
    scroll.frames = [.message(1): CGRect(x: 0, y: -100, width: 320, height: 100),
                     .message(2): CGRect(x: 0, y: 20, width: 320, height: 100)]
    #expect(scroll.topicAtTop(presentations: rows, stickyOffset: 31) == "a")
    #expect(scroll.topicAtTop(presentations: rows, stickyOffset: 32) == "b")
    #expect(scroll.topicAtTop(presentations: rows, stickyOffset: 31) == "a")
}

@Test func bubbleAnchorStaysFixedWhileRowAndHeaderHeightsChange() {
    let presentation = TimelinePresentation(row: .init(message: message(1), summarizedMessages: []),
                                          header: nil, joinsPrevious: false, joinsNext: false, topSpacing: 12)
    let source = TimelineRowSnapshot(presentation: presentation,
                                    frame: CGRect(x: 0, y: 200, width: 320, height: 120), bubbleTop: 240)
    let destination = TimelineRowSnapshot(presentation: presentation,
                                         frame: CGRect(x: 0, y: 228, width: 320, height: 92), bubbleTop: 240)
    let row = TimelineTransitionRow(id: .message(1), source: source, destination: destination,
                                   startFrame: source.frame, endFrame: destination.frame)
    for step in 0...20 {
        let progress = CGFloat(step) / 20
        #expect(abs(row.frame(at: progress).minY + row.bubbleOffset(at: progress) - 240) < 0.001)
        #expect(row.frame(at: progress).height >= 92)
    }
}

@Test func disappearingMessagesCollapseIntoTheirSummary() {
    let msg = message(2, topic: "b")
    let bubble = TimelinePresentation(row: .init(message: msg, summarizedMessages: []),
                                     header: nil, joinsPrevious: false, joinsNext: false, topSpacing: 12)
    let summary = TimelinePresentation(row: .init(message: msg, summarizedMessages: [msg]),
                                      header: nil, joinsPrevious: false, joinsNext: false, topSpacing: 0)
    let source = TimelineRowSnapshot(presentation: bubble,
                                    frame: CGRect(x: 0, y: 100, width: 320, height: 100), bubbleTop: 112)
    let destination = TimelineRowSnapshot(presentation: summary,
                                         frame: CGRect(x: 0, y: 150, width: 320, height: 50), bubbleTop: 150)
    let transition = TimelineTransition(source: [.message(2): source], destination: [.summary(2): destination])
    let collapsing = transition.rows.first { $0.id == .message(2) }
    #expect(collapsing?.endFrame.height == 0)
    #expect(collapsing?.endFrame.minY == 150)
    #expect(transition.rows.count == 2)
    let reverse = TimelineTransition(source: transition.destination, destination: transition.source)
    #expect(reverse.rows.first { $0.id == .message(2) }?.startFrame.height == 0)
}

@Test func scrollBoundsUseUsableViewportWithoutCountingInsetsTwice() {
    // Simulator regression: full height 874, top inset 130, bottom inset 94.
    // ScrollGeometry reports the remaining 650-point viewport.
    let maximum = ConversationScrollState.maximumOffset(
        contentHeight: 2657, viewportHeight: 650, topInset: 130
    )
    #expect(maximum == 1877)
    let desiredOffset: CGFloat = 2100.696
    let additionalSpacer = desiredOffset - maximum
    #expect(abs(additionalSpacer - 223.696) < 0.001)
    #expect(abs(ConversationScrollState.maximumOffset(
        contentHeight: 2657 + additionalSpacer, viewportHeight: 650, topInset: 130
    ) - desiredOffset) < 0.001)
    #expect(ConversationScrollState.maximumOffset(
        contentHeight: 200, viewportHeight: 650, topInset: 130
    ) == -130)
}

@Test func snapshotsCoverGlassBarsButExcludeDistantRows() {
    let geometry = TimelineGeometryStore()
    geometry.scroll = TimelineScrollMetrics(offset: 100, topInset: 130, maximumOffset: 1000, height: 650)
    geometry.viewportFrame = CGRect(x: 0, y: 130, width: 402, height: 650)
    geometry.containerBottom = 874
    let presentations = TimelinePresentation.make(messages: (1...5).map { message($0) }, topic: nil)
    geometry.rows = [
        .message(1): CGRect(x: 0, y: -120, width: 402, height: 40),
        .message(2): CGRect(x: 0, y: 680, width: 402, height: 40),
        .message(3): CGRect(x: 0, y: -400, width: 402, height: 40),
        .message(4): CGRect(x: 0, y: 950, width: 402, height: 40)
    ]
    geometry.bubbles[.message(1)] = CGRect(x: 16, y: -100, width: 300, height: 20)
    let snapshots = geometry.snapshot(presentations)
    #expect(Set(snapshots.keys) == [.message(1), .message(2)])
    #expect(snapshots[.message(1)]?.bubbleTop == -100)
    #expect(snapshots[.message(2)]?.bubbleTop == 680)
}

@Test func presentationOrderingUsesTimestampThenID() {
    let presentations = TimelinePresentation.make(messages: [
        message(3, timestamp: 10), message(1, timestamp: 20), message(2, timestamp: 10)
    ], topic: nil)
    #expect(presentations.map(\.row.id) == [.message(2), .message(3), .message(1)])
}
