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
    var topic: String?   // Display filter; changing it never replaces the channel history.
    private let initialTopic: String?
    private var pollTask: Task<Void, Never>?

    init(client: ZulipClient, channel: Channel, topic: String?, messages: [Message] = []) {
        self.client = client
        self.channel = channel
        self.topic = topic
        self.initialTopic = topic
        self.messages = messages
    }

    struct TimelineRow: Identifiable {
        let message: Message
        var summarizedMessages: [Message]
        nonisolated enum ID: Hashable, Sendable {
            case message(Int)
            case summary(Int)
        }

        var id: ID { isSummary ? .summary(message.id) : .message(message.id) }
        var isSummary: Bool { !summarizedMessages.isEmpty }

        var topics: [String] {
            var seen: Set<String> = []
            return summarizedMessages.compactMap { message in
                let topic = message.subject ?? ""
                return seen.insert(topic).inserted ? topic : nil
            }
        }

        var participants: [Message] {
            var seen: Set<Int> = []
            return summarizedMessages.filter { seen.insert($0.sender_id).inserted }
        }
    }

    /// All off-topic activity between selected-topic messages shares one summary.
    var timelineRows: [TimelineRow] {
        Self.timelineRows(messages: messages, topic: topic)
    }

    static func timelineRows(messages: [Message], topic: String?) -> [TimelineRow] {
        var rows: [TimelineRow] = []
        for message in messages {
            if let topic, message.subject != topic {
                if let last = rows.last, last.isSummary {
                    rows[rows.count - 1].summarizedMessages.append(message)
                } else {
                    rows.append(TimelineRow(message: message, summarizedMessages: [message]))
                }
            } else {
                rows.append(TimelineRow(message: message, summarizedMessages: []))
            }
        }
        return rows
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
