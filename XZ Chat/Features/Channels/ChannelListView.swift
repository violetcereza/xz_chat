import SwiftUI

struct ChannelListView: View {
    let client: ZulipClient
    @Binding var useMock: Bool
    @State private var channels: [Channel]
    @State private var navigationPath: [Channel] = []
    @State private var showsConnections = false
    @State private var isLoading = false
    @State private var loadFailed = false

    init(client: ZulipClient, useMock: Binding<Bool>, channels: [Channel] = []) {
        self.client = client
        _useMock = useMock
        _channels = State(initialValue: channels)
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            List(channels) { channel in
                NavigationLink(channel.name, value: channel)
            }
            .overlay {
                if isLoading && channels.isEmpty {
                    ProgressView()
                } else if loadFailed {
                    ContentUnavailableView {
                        Label("Unable to load channels", systemImage: "wifi.exclamationmark")
                    } actions: {
                        Button("Retry") { Task { await loadChannels() } }
                    }
                }
            }
            .navigationTitle("Channels")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Server connections", systemImage: "gearshape") {
                        showsConnections = true
                    }
                }
            }
            .sheet(isPresented: $showsConnections) {
                ServerConnectionsView(useMock: $useMock)
            }
            .navigationDestination(for: Channel.self) {
                ChannelConversationView(client: client, channel: $0, onBack: {
                    navigationPath.removeAll()
                })
            }
            .task(id: client.useMock) {
                channels = []
                await loadChannels()
            }
        }
    }

    private func loadChannels() async {
        isLoading = true
        loadFailed = false
        do {
            let loaded = try await client.channels()
            try Task.checkCancellation()
            channels = loaded
            isLoading = false
        } catch {
            guard !Task.isCancelled else { return }
            isLoading = false
            loadFailed = true
        }
    }
}

struct ChannelListView_Previews: PreviewProvider {
    static var previews: some View {
        ChannelListView(client: .preview, useMock: .constant(true), channels: Channel.samples)
    }
}
