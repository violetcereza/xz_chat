import SwiftUI

struct ComposerTopicBanner: View {
    let topic: String
    let onEdit: () -> Void

    var body: some View {
        Button(action: onEdit) {
            HStack(spacing: 8) {
                Text(topic)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "pencil")
                    .font(.body)
            }
            .padding(.horizontal, 15)
            .frame(minHeight: 36)
            .background(Color(.systemBackground), in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(
                        LinearGradient(
                            colors: [.gray.opacity(0.5), .gray.opacity(0.2)],
                            startPoint: .center,
                            endPoint: .trailing
                        ),
                        lineWidth: 1
                    )
            }
            .padding(.horizontal, 6)
            .padding(.top, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Edit topic: \(topic)")
    }
}
