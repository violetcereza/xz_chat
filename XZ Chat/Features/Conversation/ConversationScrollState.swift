import SwiftUI

struct TimelineScrollSettlement {
    let offset: CGFloat
    let origin: CGFloat
    let screenOrigin: CGFloat
    let preservesPosition: Bool
}

struct TimelineScrollGeometry: Equatable {
    let offset: CGFloat
    let size: CGSize
    let contentHeight: CGFloat
    let insets: EdgeInsets
}

/// Conversation-owned viewport and compensation, independent of row styling.
struct ConversationScrollState {
    var centerMessageID: TimelineID?
    var navigationAnchorID: TimelineID?
    var viewport = TimelineViewport()
    var layout = TimelineLayout()
    var timelineOrigin: CGFloat = 0
    var contentExtent: CGFloat = 0
    var isTransitioning = false
    var settlement: TimelineScrollSettlement?
    var hasPositionedInitially = false

    var displayedOrigin: CGFloat {
        // During rebasing, compensate the *observed* offset, not a requested offset.
        // This keeps content stationary even if SwiftUI applies scrolling a layout later.
        if let settlement = settlement, settlement.preservesPosition {
            return settlement.screenOrigin + viewport.contentOffset
        }
        return timelineOrigin
    }

    /// Clamp the final animated origin before publishing the destination layout.
    /// Short histories are bottom aligned; tall histories cannot expose either edge.
    func destinationOrigin(for next: TimelineLayout, proposed: CGFloat, initial: Bool) -> CGFloat {
        guard let bottom = next.bubbles.values.map(\.maxY).max(), viewport.size.height > 0 else { return proposed }
        let visibleTop = viewport.contentOffset + viewport.insets.top
        let visibleBottom = viewport.contentOffset + viewport.size.height - viewport.insets.bottom
        let minimum = visibleBottom - bottom
        if initial || minimum > visibleTop { return minimum }
        return min(visibleTop, max(minimum, proposed))
    }

    var restingOrigin: CGFloat {
        guard let bottom = layout.bubbles.values.map(\.maxY).max() else { return 0 }
        return max(0, viewport.size.height - viewport.insets.top - viewport.insets.bottom - bottom)
    }

    func screenY(_ frame: CGRect) -> CGFloat {
        displayedOrigin + frame.midY - viewport.contentOffset - viewport.insets.top
    }


    /// The last contiguous topic group whose leading edge crossed the viewport top.
    /// Uses row origins (including headers), not bubble centers or composer selection.
    func topicAtTop(messages: [Message], stickyOffset: CGFloat = 0) -> String? {
        let positioned = messages.compactMap { message -> (Message, CGFloat)? in
            guard let placement = layout.placements[.message(message.id)], placement.expanded else { return nil }
            return (message, placement.y)
        }.sorted { $0.1 < $1.1 }
        var previousTopic: String?
        var activeTopic: String?
        let top = viewport.contentOffset + viewport.insets.top - displayedOrigin + stickyOffset
        for (message, y) in positioned {
            let topic = message.subject.flatMap { $0.isEmpty ? nil : $0 } ?? "general chat"
            guard topic != previousTopic else { continue }
            previousTopic = topic
            if activeTopic == nil { activeTopic = topic }
            if y <= top {
                activeTopic = topic
            } else {
                break
            }
        }
        return activeTopic
    }

    func composerTopic(messages: [Message], selectedTopic: String?, stickyOffset: CGFloat = 0) -> String {
        if let selectedTopic {
            return selectedTopic.isEmpty ? "general chat" : selectedTopic
        }
        // Compare against the actual timeline, not the temporary scroll extent
        // reserved during transitions. Insets exclude the composer and keyboard.
        //  ¯\_(ツ)_/¯ this is not right TODO
        let visibleBottom = viewport.contentOffset + viewport.size.height + viewport.insets.bottom + 40
        let timelineBottom = displayedOrigin + layout.height
        if viewport.size.height > 0, !layout.bubbles.isEmpty,
           visibleBottom >= timelineBottom - 2,
           let last = messages.max(by: { ($0.timestamp, $0.id) < ($1.timestamp, $1.id) }) {
//            return "TESTTTTY"
            return last.subject.flatMap { $0.isEmpty ? nil : $0 } ?? "general chat"
        }
        return topicAtTop(messages: messages, stickyOffset: stickyOffset) ?? "general chat"
    }
}
