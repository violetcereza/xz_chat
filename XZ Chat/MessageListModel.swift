//
//  MessageListModel.swift
//  XZ Chat
//
//  View model for a channel feed (topic == nil) or a single topic.
//  Polls every 3 seconds; swap for register + /events long-polling later.
//

import SwiftUI

@MainActor @Observable
final class MessageListModel {
    var messages: [Message] = []
    let client: ZulipClient
    let channel: Channel
    let topic: String?   // nil = whole channel feed
    private var pollTask: Task<Void, Never>?

    init(client: ZulipClient, channel: Channel, topic: String?, messages: [Message] = []) {
        self.client = client
        self.channel = channel
        self.topic = topic
        self.messages = messages
    }

    func startPolling() {
        guard pollTask == nil else { return }
        pollTask = Task {
            while !Task.isCancelled {
                if let m = try? await client.messages(channel: channel.name, topic: topic) {
                    messages = m
                }
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }
}
