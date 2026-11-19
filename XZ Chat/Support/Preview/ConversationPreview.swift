import SwiftUI

struct ConversationPreview: PreviewProvider {
    static var previews: some View {
        Group {
            conversation(topic: "general chat")
                .previewDisplayName("Topic view")
            conversation(topic: nil)
                .previewDisplayName("Channel feed")
        }
    }

    private static func conversation(topic: String?) -> some View {
        NavigationStack {
            ConversationView(model: ConversationModel(
                client: .preview, channel: Channel.samples[0],
                topic: topic, currentUserID: MockData.currentUserID, messages: Message.samples))
        }
    }
}
