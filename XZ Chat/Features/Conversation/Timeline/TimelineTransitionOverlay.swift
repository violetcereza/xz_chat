import SwiftUI

/// A single progress value drives row height, row position and bubble alignment.
@Animatable
struct TimelineTransitionOverlay: View {
    var progress: CGFloat
    let rows: [TimelineTransitionRow]
    let currentUserID: Int?
    let baseURL: URL
    let topBleed: CGFloat
    let bottomBleed: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(rows) { row in
                let frame = row.frame(at: progress)
                ZStack(alignment: .topLeading) {
                    if let source = row.source {
                        content(source, offset: row.bubbleOffset(at: progress))
                            .opacity(1 - progress)
                    }
                    if let destination = row.destination {
                        content(destination, offset: row.bubbleOffset(at: progress))
                            .opacity(progress)
                    }
                }
                .frame(width: frame.width, height: frame.height, alignment: .topLeading)
                .clipped()
                .offset(x: frame.minX, y: frame.minY)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // Keep viewport coordinates unchanged, but render behind both glass bars.
//        .clipShape(TimelineOverlayClip(topBleed: topBleed, bottomBleed: bottomBleed))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func content(_ snapshot: TimelineRowSnapshot, offset: CGFloat) -> some View {
        TimelineRowView(
            presentation: snapshot.presentation, width: snapshot.frame.width,
            currentUserID: currentUserID, baseURL: baseURL, onNavigate: { _, _ in }
        )
        .offset(y: offset - (snapshot.bubbleTop - snapshot.frame.minY))
    }
}
