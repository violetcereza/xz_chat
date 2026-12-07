import SwiftUI

struct TimelineRowSnapshot {
    let presentation: TimelinePresentation
    let frame: CGRect
    let bubbleTop: CGFloat
}

struct TimelineTransition {
    let id = UUID()
    let source: [TimelineID: TimelineRowSnapshot]
    var destination: [TimelineID: TimelineRowSnapshot] = [:]
    var progress: CGFloat = 0

    var rows: [TimelineTransitionRow] {
        Set(source.keys).union(destination.keys).compactMap { id in
            guard let sample = source[id] ?? destination[id] else { return nil }
            let start = source[id]
            let end = destination[id]
            return TimelineTransitionRow(
                id: id, source: start, destination: end,
                startFrame: start?.frame ?? collapsedFrame(for: sample, in: source),
                endFrame: end?.frame ?? collapsedFrame(for: sample, in: destination)
            )
        }.sorted {
            let lhs = $0.source?.presentation.row.message ?? $0.destination?.presentation.row.message
            let rhs = $1.source?.presentation.row.message ?? $1.destination?.presentation.row.message
            return (lhs?.timestamp ?? 0, lhs?.id ?? 0) < (rhs?.timestamp ?? 0, rhs?.id ?? 0)
        }
    }

    /// Collapsing messages meet their summary; expanding messages emerge from it.
    private func collapsedFrame(
        for sample: TimelineRowSnapshot, in snapshots: [TimelineID: TimelineRowSnapshot]
    ) -> CGRect {
        let messages = Set(([sample.presentation.row.message] + sample.presentation.row.summarizedMessages).map(\.id))
        let related = snapshots.values.first {
            messages.contains($0.presentation.row.message.id)
                || $0.presentation.row.summarizedMessages.contains { messages.contains($0.id) }
        }
        let nearest = snapshots.values.min {
            abs($0.frame.midY - sample.frame.midY) < abs($1.frame.midY - sample.frame.midY)
        }
        return CGRect(x: sample.frame.minX, y: (related ?? nearest)?.frame.minY ?? sample.frame.minY,
                      width: sample.frame.width, height: 0)
    }
}

struct TimelineTransitionRow: Identifiable {
    let id: TimelineID
    let source: TimelineRowSnapshot?
    let destination: TimelineRowSnapshot?
    let startFrame: CGRect
    let endFrame: CGRect

    func frame(at progress: CGFloat) -> CGRect {
        CGRect(x: startFrame.minX + (endFrame.minX - startFrame.minX) * progress,
               y: startFrame.minY + (endFrame.minY - startFrame.minY) * progress,
               width: startFrame.width + (endFrame.width - startFrame.width) * progress,
               height: max(0, startFrame.height + (endFrame.height - startFrame.height) * progress))
    }

    func bubbleOffset(at progress: CGFloat) -> CGFloat {
        let start = source.map { $0.bubbleTop - $0.frame.minY } ?? 0
        let end = destination.map { $0.bubbleTop - $0.frame.minY } ?? 0
        return start + (end - start) * progress
    }
}

