import SwiftUI

/// Native layout owns sizing. The transition overlay never measures offscreen rows.
struct MessageTimelineView: View {
    let presentations: [TimelinePresentation]
    let width: CGFloat
    let bottomSpace: CGFloat
    let currentUserID: Int?
    let baseURL: URL
    let geometry: TimelineGeometryStore
    let onGeometryChanged: () -> Void
    let onNavigate: (String?, TimelineID?) -> Void

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(presentations, id: \.row.id) { presentation in
                TimelineRowView(
                    presentation: presentation, width: width,
                    currentUserID: currentUserID, baseURL: baseURL,
                    onNavigate: onNavigate,
                    onBubbleFrame: { geometry.bubbles[presentation.row.id] = $0 }
                )
                .onGeometryChange(for: CGRect.self) {
                    $0.frame(in: .named("conversationViewport"))
                } action: {
                    geometry.rows[presentation.row.id] = $0
                    onGeometryChanged()
                }
                .onDisappear {
                    geometry.rows.removeValue(forKey: presentation.row.id)
                    geometry.bubbles.removeValue(forKey: presentation.row.id)
                }
            }
            // A concrete target avoids relying on the lazy stack's estimated extent.
            Color.clear
                .frame(height: 8 + bottomSpace)
                .overlay { TimelineSpacerDebugView(bottomSpace: bottomSpace) }
                .id(TimelineID.bottom)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                    geometry.appliedBottomSpace = max(0, $0 - 8)
                }
        }
        .scrollTargetLayout()
    }
}

struct TimelineViewPreview: PreviewProvider {
    static var previews: some View { ConversationPreview.previews }
}

/// Diagnostic decoration cannot affect the measured scroll extent.
private struct TimelineSpacerDebugView: View {
    let bottomSpace: CGFloat

    var body: some View {
        #if DEBUG
        if ProcessInfo.processInfo.environment["XZ_TIMELINE_DEBUG_SPACER"] == "1" {
            Color.orange.opacity(0.3)
                .overlay(alignment: .top) {
                    Rectangle().fill(.orange).frame(height: 1)
                }
                .overlay(alignment: .topLeading) {
                    if bottomSpace > 24 {
                        Text("Anchor spacer: \(Int(bottomSpace.rounded())) pt + 8 pt")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.black)
                            .padding(4)
                    }
                }
                .clipped()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        #endif
    }
}
