import SwiftUI

struct MessageListView: View {
    @State var model: MessageListModel
    @State private var draft = ""
    @State private var newTopic = ""   // used only in channel-feed mode
    @FocusState private var isComposing: Bool
    @State private var scrollToBottomToken = UUID()

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollViewReader { proxy in
                listContent
                    .scrollDismissesKeyboard(.immediately)
                    .onScrollPhaseChange { _, phase in
                        if phase == .interacting {
                            isComposing = false
                        }
                    }
                    .onChange(of: model.messages.last?.id) { oldValue, newValue in
                        if let newValue { proxy.scrollTo(newValue, anchor: .bottom) }
                    }
                    .onChange(of: scrollToBottomToken) {
                        if let lastID = model.messages.last?.id { proxy.scrollTo(lastID, anchor: .bottom) }
                    }
            }

            MessageComposerView(
                draft: $draft,
                newTopic: $newTopic,
                isComposing: $isComposing,
                showsTopicField: model.topic == nil,
                onSend: sendDraft
            )
                .padding(.horizontal)
                .padding(.bottom, 8)
                .animation(.snappy, value: isComposing)
        }
        .navigationTitle(model.topic ?? "#\(model.channel.name)")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { model.startPolling() }
        .onDisappear { model.stopPolling() }
        .background(Color(.systemBackground))
    }

    // MARK: - List Content

    @ViewBuilder
    private var listContent: some View {
        if model.topic == nil {
            // Channel feed: group by contiguous topics with headers
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12, pinnedViews: []) {
                    ForEach(groupedByContiguousTopic(), id: \.id) { section in
                        if let header = section.header, !header.isEmpty {
                            Text(header)
                                .font(.footnote).bold()
                                .textCase(.lowercase)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal)
                                .padding(.top, 8)
                        }
                        ForEach(section.messages) { m in
                            messageBubble(for: m)
                                .id(m.id)
                                .padding(.horizontal)
                        }
                    }
                    Color.clear.frame(height: 80) // spacer so composer doesn’t cover last items
                        .id("bottom-spacer")
                }
            }
        } else {
            // Single-topic view
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(model.messages) { m in
                        messageBubble(for: m)
                            .id(m.id)
                            .padding(.horizontal)
                    }
                    Color.clear.frame(height: 80)
                        .id("bottom-spacer")
                }
            }
        }
    }

    // MARK: - Message Row

    @ViewBuilder
    private func messageBubble(for m: Message) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                // Optional avatar placeholder circle
                Circle()
                    .fill(Color.secondary.opacity(0.2))
                    .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(m.sender_full_name).font(.caption).bold()
                    if model.topic == nil, let s = m.subject {
                        Text(s).font(.caption2).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if let date = Date(timeIntervalSince1970: TimeInterval(m.timestamp)) as Date? {
                    Text(date.formatted(date: .omitted, time: .shortened))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            let attributed = (try? AttributedString(
                markdown: m.content,
                options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            Text(attributed ?? AttributedString(m.content))
        }
    }

    // MARK: - Grouping by contiguous topic

    private struct TopicSection: Identifiable {
        let id = UUID()
        let header: String?
        let messages: [Message]
    }

    private func groupedByContiguousTopic() -> [TopicSection] {
        var sections: [TopicSection] = []
        var currentTopic: String? = nil
        var bucket: [Message] = []
        for m in model.messages {
            let t = m.subject ?? ""
            if currentTopic == nil {
                currentTopic = t
                bucket = [m]
            } else if t == currentTopic {
                bucket.append(m)
            } else {
                sections.append(TopicSection(header: currentTopic, messages: bucket))
                currentTopic = t
                bucket = [m]
            }
        }
        if !bucket.isEmpty { sections.append(TopicSection(header: currentTopic, messages: bucket)) }
        return sections
    }

    private func sendDraft() {
        guard !draft.isEmpty else { return }
        let text = draft
        draft = ""
        isComposing = false
        Task {
            try? await model.client.send(channel: model.channel.name,
                                         topic: model.topic ?? newTopic,
                                         content: text)
            scrollToBottomToken = UUID()
        }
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

            // Channel feed (shows topic field and topic headers)
            NavigationStack {
                MessageListView(model: MessageListModel(
                    client: .preview, channel: Channel.samples[0],
                    topic: nil, messages: Message.samples))
            }
            .previewDisplayName("Channel feed")
        }
    }
}
