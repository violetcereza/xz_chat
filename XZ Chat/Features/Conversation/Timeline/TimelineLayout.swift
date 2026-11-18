import SwiftUI

struct TimelineViewport: Equatable {
    var size: CGSize = .zero
    var contentOffset: CGFloat = 0
    var insets: EdgeInsets = EdgeInsets()
    var isSettling = false
}

struct TimelineNaturalSize: Equatable {
    var height: CGFloat = 0
    var bubbleMidY: CGFloat = 0
    var bubbleHeight: CGFloat = 0
}

struct TimelinePlacement: Equatable {
    var y: CGFloat = 0
    var height: CGFloat = 0
    var bubbleMidY: CGFloat = 0
    var expanded = false
    var summary = false
}

struct TimelineLayout: Equatable {
    var placements: [TimelineID: TimelinePlacement] = [:]
    var bubbles: [TimelineID: CGRect] = [:]
    var height: CGFloat = 0

    static func make(records: [TimelineRecord], presentations: [TimelineID: TimelinePresentation],
                     sizes: [TimelineID: TimelineNaturalSize], width: CGFloat) -> Self {
        var result = Self()
        for record in records {
            let presentation = presentations[record.id]
            let summary = presentation?.row.isSummary == true
            let expanded = presentation != nil && !summary
            let sizeID = summary ? TimelineID.summary(record.message.id) : record.id
            let size = sizes[sizeID] ?? TimelineNaturalSize()
            let height = presentation == nil ? 0 : size.height
            result.placements[record.id] = TimelinePlacement(
                y: result.height, height: height, bubbleMidY: size.bubbleMidY, expanded: expanded, summary: summary
            )
            if expanded {
                result.bubbles[record.id] = CGRect(
                    x: 0, y: result.height + size.bubbleMidY - size.bubbleHeight / 2,
                    width: width, height: size.bubbleHeight
                )
            }
            result.height += height
        }
        result.height += 8
        return result
    }
}

struct TimelineLayoutChange {
    let previous: TimelineLayout
    let next: TimelineLayout
    let anchor: TimelineID?
    let initial: Bool

    var anchorDisplacement: CGFloat {
        guard let anchor, let old = previous.bubbles[anchor], let new = next.bubbles[anchor] else { return 0 }
        return old.midY - new.midY
    }
}
