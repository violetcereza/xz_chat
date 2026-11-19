import SwiftUI

struct MessageTimelineView: View {
    let messages: [Message]
    let topic: String?
    let geometry: TimelineViewport
    let anchorMessageID: TimelineID?
    let currentUserID: Int?
    let baseURL: URL
    let onNavigate: (String?, TimelineID?) -> Void
    // Prepare reserves scroll bounds; apply runs in the layout animation; complete settles scrolling.
    let onPrepare: (TimelineLayoutChange) -> Void
    let onApply: (TimelineLayoutChange) -> Void
    let onComplete: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var state = TimelineState()

    private var snapshot: TimelineSnapshot { TimelineSnapshot(messages: messages, topic: topic) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(state.storage.records) { record in
                let placement = state.layout.placements[record.id] ?? TimelinePlacement()
                TimelineRowView(
                    record: record, presentation: state.displayedPresentations[record.id], placement: placement,
                    width: geometry.size.width,
                    currentUserID: state.displayedCurrentUserID, baseURL: baseURL, reduceMotion: reduceMotion,
                    measuresGeometry: false, onNavigate: onNavigate
                )
                .modifier(TimelineRowPosition(
                    y: placement.y, bubbleMidY: placement.bubbleMidY,
                    naturalBubbleMidY: placement.bubbleMidY
                ))
                .background(alignment: .topLeading) {
                    // Measure the destination without replacing or moving the visible row.
                    TimelineRowView(
                        record: record, presentation: state.pendingPresentations[record.id],
                        placement: TimelinePlacement(), width: geometry.size.width,
                        currentUserID: currentUserID,
                        baseURL: baseURL, reduceMotion: true, measuresGeometry: true,
                        onNavigate: { _, _ in }
                    )
                    .hidden()
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
                    .transaction { $0.animation = nil; $0.disablesAnimations = true }
                }
            }
        }
        .frame(width: geometry.size.width, height: state.layout.height, alignment: .topLeading)
        .transformPreference(TimelineSizesKey.self) { $0.revision = state.revision }
        .onPreferenceChange(TimelineSizesKey.self) { sizes in
            state.pendingSizes = sizes
        }
        .task(id: state.pendingSizes) { commitMeasuredLayout(state.pendingSizes) }
        .onAppear { receive(force: true) }
        .onChange(of: snapshot, initial: true) { _, _ in receive() }
        // Height-only changes (keyboard/composer) do not change row measurements.
        .onChange(of: geometry.size.width) { _, _ in receive(force: true) }
        .onChange(of: currentUserID) { _, _ in receive(force: true) }
        .onChange(of: dynamicTypeSize) { _, _ in receive(force: true) }
        .onChange(of: geometry.isSettling) { _, settling in
            if !settling { receive() }
        }
        .onDisappear {
            state.revision += 1
            state.animating = false
            state.measuring = false
        }
    }

    private func receive(force: Bool = false) {
        if force { state.needsRemeasure = true }
        // The input itself holds the latest snapshot while a transition is active.
        guard !state.animating, !state.measuring, !geometry.isSettling, geometry.size.width > 0 else { return }
        guard state.needsRemeasure || state.acceptedSnapshot != snapshot || state.measuredWidth != geometry.size.width else { return }
        state.needsRemeasure = false
        state.lockedAnchor = anchorMessageID
        state.acceptedSnapshot = snapshot
        state.measuredWidth = geometry.size.width
        if state.storage.records.isEmpty {
            state.displayedCurrentUserID = currentUserID
        }
        state.storage.merge(snapshot)
        state.pendingPresentations = state.storage.presentations(topic: topic)
        state.revision += 1
        state.measuring = true
    }

    private func commitMeasuredLayout(_ sizes: TimelineSizes) {
        guard state.measuring, sizes.revision == state.revision else { return }
        guard state.storage.records.allSatisfy({
            sizes.values[$0.id]?.height ?? 0 > 0
                && sizes.values[.summary($0.message.id)]?.height ?? 0 > 0
        }) else { return }
        let next = TimelineLayout.make(
            records: state.storage.records, presentations: state.pendingPresentations,
            sizes: sizes.values, width: geometry.size.width
        )
        let oldAnchorY = state.lockedAnchor.flatMap { state.layout.bubbles[$0]?.midY } ?? 0
        let anchor = state.lockedAnchor.flatMap { next.bubbles[$0] != nil ? $0 : nil }
            ?? next.bubbles.keys.filter { state.layout.bubbles[$0] != nil }.min {
                abs((state.layout.bubbles[$0]?.midY ?? 0) - oldAnchorY)
                    < abs((state.layout.bubbles[$1]?.midY ?? 0) - oldAnchorY)
            }
        let change = TimelineLayoutChange(previous: state.layout, next: next, anchor: anchor,
                                          initial: state.layout.bubbles.isEmpty)
        let token = state.revision
        state.measuring = false
        state.animating = true
        // Timeline placement owns these bounds changes; keyboard resizing remains native.
        withTransaction(\.scrollContentOffsetAdjustmentBehavior, .disabled) {
            onPrepare(change)
        }
        let animation: Animation? = change.initial || reduceMotion ? nil : .easeInOut(duration: 0.35)
        withAnimation(animation, completionCriteria: .removed) {
            withTransaction(\.scrollContentOffsetAdjustmentBehavior, .disabled) {
                // A nil parent animation alone does not suppress row-level animations.
                withTransaction(\.disablesAnimations, change.initial) {
                    state.displayedCurrentUserID = currentUserID
                    state.displayedPresentations = state.pendingPresentations
                    state.layout = next
                    onApply(change)
                }
            }
        } completion: {
            guard state.revision == token else { return }
            state.animating = false
            onComplete()
            // A new snapshot or width may have arrived during the animation.
            Task { @MainActor in
                await Task.yield()
                receive()
            }
        }
    }
}

struct TimelineViewPreview: PreviewProvider {
    static var previews: some View {
        ConversationPreview.previews
    }
}
