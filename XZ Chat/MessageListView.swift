//
//  MessageListView.swift
//  XZ Chat
//
//  Used for both the channel feed and the topic view, plus the composer.
//

import SwiftUI

struct MessageListView: View {
    @State var model: MessageListModel
    @State private var draft = ""
    @State private var newTopic = ""   // used only in channel-feed mode

    var body: some View {
        ScrollViewReader { proxy in
            List(model.messages) { m in
                VStack(alignment: .leading, spacing: 2) {
                    Text(m.sender_full_name).font(.caption).bold()
                    if model.topic == nil, let s = m.subject {
                        Text(s).font(.caption2).foregroundStyle(.secondary)
                    }
                    Text((try? AttributedString(
                            markdown: m.content,
                            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
                         ?? AttributedString(m.content))
                }
                .id(m.id)
            }
            .listStyle(.plain)
            .onChange(of: model.messages.last?.id) { _, lastID in
                if let lastID { proxy.scrollTo(lastID, anchor: .bottom) }
            }
        }
        .navigationTitle(model.topic ?? "#\(model.channel.name)")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { composer }
        .onAppear { model.startPolling() }
        .onDisappear { model.stopPolling() }
    }

    private var composer: some View {
        VStack(spacing: 6) {
            if model.topic == nil {
                TextField("Topic", text: $newTopic).textFieldStyle(.roundedBorder)
            }
            HStack {
                TextField("Message", text: $draft, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                Button("Send") {
                    let text = draft
                    draft = ""
                    Task {
                        try? await model.client.send(channel: model.channel.name,
                                                     topic: model.topic ?? newTopic,
                                                     content: text)
                    }
                }
                .disabled(draft.isEmpty || (model.topic == nil && newTopic.isEmpty))
            }
        }
        .padding()
        .background(.bar)
    }
}

struct MessageListView_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            // Topic view
            NavigationStack {
                MessageListView(model: MessageListModel(
                    client: .preview, channel: Channel.samples[0],
                    topic: "general chat", messages: Message.samples))
            }
            .previewDisplayName("Topic view")

            // Channel feed (shows topic field in composer)
            NavigationStack {
                MessageListView(model: MessageListModel(
                    client: .preview, channel: Channel.samples[0],
                    topic: nil, messages: Message.samples))
            }
            .previewDisplayName("Channel feed")
        }
    }
}
