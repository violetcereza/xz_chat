//
//  TopicListView.swift
//  XZ Chat
//

import SwiftUI

struct TopicListView: View {
    let client: ZulipClient
    let channel: Channel
    @State private var topics: [Topic]

    init(client: ZulipClient, channel: Channel, topics: [Topic] = []) {
        self.client = client
        self.channel = channel
        _topics = State(initialValue: topics)
    }

    var body: some View {
        List {
            NavigationLink("All messages") {
                ConversationView(model: .init(client: client, channel: channel, topic: nil))
            }
            ForEach(topics) { t in
                NavigationLink(t.name) {
                    ConversationView(model: .init(client: client, channel: channel, topic: t.name))
                }
            }
        }
        .navigationTitle(channel.name)
        .task {
            if let loaded = try? await client.topics(in: channel.stream_id) { topics = loaded }
        }
    }
}

struct TopicListView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack {
            TopicListView(client: .preview, channel: Channel.samples[0], topics: Topic.samples)
        }
    }
}
