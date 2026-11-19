import SwiftUI

struct ChannelListView: View {
    let connection: ConnectionStore
    @State private var channels: [Channel] = []
    @State private var navigationPath: [Channel] = []
    @State private var showsConnections = false
    @State private var isLoading = false
    @State private var loadFailed = false
    @State private var requestID = UUID()

    var body: some View {
        NavigationStack(path: $navigationPath) {
            List(channels) { channel in
                NavigationLink(channel.name, value: channel)
            }
            .overlay {
                if connection.client == nil {
                    ContentUnavailableView {
                        Label("Sign in to view channels", systemImage: "person.crop.circle")
                    } actions: {
                        Button("Server Connections") { showsConnections = true }
                    }
                } else if isLoading && channels.isEmpty {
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
                    Button("Server connections", systemImage: "gearshape") { showsConnections = true }
                }
            }
            .sheet(isPresented: $showsConnections) {
                ServerConnectionsView(connection: connection)
            }
            .navigationDestination(for: Channel.self) { channel in
                if let client = connection.client {
                    ChannelConversationView(client: client, channel: channel, currentUserID: connection.currentUserID, onBack: {
                        navigationPath.removeAll()
                    })
                    .id(connection.identity)
                }
            }
            .task(id: connection.identity) {
                navigationPath.removeAll()
                channels = []
                await loadChannels()
            }
        }
    }

    private func loadChannels() async {
        let request = UUID()
        requestID = request
        let identity = connection.identity
        loadFailed = false
        guard let client = connection.client else { isLoading = false; return }
        isLoading = true
        do {
            try await connection.resolveCurrentUserID()
            try Task.checkCancellation()
            guard connection.identity == identity, requestID == request else { return }
            let loaded = try await client.channels()
            try Task.checkCancellation()
            guard connection.identity == identity, requestID == request else { return }
            channels = loaded
            isLoading = false
        } catch {
            guard !Task.isCancelled, connection.identity == identity, requestID == request else { return }
            isLoading = false
            if (error as? URLError)?.code == .userAuthenticationRequired {
                connection.credentialsRejected(for: identity)
            }
            loadFailed = true
        }
    }
}

#Preview {
    ContentView()
}
