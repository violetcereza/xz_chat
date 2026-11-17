//
//  ContentView.swift
//  XZ Chat
//
//  Created by Violet Clarkberg on 11/17/26.
//

import SwiftUI

struct ContentView: View {
    private let client = ZulipClient(
        baseURL: ZulipConfig.serverURL,
        email: ZulipConfig.email,
        apiKey: ZulipConfig.apiKey
    )

    var body: some View {
        ChannelListView(client: client)
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ChannelListView(client: .preview, channels: Channel.samples)
    }
}
