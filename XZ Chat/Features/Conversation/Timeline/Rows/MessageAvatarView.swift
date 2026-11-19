import SwiftUI

struct MessageAvatarView: View {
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
        .background(Color(.systemBackground))
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}
