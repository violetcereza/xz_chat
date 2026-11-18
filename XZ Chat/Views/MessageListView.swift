import SwiftUI

struct MessageListView: View {
    @State var model: MessageListModel
    // SwiftUI updates this ID as the user scrolls and preserves its position on relayout.
    @State private var centeredMessageID: Message.ID?

    var body: some View {
        GeometryReader { geometry in
            listContent(maxBubbleWidth: min(480, max(0, geometry.size.width - 32) * 0.85))
                .scrollDismissesKeyboard(.immediately)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    MessageComposerView(
                        suggestedTopic: composerTopic,
                        allowsTopicEditing: model.topic == nil,
                        onSend: sendMessage
                    )
                }
        }
        .navigationTitle(model.topic ?? "#\(model.channel.name)")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { model.startPolling() }
        .onDisappear { model.stopPolling() }
        .background(Color(.systemBackground))
    }

    private var composerTopic: String {
        let topic = model.topic
            ?? model.messages.first(where: { $0.id == centeredMessageID })?.subject
        guard let topic, !topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "general chat"
        }
        return topic
    }

    // MARK: - List Content

    private func listContent(maxBubbleWidth: CGFloat) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                // One stable child per message, even when a topic header is present.
                ForEach(Array(model.messages.enumerated()), id: \.element.id) { index, message in
                    let previous = index > 0 ? model.messages[index - 1] : nil
                    let next = index + 1 < model.messages.count ? model.messages[index + 1] : nil
                    let joinsPrevious = previous?.sender_id == message.sender_id
                        && previous?.subject == message.subject
                    let joinsNext = next?.sender_id == message.sender_id
                        && next?.subject == message.subject
                    VStack(alignment: .leading, spacing: 0) {
                        if model.topic == nil,
                           previous == nil || previous?.subject != message.subject,
                           let topic = message.subject, !topic.isEmpty {
                            Text(topic)
                                .font(.footnote.bold())
                                .textCase(.lowercase)
                                .foregroundStyle(.secondary)
                                .padding(.top, 8)
                        }
                        MessageBubbleView(
                            message: message,
                            joinsPrevious: joinsPrevious,
                            joinsNext: joinsNext,
                            maxWidth: maxBubbleWidth
                        )
                        .padding(.top, joinsPrevious ? 2 : 12)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)
                    .id(message.id)
                }
            }
            .scrollTargetLayout()
            .padding(.bottom, 8)
        }
        .scrollPosition(id: $centeredMessageID, anchor: .center)
        .onChange(of: model.messages.map(\.id), initial: true) { oldIDs, newIDs in
            preserveCenter(from: oldIDs, to: newIDs)
        }
    }

    private func preserveCenter(from oldIDs: [Message.ID], to newIDs: [Message.ID]) {
        guard let centeredMessageID else {
            // Choose an initial position only; incoming and sent messages don't move it.
            self.centeredMessageID = newIDs.last
            return
        }
        guard !newIDs.contains(centeredMessageID) else { return }

        // A refresh can remove the anchor. Prefer its closest surviving neighbor
        // in the previous ordering rather than jumping to the newest message.
        let survivingIDs = Set(newIDs)
        if let previousIndex = oldIDs.firstIndex(of: centeredMessageID),
           let neighbor = oldIDs.enumerated()
            .filter({ survivingIDs.contains($0.element) })
            .min(by: { abs($0.offset - previousIndex) < abs($1.offset - previousIndex) }) {
            self.centeredMessageID = neighbor.element
        } else {
            self.centeredMessageID = newIDs.first
        }
    }

    private func sendMessage(_ text: String, topic: String) {
        Task {
            try? await model.client.send(channel: model.channel.name,
                                         topic: topic,
                                         content: text)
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
