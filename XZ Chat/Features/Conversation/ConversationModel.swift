//
//  ConversationModel.swift
//  XZ Chat
//
//  View model for a channel feed (topic == nil) or a single topic.
//  Polls every 3 seconds; swap for register + /events long-polling later.
//

import Foundation
import Observation

@MainActor @Observable
final class ConversationModel {
    private(set) var messages: [Message] = []
    let client: ZulipClient
    let channel: Channel
    let initialTopic: String?
    private var pollTask: Task<Void, Never>?

    init(client: ZulipClient, channel: Channel, topic: String?, messages: [Message] = []) {
        self.client = client
        self.channel = channel
        self.initialTopic = topic
        self.messages = messages
    }

    func send(_ text: String, topic: String) async throws {
        try await client.send(channel: channel.name, topic: topic, content: text)
    }

    func currentUserID() async throws -> Int {
        try await client.currentUserID()
    }

    func startPolling() {
        guard pollTask == nil else { return }
        pollTask = Task {
            while !Task.isCancelled {
                do {
                    let incoming: [Message]
                    if let first = messages.first {
                        incoming = try await client.channelContext(channel: channel.name, startingAt: first.id)
                    } else {
                        let initial = try await client.messages(channel: channel.name, topic: initialTopic)
                        if initialTopic != nil, let first = initial.first {
                            incoming = try await client.channelContext(channel: channel.name, startingAt: first.id)
                        } else {
                            incoming = initial
                        }
                    }
                    try Task.checkCancellation()
                    messages = incoming
                } catch {
                    // Keep the visible history on transient network failure.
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
