import SwiftUI

/// Loads the channel's latest messages before presenting its feed.
struct ChannelConversationView: View {
    let client: ZulipClient
    let channel: Channel
    let currentUserID: Int?
    let onBack: () -> Void
    @State private var model: ConversationModel?
    @State private var failed = false

    var body: some View {
        Group {
            if let model {
                ConversationView(model: model, onBack: onBack)
            } else if failed {
                ContentUnavailableView {
                    Label("Unable to load conversation", systemImage: "wifi.exclamationmark")
                } actions: {
                    Button("Retry") { Task { await load() } }
                }
            } else {
                ProgressView()
            }
        }
        // Keep navigation insets consistent while loading and after the feed appears.
//        .toolbar(.hidden, for: .navigationBar)
        .background { ConversationBackGesture() }
        .task { if model == nil { await load() } }
    }

    private func load() async {
        failed = false
        do {
            let messages = try await client.messages(channel: channel.name, topic: nil)
            try Task.checkCancellation()
            model = ConversationModel(client: client, channel: channel, topic: nil, currentUserID: currentUserID, messages: messages)
        } catch is CancellationError {
        } catch {
            failed = true
        }
    }
}
