import SwiftUI

/// Interpolate the bubble's position independently of its intrinsic content layout.
/// A header or sender-name change can alter the natural midpoint immediately; this
/// compensates that change while keeping the rendered bubble on the same path.
struct TimelineRowPosition: AnimatableModifier {
    var y: CGFloat
    var bubbleMidY: CGFloat
    var naturalBubbleMidY: CGFloat

    var animatableData: AnimatableValues<CGFloat, CGFloat> {
        get { AnimatableValues(y, bubbleMidY) }
        set {
            y = newValue.value.0
            bubbleMidY = newValue.value.1
        }
    }

    func body(content: Content) -> some View {
        content.offset(y: y + bubbleMidY - naturalBubbleMidY)
    }
}

struct TimelineRowVisibility: ViewModifier {
    let visible: Bool
    let scales: Bool
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content
            .opacity(visible ? 1 : 0)
            .animation(.easeInOut(duration: reduceMotion ? 0.15 : 0.35), value: visible)
            .scaleEffect(!scales || reduceMotion || visible ? 1 : 0.85, anchor: .top)
            .allowsHitTesting(visible)
            .accessibilityHidden(!visible)
    }
}
