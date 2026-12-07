import Foundation
import Testing
@testable import ConversationCore

private func message(_ id: Int, topic: String = "a", sender: Int = 1, text: String = "hello") -> Message {
    Message(id: id, sender_full_name: "Sender", sender_id: sender, content: text,
            timestamp: id, subject: topic, avatar_url: nil)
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

@Test func reconciliationRetainsIdentityAndRefreshesContent() {
    var records = TimelineRecords()
    records.merge(.init(messages: [message(2), message(1)], topic: nil))
    records.merge(.init(messages: [message(2, text: "edited"), message(3)], topic: "a"))
    #expect(records.records.map(\.id) == [.message(1), .message(2), .message(3)])
    #expect(records.records[0].isActive == false)
    #expect(records.records[1].message.content == "edited")
    #expect(records.presentations(topic: nil)[.message(1)] == nil)
}

@Test func joiningAndNavigationAnchors() {
    var records = TimelineRecords()
    records.merge(.init(messages: [message(1), message(2), message(3, topic: "b"),
                                   message(4), message(5, topic: "c")], topic: nil))
    let feed = records.presentations(topic: nil)
    #expect(feed[.message(1)]?.joinsNext == true)
    #expect(feed[.message(2)]?.joinsPrevious == true)
    #expect(feed[.message(2)]?.joinsNext == false)
    #expect(feed[.message(3)]?.header == "b")
    #expect(feed[.message(3)]?.navigationAnchorID == .message(3))
    let topic = records.presentations(topic: "a")
    #expect(topic[.message(3)]?.navigationAnchorID == .message(4))
    #expect(topic[.message(5)]?.navigationAnchorID == .message(4))
    #expect(topic[.message(4)]?.joinsPrevious == false)
}

@Test func viewportAnchorAndCenterIgnoreOffscreenRows() {
    var scroll = ConversationScrollState()
    scroll.viewportHeight = 600
    scroll.frames = [
        .message(1): CGRect(x: 0, y: -200, width: 320, height: 100),
        .message(2): CGRect(x: 0, y: 250, width: 320, height: 100),
        .message(3): CGRect(x: 0, y: 700, width: 320, height: 100)
    ]
    #expect(scroll.centerMessageID == .message(2))
    #expect(scroll.anchor(for: .message(2)).y == 0.5)
    #expect(scroll.anchor(for: .message(1)).y == 0)
    #expect(scroll.anchor(for: .message(3)).y == 1)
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
    var records = TimelineRecords()
    records.merge(.init(messages: [message(1), message(2, topic: "b")], topic: nil))
    let rows = records.presentations(topic: nil).values.sorted { $0.row.message.id < $1.row.message.id }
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
