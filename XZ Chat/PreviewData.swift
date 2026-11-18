//
//  PreviewData.swift
//  XZ Chat
//
//  Convenience samples for SwiftUI previews, drawn from MockData.
//

import Foundation
import SwiftUI

extension Channel {
    static let samples: [Channel] = MockData.channels
}

extension Topic {
    static let samples: [Topic] = MockData.topics(in: 1)
}

extension Message {
    /// A slice of the "general chat" topic for quick previews.
    static let samples: [Message] = Array(
        MockData.entries
            .filter { $0.channel == "everbody" && $0.message.subject == "general chat" }
            .map(\.message)
            .prefix(12)
    )
}

extension ZulipClient {
    /// Always serves mock data, regardless of ZulipConfig.useMockData.
    static let preview = ZulipClient(
        baseURL: URL(string: "https://example.invalid")!,
        email: "preview@example.com",
        apiKey: "preview",
        useMock: true
    )
}

struct ConversationPreview: PreviewProvider {
    static var previews: some View {
        Group {
            conversation(topic: "general chat")
                .previewDisplayName("Topic view")
            conversation(topic: nil)
                .previewDisplayName("Channel feed")
        }
    }

    private static func conversation(topic: String?) -> some View {
        NavigationStack {
            ConversationView(model: MessageListModel(
                client: .preview, channel: Channel.samples[0],
                topic: topic, messages: Message.samples))
        }
    }
}
