import SwiftUI

struct ContentView: View {
    @State private var connection = ConnectionStore()

    var body: some View {
        ChannelListView(connection: connection)
    }
}

#Preview {
    ContentView()
}
