import SwiftUI

struct TopicPill: View {
    let text: String
    var body: some View {
        Text(text.isEmpty ? "general chat" : text)
            .font(.system(size: 11)) // similar to footnote/caption scale used elsewhere
            .foregroundStyle(.secondary)
            .fixedSize()
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .overlay(
                Capsule()
                    .stroke(Color.secondary.opacity(0.4), lineWidth: 1)
            )
    }
}
