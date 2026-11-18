import SwiftUI

struct MessageListView: View {
    @State var model: MessageListModel
    @State private var composerActions: MessageComposerView.Actions?
    @State private var scrollToBottomToken = UUID()

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollViewReader { proxy in
                GeometryReader { geometry in
                    listContent(maxBubbleWidth: min(480, max(0, geometry.size.width - 32) * 0.85))
                }
                    .scrollDismissesKeyboard(.immediately)
                    .onScrollPhaseChange { _, phase in
                        if phase == .interacting {
                            composerActions?.setComposing(false)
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
                showsTopicField: model.topic == nil,
                onActionsChange: { composerActions = $0 },
                onSend: sendMessage
            )
                .padding(.horizontal)
                .padding(.bottom, 8)
                .onKeyPress(.return, phases: .down) { press in
                    guard let composerActions, composerActions.isComposing() else { return .ignored }
                    if press.modifiers.contains(.shift) {
                        composerActions.appendNewline()
                    } else {
                        composerActions.submit()
                    }
                    return .handled
                }
                .onKeyPress(.escape) {
                    guard let composerActions, composerActions.isComposing() else { return .ignored }
                    composerActions.setComposing(false)
                    return .handled
                }
        }
        .navigationTitle(model.topic ?? "#\(model.channel.name)")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { model.startPolling() }
        .onDisappear { model.stopPolling() }
        .background(Color(.systemBackground))
    }

    // MARK: - List Content

    @ViewBuilder
    private func listContent(maxBubbleWidth: CGFloat) -> some View {
        if model.topic == nil {
            // Channel feed: group by contiguous topics with headers
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: []) {
                    ForEach(groupedByContiguousTopic(), id: \.id) { section in
                        if let header = section.header, !header.isEmpty {
                            Text(header)
                                .font(.footnote).bold()
                                .textCase(.lowercase)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal)
                                .padding(.top, 8)
                        }
                        messageRows(section.messages, maxBubbleWidth: maxBubbleWidth)
                    }
                    Color.clear.frame(height: 80) // spacer so composer doesn’t cover last items
                        .id("bottom-spacer")
                }
            }
        } else {
            // Single-topic view
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    messageRows(model.messages, maxBubbleWidth: maxBubbleWidth)
                    Color.clear.frame(height: 80)
                        .id("bottom-spacer")
                }
            }
        }
    }

    // MARK: - Message Row

    private func messageRows(_ messages: [Message], maxBubbleWidth: CGFloat) -> some View {
        ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
            let joinsPrevious = index > 0 && messages[index - 1].sender_id == message.sender_id
                && messages[index - 1].subject == message.subject
            let joinsNext = index + 1 < messages.count && messages[index + 1].sender_id == message.sender_id
                && messages[index + 1].subject == message.subject
            MessageBubbleView(
                message: message,
                joinsPrevious: joinsPrevious,
                joinsNext: joinsNext,
                maxWidth: maxBubbleWidth
            )
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal)
            .padding(.top, joinsPrevious ? 2 : 12)
            .id(message.id)
        }
    }

    // MARK: - Grouping by contiguous topic

    private struct TopicSection: Identifiable {
        var id: Int? { messages.first?.id }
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

    private func sendMessage(_ text: String, topic: String) {
        Task {
            try? await model.client.send(channel: model.channel.name,
                                         topic: model.topic ?? topic,
                                         content: text)
            scrollToBottomToken = UUID()
        }
    }
}


private struct MessageBubbleView: View {
    let message: Message
    let joinsPrevious: Bool
    let joinsNext: Bool
    let maxWidth: CGFloat

    private var senderColor: Color {
        // Use the server's stable sender ID so colors survive launches and refreshes.
        let colors: [Color] = [.blue, .purple, .teal, .indigo, .pink, .brown]
        return colors[Int(message.sender_id.magnitude % UInt(colors.count))]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !joinsPrevious {
                Text(message.sender_full_name)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(senderColor)
            }

            let attributed = try? AttributedString(
                markdown: message.content,
                options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
            )
            Text(attributed ?? AttributedString(message.content))
                .font(.body)
                .foregroundStyle(.primary)

            Text(Date(timeIntervalSince1970: TimeInterval(message.timestamp)),
                 format: .dateTime.hour().minute())
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background {
            // Only the sender-side corners join adjacent messages.
            UnevenRoundedRectangle(
                topLeadingRadius: joinsPrevious ? 0 : 18,
                bottomLeadingRadius: joinsNext ? 0 : 18,
                bottomTrailingRadius: 18,
                topTrailingRadius: 18
            )
            .fill(Color(.secondarySystemBackground))
        }
        // Apply the limit outside the background so short bubbles hug their content.
        .frame(maxWidth: maxWidth, alignment: .leading)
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
