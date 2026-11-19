import SwiftUI

struct TopicActivitySummaryView: View {
    let row: TimelineRow
    let baseURL: URL
    let onOpenFeed: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .subheadline) private var textSize: CGFloat = 10.5

    var body: some View {
        ScrollView(.horizontal) {
            Button(action: onOpenFeed) {
                HStack(spacing: 8.4) {
                    count
                    HStack(spacing: 5.6) {
                        ForEach(row.topics, id: \.self) { topic in
                            TopicPill(text: topic)
                        }
                    }
                    participants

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
                MessageAvatarView(message: message, baseURL: baseURL)
                    .scaleEffect(0.7)
                    .frame(width: 22.4, height: 22.4)
                    .saturation(0)
//                    .brightness(colorScheme == .dark ? 0 : 0.1)
                    .modifier(ConditionalInvert(isDark: colorScheme == .dark))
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
}

private struct ConditionalInvert: ViewModifier {
    let isDark: Bool
    func body(content: Content) -> some View {
        if isDark {
            content.colorInvert()
        } else {
            content
        }
    }
}
