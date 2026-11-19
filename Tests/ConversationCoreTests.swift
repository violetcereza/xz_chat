import Foundation
import Testing
@testable import ConversationCore

@Test func timelineDestinationsPreventGapsBeforeAnimation() {
    var scroll = ConversationScrollState()
    scroll.viewport.size = CGSize(width: 320, height: 600)
    scroll.viewport.insets.top = 50
    scroll.viewport.insets.bottom = 100
    scroll.viewport.contentOffset = 200
    var layout = TimelineLayout()
    layout.bubbles[.message(1)] = CGRect(x: 0, y: 0, width: 300, height: 1000)
    #expect(scroll.destinationOrigin(for: layout, proposed: 0, initial: true) == -300)
    #expect(scroll.destinationOrigin(for: layout, proposed: -500, initial: false) == -300)
    #expect(scroll.destinationOrigin(for: layout, proposed: 400, initial: false) == 250)
    #expect(scroll.destinationOrigin(for: layout, proposed: 20, initial: false) == 20)
    layout.bubbles[.message(1)] = CGRect(x: 0, y: 0, width: 300, height: 200)
    #expect(scroll.destinationOrigin(for: layout, proposed: 0, initial: false) == 500)
    scroll.layout = layout
    #expect(scroll.restingOrigin == 250)
    let destination = scroll.destinationOrigin(for: layout, proposed: 0, initial: false)
    let rebasedOffset = scroll.viewport.contentOffset + scroll.restingOrigin - destination
    #expect(destination - scroll.viewport.contentOffset == scroll.restingOrigin - rebasedOffset)
    #expect(scroll.destinationOrigin(for: TimelineLayout(), proposed: 10, initial: true) == 10)
}

@Test func composerUsesStickyTopicExceptAtTimelineBottom() {
    let messages = [message(1), message(2, topic: "b")]
    var scroll = ConversationScrollState()
    scroll.viewport.size = CGSize(width: 320, height: 500)
    scroll.viewport.insets.bottom = 100
    scroll.layout.height = 800
    scroll.layout.placements[.message(1)] = .init(y: 0, height: 600, expanded: true)
    scroll.layout.placements[.message(2)] = .init(y: 600, height: 192, expanded: true)
    scroll.layout.bubbles[.message(2)] = CGRect(x: 0, y: 600, width: 300, height: 192)
    scroll.viewport.contentOffset = 390
    #expect(scroll.composerTopic(messages: messages, selectedTopic: nil) == "a")
    scroll.viewport.contentOffset = 400
    #expect(scroll.topicAtTop(messages: messages) == "a")
    #expect(scroll.composerTopic(messages: messages, selectedTopic: nil) == "b")
    #expect(scroll.composerTopic(messages: messages, selectedTopic: "a") == "a")
    scroll.viewport.contentOffset = 300
    #expect(scroll.composerTopic(messages: messages, selectedTopic: nil) == "a")
    #expect(ConversationScrollState().composerTopic(messages: [], selectedTopic: nil) == "general chat")
}

private func message(_ id: Int, topic: String = "a", sender: Int = 1, text: String = "hello") -> Message {
    Message(id: id, sender_full_name: "Sender", sender_id: sender, content: text,
            timestamp: id, subject: topic, avatar_url: nil)
}

@Test func stickyTopicTracksGroupStartsInBothDirections() {
    let messages = [message(1), message(2), message(3, topic: "b"), message(4)]
    var scroll = ConversationScrollState()
    for (index, message) in messages.enumerated() {
        scroll.layout.placements[.message(message.id)] = .init(y: CGFloat(index * 100), height: 100, expanded: true)
    }
    #expect(scroll.topicAtTop(messages: []) == nil)
    for (offset, expected) in [(-20, "a"), (199, "a"), (200, "b"), (299, "b"), (300, "a"), (250, "b"), (100, "a")] {
        scroll.viewport.contentOffset = CGFloat(offset)
        #expect(scroll.topicAtTop(messages: messages) == expected)
    }
    scroll.timelineOrigin = 50
    scroll.viewport.insets.top = 20
    scroll.viewport.contentOffset = 230
    #expect(scroll.topicAtTop(messages: messages) == "b")
    #expect(scroll.topicAtTop(messages: messages, stickyOffset: -30) == "a")
    scroll.viewport.contentOffset = 260
    #expect(scroll.topicAtTop(messages: messages, stickyOffset: -30) == "b")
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

@Test func layoutAndCompensationPreserveAnchor() {
    var records = TimelineRecords()
    records.merge(.init(messages: [message(1), message(2, topic: "b"), message(3)], topic: nil))
    var sizes: [TimelineID: TimelineNaturalSize] = [:]
    for id in 1...3 {
        sizes[.message(id)] = .init(height: 100, bubbleMidY: 50, bubbleHeight: 80)
        sizes[.summary(id)] = .init(height: 40)
    }
    let feed = TimelineLayout.make(records: records.records, presentations: records.presentations(topic: nil), sizes: sizes, width: 320)
    let topic = TimelineLayout.make(records: records.records, presentations: records.presentations(topic: "a"), sizes: sizes, width: 320)
    #expect(feed.height == 308)
    #expect(topic.height == 248)
    #expect(topic.bubbles[.message(2)] == nil)
    let change = TimelineLayoutChange(previous: feed, next: topic, anchor: .message(3), initial: false)
    #expect(change.anchorDisplacement == 60)
    var scroll = ConversationScrollState()
    scroll.viewport.contentOffset = 80
    scroll.viewport.insets.top = 20
    let oldFrame = feed.bubbles[.message(3)]!
    let newFrame = topic.bubbles[.message(3)]!
    let before = scroll.screenY(oldFrame)
    scroll.timelineOrigin += change.anchorDisplacement
    #expect(scroll.screenY(newFrame) == before)
    scroll.settlement = .init(offset: 0, origin: 0, screenOrigin: -20, preservesPosition: true)
    let settled = scroll.screenY(newFrame)
    scroll.viewport.contentOffset = 30
    #expect(scroll.screenY(newFrame) == settled)
    #expect(TimelineLayoutChange(previous: feed, next: topic, anchor: .message(99), initial: false).anchorDisplacement == 0)
}
