import SwiftUI

/// Pending measurements and displayed snapshots intentionally coexist during transitions.
struct TimelineState {
    var storage = TimelineRecords()
    var pendingPresentations: [TimelineID: TimelinePresentation] = [:]
    var displayedPresentations: [TimelineID: TimelinePresentation] = [:]
    var layout = TimelineLayout()
    var acceptedSnapshot: TimelineSnapshot?
    var measuredWidth: CGFloat = 0
    var needsRemeasure = false
    var displayedCurrentUserID: Int?
    var revision = 0
    var measuring = false
    var animating = false
    var pendingSizes = TimelineSizes()
    var lockedAnchor: TimelineID?

}
