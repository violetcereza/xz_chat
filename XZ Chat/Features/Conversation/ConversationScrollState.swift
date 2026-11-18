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

    func screenY(_ frame: CGRect) -> CGFloat {
        displayedOrigin + frame.midY - viewport.contentOffset - viewport.insets.top
    }

}
