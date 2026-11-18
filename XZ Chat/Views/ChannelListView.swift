//
//  ChannelListView.swift
//  XZ Chat
//

import SwiftUI

struct ChannelListView: View {
    let client: ZulipClient
    @State private var channels: [Channel]

    init(client: ZulipClient, channels: [Channel] = []) {
        self.client = client
        _channels = State(initialValue: channels)
    }

    var body: some View {
        NavigationStack {
            List(channels) { ch in
                NavigationLink(ch.name, value: ch)
            }
            .navigationTitle("Channels")
            .navigationDestination(for: Channel.self) {
                TopicListView(client: client, channel: $0)
            }
            .task {
                if let loaded = try? await client.channels() { channels = loaded }
            }
        }
    }
}

struct ChannelListView_Previews: PreviewProvider {
    static var previews: some View {
        ChannelListView(client: .preview, channels: Channel.samples)
    }
}
