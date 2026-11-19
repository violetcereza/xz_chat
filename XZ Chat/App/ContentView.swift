import SwiftUI

struct ContentView: View {
    @AppStorage("useMockConnection") private var useMock = ZulipConfig.useMockData

    private var client: ZulipClient {
        ZulipClient(
            baseURL: ZulipConfig.serverURL,
            email: ZulipConfig.email,
            apiKey: ZulipConfig.apiKey,
            useMock: useMock
        )
    }

    var body: some View {
        ChannelListView(client: client, useMock: $useMock)
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ChannelListView(client: .preview, useMock: .constant(true), channels: Channel.samples)
    }
}
