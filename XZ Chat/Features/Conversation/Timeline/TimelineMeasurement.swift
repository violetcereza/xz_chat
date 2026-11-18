import SwiftUI

struct TimelineSizes: Equatable {
    var revision = 0
    var values: [TimelineID: TimelineNaturalSize] = [:]
}

struct TimelineSizesKey: PreferenceKey {
    static var defaultValue: TimelineSizes { TimelineSizes() }

    static func reduce(value: inout TimelineSizes, nextValue: () -> TimelineSizes) {
        let next = nextValue()
        value.revision = max(value.revision, next.revision)
        value.values.merge(next.values) { old, new in
            TimelineNaturalSize(height: max(old.height, new.height),
                                bubbleMidY: max(old.bubbleMidY, new.bubbleMidY),
                                bubbleHeight: max(old.bubbleHeight, new.bubbleHeight))
        }
    }
}
