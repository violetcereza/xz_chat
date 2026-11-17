//
//  MockStore.swift
//  XZ Chat
//
//  In-memory stand-in for the Zulip server when ZulipConfig.useMockData is on.
//  An actor so polling and sending can't race each other.
//

import Foundation

actor MockStore {
    static let shared = MockStore()

    @MainActor
    private var entries: [MockData.Entry] = MockData.entries
    @MainActor
    private var nextID: Int = (MockData.entries.map { $0.message.id }.max() ?? 0) + 1
    
    @MainActor
    func channels() -> [Channel] {
        MockData.channels
    }

    @MainActor
    func topics(in channelID: Int) -> [Topic] {
        guard let name = MockData.channels.first(where: { $0.stream_id == channelID })?.name else { return [] }
        return MockData.topics(forChannelNamed: name, in: entries)
    }

    @MainActor
    func messages(channel: String, topic: String?, count: Int) -> [Message] {
        entries
            .filter { $0.channel == channel && (topic == nil || $0.message.subject == topic) }
            .map(\.message)
            .sorted { $0.id < $1.id }
            .suffix(count)
            .map { $0 }
    }

    @MainActor
    func send(channel: String, topic: String, content: String) {
        let message = Message(id: nextID,
                              sender_full_name: MockData.currentUserName,
                              sender_id: MockData.currentUserID,
                              content: content,
                              timestamp: Int(Date().timeIntervalSince1970),
                              subject: topic,
                              avatar_url: nil)
        nextID += 1
        entries.append(MockData.Entry(channel: channel, message: message))
    }
}
