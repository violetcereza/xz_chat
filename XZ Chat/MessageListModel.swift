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

    struct TimelineRow: Identifiable {
        let message: Message
        var summarizedMessages: [Message]
        var id: Int { message.id }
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
                if let m = try? await client.messages(channel: channel.name, topic: topic) {
                    if topic != nil, let first = m.first {
                        if let context = try? await client.channelContext(channel: channel.name, startingAt: first.id) {
                            messages = context
                        }
                    } else {
                        messages = m
                    }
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
