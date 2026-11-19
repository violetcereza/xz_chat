import SwiftUI

/// Resolves the channel's latest topic before presenting its timeline.
struct ChannelConversationView: View {
    let client: ZulipClient
    let channel: Channel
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
        .task { if model == nil { await load() } }
    }

    private func load() async {
        failed = false
        do {
            let messages = try await client.messages(channel: channel.name, topic: nil)
            try Task.checkCancellation()
            let latest = messages.max { ($0.timestamp, $0.id) < ($1.timestamp, $1.id) }
            let topic = latest?.subject.flatMap { $0.isEmpty ? nil : $0 } ?? "general chat"
            model = ConversationModel(client: client, channel: channel, topic: topic, messages: messages)
        } catch is CancellationError {
        } catch {
            failed = true
        }
    }
}
