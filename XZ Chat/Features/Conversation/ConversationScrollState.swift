import SwiftUI

/// Geometry is viewport-relative and contains only rows realized by the lazy stack.
struct ConversationScrollState {
    var frames: [TimelineID: CGRect] = [:]
    var viewportHeight: CGFloat = 0
    var isAtBottom = true

    /// The usable viewport excludes safe-area insets; content offsets start at -topInset.
    static func maximumOffset(contentHeight: CGFloat, viewportHeight: CGFloat, topInset: CGFloat) -> CGFloat {
        max(-topInset, contentHeight - viewportHeight - topInset)
    }

    var centerMessageID: TimelineID? {
        frames.filter { $0.value.maxY > 0 && $0.value.minY < viewportHeight }
            .min { abs($0.value.midY - viewportHeight / 2) < abs($1.value.midY - viewportHeight / 2) }?.key
    }

    func anchor(for id: TimelineID?) -> UnitPoint {
        guard let id, let frame = frames[id], viewportHeight > frame.height else { return .center }
        return UnitPoint(x: 0.5, y: min(1, max(0, frame.minY / (viewportHeight - frame.height))))
    }

    func topicAtTop(presentations: [TimelinePresentation], stickyOffset: CGFloat) -> String? {
        let realized = presentations.filter { frames[$0.row.id] != nil }
        let crossed = realized.last { (frames[$0.row.id]?.minY ?? .infinity) + 12 <= stickyOffset }
        return (crossed ?? realized.first)?.row.message.subject
    }

    func composerTopic(messages: [Message], selectedTopic: String?, stickyTopic: String?) -> String {
        let topic = selectedTopic ?? (isAtBottom ? messages.last?.subject : stickyTopic)
        return topic.flatMap { $0.isEmpty ? nil : $0 } ?? "general chat"
    }
}
