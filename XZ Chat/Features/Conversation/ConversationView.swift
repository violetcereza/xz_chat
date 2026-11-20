import SwiftUI

struct ConversationView: View {
    private let onBack: () -> Void
    @State private var model: ConversationModel
    @State private var selectedTopic: String?
    @State private var viewportTop: CGFloat = 0
    @State private var stickyTopicTop: CGFloat = 0
    @State private var position = ScrollPosition()
    @State private var scroll = ConversationScrollState()
    @State private var isComposing = false

    init(model: ConversationModel, onBack: @escaping () -> Void = {}) {
        self.onBack = onBack
        _model = State(initialValue: model)
        _selectedTopic = State(initialValue: model.initialTopic)
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                MessageTimelineView(
                    messages: model.messages, topic: selectedTopic,
                    geometry: timelineGeometry(size: geometry.size),
                    anchorMessageID: scroll.navigationAnchorID ?? scroll.centerMessageID,
                    currentUserID: model.currentUserID, baseURL: model.client.baseURL,
                    onNavigate: switchMode, onPrepare: prepareLayout,
                    onApply: applyLayout, onComplete: completeLayout
                )
                .offset(y: displayedOrigin)
                .frame(height: max(geometry.size.height, scroll.contentExtent), alignment: .top)
            }
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { viewportTop = $0 }
            .scrollPosition($position)
            .scrollDisabled(scroll.isTransitioning || scroll.navigationAnchorID != nil || scroll.settlement != nil)
            .scrollDismissesKeyboard(.interactively)
            .defaultScrollAnchor(.bottom, for: .sizeChanges)
//            .contentShape(Rectangle())
            .gesture(TapGesture().onEnded { isComposing = false })
            .onScrollGeometryChange(for: TimelineScrollGeometry.self) { value in
                TimelineScrollGeometry(
                    offset: value.contentOffset.y, size: value.containerSize,
                    contentHeight: value.contentSize.height, insets: value.contentInsets
                )
            } action: { _, value in
                scroll.viewport.contentOffset = value.offset
                scroll.viewport.size = value.size
                scroll.viewport.insets = value.insets
                advanceSettlement(value)
                updateCenter()
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            MessageComposerView(
                suggestedTopic: composerTopic,
                isExternallyFocused: $isComposing,
                onSend: sendMessage
            )
        }
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .top, spacing: -20) {
            ConversationNavigationBar(
                channel: model.channel.name,
                selectedTopic: selectedTopic,
                feedTopic: scroll.composerTopic(messages: model.messages, selectedTopic: selectedTopic, stickyOffset: stickyOffset),
                navigationDisabled: scroll.isTransitioning || scroll.navigationAnchorID != nil || scroll.settlement != nil,
                onToggle: {
                    let topic = selectedTopic == nil
                        ? scroll.composerTopic(messages: model.messages, selectedTopic: selectedTopic, stickyOffset: stickyOffset)
                        : nil
                    updateCenter()
                    /// TODO: switch to topMessageID? because we are choosing topic based on top
                    switchMode(to: topic, fixedMessageID: scroll.centerMessageID)
                },
                onStickyPosition: { stickyTopicTop = $0 },
                onBack: onBack
            )
        }

        .onAppear { model.startPolling() }
        .onDisappear {
            model.stopPolling()
            scroll.isTransitioning = false
        }
        .background(Color(.systemBackground))
    }

    // Row topic labels start 12 points below the row origin.
    private var stickyOffset: CGFloat { stickyTopicTop - viewportTop - 12 }

    private var displayedOrigin: CGFloat { scroll.displayedOrigin }

    private func timelineGeometry(size: CGSize) -> TimelineViewport {
        var result = scroll.viewport
        result.size = size
        result.isSettling = scroll.settlement != nil
        return result
    }

    private var composerTopic: String {
        scroll.composerTopic(messages: model.messages, selectedTopic: selectedTopic, stickyOffset: stickyOffset)
    }

    private func screenY(_ frame: CGRect) -> CGFloat { scroll.screenY(frame) }

    private func updateCenter() {
        guard !scroll.isTransitioning, scroll.settlement == nil else { return }
        let center = scroll.viewport.size.height / 2
        scroll.centerMessageID = scroll.layout.bubbles.min {
            abs(screenY($0.value) - center) < abs(screenY($1.value) - center)
        }?.key
    }

    private var firstVisibleMessageID: TimelineID? {
        scroll.layout.bubbles.filter {
            screenY($0.value) + $0.value.height / 2 >= 0
                && screenY($0.value) - $0.value.height / 2 <= scroll.viewport.size.height
        }.min {
            $0.value.minY < $1.value.minY
        }?.key
    }

    private func switchMode(to topic: String?, fixedMessageID: TimelineID?) {
        guard !scroll.isTransitioning, scroll.navigationAnchorID == nil,
              scroll.settlement == nil, topic != selectedTopic else { return }
        // The tapped control chooses its adjacent message. Keep that request separate
        // from center tracking so geometry updates cannot replace it before measurement.
        scroll.navigationAnchorID = fixedMessageID ?? firstVisibleMessageID
        selectedTopic = topic
    }

    private func prepareLayout(_ change: TimelineLayoutChange) {
        scroll.isTransitioning = true
        // Keep the old scroll bounds until both layout and translation have finished.
        scroll.contentExtent = max(scroll.contentExtent, change.next.height + max(0, scroll.timelineOrigin),
                            scroll.viewport.contentOffset + scroll.viewport.insets.top + scroll.viewport.size.height)
    }

    private func applyLayout(_ change: TimelineLayoutChange) {
        scroll.timelineOrigin = scroll.destinationOrigin(
            for: change.next,
            proposed: scroll.timelineOrigin + change.anchorDisplacement,
            initial: !scroll.hasPositionedInitially
        )
        if !change.next.bubbles.isEmpty && scroll.viewport.size.height > 0 {
            scroll.hasPositionedInitially = true
        }
        scroll.layout = change.next
        if let anchor = change.anchor { scroll.centerMessageID = anchor }
    }

    private func completeLayout() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        transaction.scrollContentOffsetAdjustmentBehavior = .disabled
        withTransaction(transaction) {
            // Rebase the already-animated position into native scroll coordinates.
            // The compensation keeps pixels stationary while SwiftUI applies the offset.
            let origin = scroll.restingOrigin
            let offset = max(-scroll.viewport.insets.top,
                             scroll.viewport.contentOffset + origin - scroll.timelineOrigin)
            if abs(origin - scroll.timelineOrigin) > 0.5 {
                beginSettlement(offset: offset, origin: origin, preservesPosition: true)
            } else {
                scroll.contentExtent = max(scroll.viewport.size.height - scroll.viewport.insets.top - scroll.viewport.insets.bottom,
                                           origin + scroll.layout.height)
            }
            scroll.isTransitioning = false
            scroll.navigationAnchorID = nil
        }
    }

    private func beginSettlement(offset: CGFloat, origin: CGFloat, preservesPosition: Bool) {
        scroll.contentExtent = max(origin + scroll.layout.height, offset + scroll.viewport.insets.top + scroll.viewport.size.height)
        scroll.settlement = TimelineScrollSettlement(
            offset: offset, origin: origin,
            screenOrigin: scroll.timelineOrigin - scroll.viewport.contentOffset,
            preservesPosition: preservesPosition
        )
        // ScrollPosition points include the top content inset; ScrollGeometry offsets do not.
        Task { @MainActor in
            await Task.yield()
            guard let settlement = scroll.settlement else { return }
            if abs(scroll.viewport.contentOffset - settlement.offset) < 0.5 {
                finishSettlement()
            } else {
                position.scrollTo(y: settlement.offset + scroll.viewport.insets.top)
            }
        }
    }

    private func advanceSettlement(_ metrics: TimelineScrollGeometry) {
        guard let settlement = scroll.settlement else { return }
        if abs(metrics.offset - settlement.offset) < 0.5 {
            finishSettlement()
        } else if metrics.contentHeight - metrics.size.height - metrics.insets.top >= settlement.offset - 0.5 {
            position.scrollTo(y: settlement.offset + scroll.viewport.insets.top)
        }
    }

    private func finishSettlement() {
        guard let settlement = scroll.settlement else { return }
        // Releasing temporary bounds must not trigger a second native scroll adjustment.
        withTransaction(\.scrollContentOffsetAdjustmentBehavior, .disabled) {
            scroll.timelineOrigin = settlement.origin
            scroll.settlement = nil
            position.isPositionedByUser = true
            scroll.contentExtent = max(scroll.viewport.size.height - scroll.viewport.insets.top - scroll.viewport.insets.bottom,
                                       scroll.timelineOrigin + scroll.layout.height)
        }
    }

    private func sendMessage(_ text: String, topic: String) {
        Task { try? await model.send(text, topic: topic) }
    }
}

struct ConversationView_Previews: PreviewProvider {
    static var previews: some View {
        ConversationPreview.previews
    }
}
