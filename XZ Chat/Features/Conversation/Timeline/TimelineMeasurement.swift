import SwiftUI

/// High-frequency geometry is deliberately not observable.
final class TimelineGeometryStore {
    var rows: [TimelineID: CGRect] = [:]
    var bubbles: [TimelineID: CGRect] = [:]
    var scroll = TimelineScrollMetrics()
    var appliedBottomSpace: CGFloat = 0

    // Global measurements locate the visible screen around the scroll viewport.
    var viewportFrame: CGRect = .zero
    var containerBottom: CGFloat = 0
    var stickyTopicTop: CGFloat = 0

    private var snapshotTopExtension: CGFloat { max(0, viewportFrame.minY) }
    private var snapshotBottomExtension: CGFloat { max(0, containerBottom - viewportFrame.maxY) }

    func snapshot(_ presentations: [TimelinePresentation]) -> [TimelineID: TimelineRowSnapshot] {
        var result: [TimelineID: TimelineRowSnapshot] = [:]
        for presentation in presentations {
            guard let frame = rows[presentation.row.id],
                  frame.maxY > -snapshotTopExtension - 80, frame.minY < scroll.height + snapshotBottomExtension + 80 else { continue }
            result[presentation.row.id] = TimelineRowSnapshot(
                presentation: presentation, frame: frame,
                bubbleTop: bubbles[presentation.row.id]?.minY ?? frame.minY
            )
        }
        return result
    }
}

/// Only values used by scrolling participate in geometry change detection.
struct TimelineScrollMetrics: Equatable {
    var offset: CGFloat = 0
    var topInset: CGFloat = 0
    var maximumOffset: CGFloat = 0
    var height: CGFloat = 0

    var atBottom: Bool { offset >= maximumOffset - 2 }
}
