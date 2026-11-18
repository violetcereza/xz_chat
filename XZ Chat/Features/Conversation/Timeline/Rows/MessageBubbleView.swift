import SwiftUI

struct MessageBubbleView: View {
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
