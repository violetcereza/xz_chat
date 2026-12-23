import SwiftUI

@main
struct XZ_ChatApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ContentView: View {
    @State private var connection = ConnectionStore()

    var body: some View {
        ChannelListView(connection: connection)
    }
}

#Preview {
    ContentView()
}

// MARK: - Default server

/// Default server offered by the sign-in form. Credentials belong to the saved account.
enum ZulipConfig {
    static let serverURL = URL(string: "https://everdark.zulipchat.com")!
}
