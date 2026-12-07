import SwiftUI

/// High-frequency geometry is deliberately not observable.
final class TimelineGeometryStore {
    var rows: [TimelineID: CGRect] = [:]
    var bubbles: [TimelineID: CGRect] = [:]
    var offset: CGFloat = 0
    var topInset: CGFloat = 0
    var maximumOffset: CGFloat = 0
    var viewportHeight: CGFloat = 0
    var appliedBottomSpace: CGFloat = 0
    var topBleed: CGFloat = 0
    var bottomBleed: CGFloat = 0

    func snapshot(_ presentations: [TimelinePresentation]) -> [TimelineID: TimelineRowSnapshot] {
        var result: [TimelineID: TimelineRowSnapshot] = [:]
        for presentation in presentations {
            guard let frame = rows[presentation.row.id],
                  frame.maxY > -topBleed - 80, frame.minY < viewportHeight + bottomBleed + 80 else { continue }
            result[presentation.row.id] = TimelineRowSnapshot(
                presentation: presentation, frame: frame,
                bubbleTop: bubbles[presentation.row.id]?.minY ?? frame.minY
            )
        }
        return result
    }
}

struct TimelineScrollMetrics: Equatable {
    var offset: CGFloat
    var topInset: CGFloat
    var maximumOffset: CGFloat
    var height: CGFloat
    var contentHeight: CGFloat
    var bottomInset: CGFloat
    var visibleBottom: CGFloat
    var atBottom: Bool
}
