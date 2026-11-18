import SwiftUI

struct MessageListView: View {
    @State var model: MessageListModel
    // SwiftUI updates this ID as the user scrolls and preserves its position on relayout.
    @State private var centeredMessageID: Message.ID?
    @State private var currentUserID: Int?

    var body: some View {
        GeometryReader { geometry in
            listContent(maxBubbleWidth: min(480, max(0, geometry.size.width - 72) * 0.85))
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
        .task { currentUserID = try? await model.client.currentUserID() }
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
        let rows = model.timelineRows
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                // One stable child per message, even when a topic header is present.
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    let message = row.message
                    let previous = index > 0 && !rows[index - 1].isSummary ? rows[index - 1].message : nil
                    let next = index + 1 < rows.count && !rows[index + 1].isSummary ? rows[index + 1].message : nil
                    let joinsPrevious = previous?.sender_id == message.sender_id
                        && previous?.subject == message.subject
                    let joinsNext = next?.sender_id == message.sender_id
                        && next?.subject == message.subject
                    VStack(alignment: .leading, spacing: 0) {
                        if row.isSummary {
                            TopicActivitySummaryView(
                                row: row, client: model.client, channel: model.channel
                            )
                            .padding(.vertical, 20)
                        } else {
                        if model.topic == nil,
                           previous == nil || previous?.subject != message.subject,
                           let topic = message.subject, !topic.isEmpty {
                            NavigationLink {
                                MessageListView(model: .init(
                                    client: model.client,
                                    channel: model.channel,
                                    topic: topic
                                ))
                            } label: {
                                Text(topic)
                                    .font(.footnote.bold())
                                    .textCase(.lowercase)
                                    .foregroundStyle(.secondary)
                                    .padding(.top, 8)
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Opens this topic")
                        }
                        let isOutgoing = message.sender_id == currentUserID
                        HStack(alignment: .bottom, spacing: 8) {
                            if isOutgoing { Spacer(minLength: 0) }
                            if !isOutgoing {
                                MessageAvatarView(message: message, baseURL: model.client.baseURL)
                                    .opacity(joinsNext ? 0 : 1)
                            }
                            MessageBubbleView(
                                message: message,
                                joinsPrevious: joinsPrevious,
                                joinsNext: joinsNext,
                                isOutgoing: isOutgoing,
                                maxWidth: maxBubbleWidth
                            )
                            if !isOutgoing { Spacer(minLength: 0) }
                        }
                        .padding(.top, index > 0 && rows[index - 1].isSummary ? 0 : (joinsPrevious ? 2 : 12))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, row.isSummary ? 0 : 16)
                    .id(message.id)
                }
            }
            .scrollTargetLayout()
            .padding(.bottom, 8)
        }
        .scrollPosition(id: $centeredMessageID, anchor: .center)
        .onChange(of: rows.map(\.id), initial: true) { oldIDs, newIDs in
            preserveCenter(from: oldIDs, to: newIDs)
        }
    }

    private func preserveCenter(from oldIDs: [Message.ID], to newIDs: [Message.ID]) {
        guard let centeredMessageID else {
            // Choose an initial position only; incoming and sent messages don't move it.
            self.centeredMessageID = model.timelineRows.last(where: { !$0.isSummary })?.id ?? newIDs.last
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


private struct TopicActivitySummaryView: View {
    let row: MessageListModel.TimelineRow
    let client: ZulipClient
    let channel: Channel
    @ScaledMetric(relativeTo: .subheadline) private var textSize: CGFloat = 10.5

    var body: some View {
        ScrollView(.horizontal) {
            NavigationLink {
                MessageListView(model: .init(
                    client: client, channel: channel, topic: nil
                ))
            } label: {
                HStack(spacing: 8.4) {
                    participants
                    count
                    topicPills
                }
                .padding(.horizontal, 16)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the channel feed")
        }
        .scrollIndicators(.hidden)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var participants: some View {
        HStack(spacing: -7) {
            ForEach(Array(row.participants.prefix(4)), id: \.sender_id) { message in
                MessageAvatarView(message: message, baseURL: client.baseURL)
                    .scaleEffect(0.7)
                    .frame(width: 22.4, height: 22.4)
                    .overlay(Circle().stroke(Color(.systemBackground), lineWidth: 1.4))
            }
        }
    }

    private var count: some View {
        Text(row.summarizedMessages.count == 1 ? "1 message" : "\(row.summarizedMessages.count) messages")
            .font(.system(size: textSize))
            .foregroundStyle(.secondary)
            .fixedSize()
    }

    private var topicPills: some View {
        HStack(spacing: 5.6) {
            ForEach(row.topics, id: \.self) { topic in
                Text(topic.isEmpty ? "general chat" : topic)
                    .font(.system(size: textSize))
                    .foregroundStyle(.white)
                    .fixedSize()
                    .padding(.horizontal, 9.8)
                    .padding(.vertical, 4.2)
                    .background(Color(.lightGray), in: Capsule())
            }
        }
    }
}

private struct MessageBubbleView: View {
    let message: Message
    let joinsPrevious: Bool
    let joinsNext: Bool
    let isOutgoing: Bool
    let maxWidth: CGFloat

    private var senderColor: Color {
        // Use the server's stable sender ID so colors survive launches and refreshes.
        let colors: [Color] = [.blue, .purple, .teal, .indigo, .pink, .brown]
        return colors[Int(message.sender_id.magnitude % UInt(colors.count))]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !joinsPrevious && !isOutgoing {
                Text(message.sender_full_name)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isOutgoing ? .white : senderColor)
            }

            let attributed = try? AttributedString(
                markdown: message.content,
                options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
            )
            Text(attributed ?? AttributedString(message.content))
                .font(.body)
                .foregroundStyle(isOutgoing ? Color.white : Color.primary)
                .tint(isOutgoing ? .white : .accentColor)

            Text(Date(timeIntervalSince1970: TimeInterval(message.timestamp)),
                 format: .dateTime.hour().minute())
                .font(.caption2)
                .foregroundStyle(isOutgoing ? Color.white.opacity(0.8) : Color.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background {
            // Only the sender-side corners join adjacent messages.
            UnevenRoundedRectangle(
                topLeadingRadius: !isOutgoing && joinsPrevious ? 3 : 18,
                bottomLeadingRadius: !isOutgoing && joinsNext ? 3 : 18,
                bottomTrailingRadius: isOutgoing && joinsNext ? 3 : 18,
                topTrailingRadius: isOutgoing && joinsPrevious ? 3 : 18
            )
            .fill(isOutgoing ? Color(red: 0.05, green: 0.32, blue: 0.78) : Color(.secondarySystemBackground))
        }
        // Apply the limit outside the background so short bubbles hug their content.
        .frame(maxWidth: maxWidth, alignment: isOutgoing ? .trailing : .leading)
    }
}

private struct MessageAvatarView: View {
    let message: Message
    let baseURL: URL

    private var avatarURL: URL? {
        guard let path = message.avatar_url, !path.isEmpty else { return nil }
        return URL(string: path, relativeTo: baseURL)?.absoluteURL
    }

    private var initials: String {
        message.sender_full_name.split(separator: " ").prefix(2)
            .compactMap { $0.first }.map(String.init).joined().uppercased()
    }

    var body: some View {
        AsyncImage(url: avatarURL) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                Circle()
                    .fill(Color(hue: Double(message.sender_id.magnitude % 12) / 12,
                                saturation: 0.35, brightness: 0.85))
                    .overlay {
                        Text(initials)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.black)
                    }
            }
        }
        .frame(width: 32, height: 32)
        .clipShape(Circle())
        .accessibilityHidden(true)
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
