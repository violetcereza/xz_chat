import SwiftUI

struct ConversationView: View {
    private let onBack: () -> Void
    @State private var model: ConversationModel
    @State private var selectedTopic: String?
    @State private var presentations: [TimelinePresentation]
    @State private var viewportTop: CGFloat = 0
    @State private var viewportBottom: CGFloat = 0
    @State private var containerBottom: CGFloat = 0
    @State private var stickyTopicTop: CGFloat = 0
    @State private var position = ScrollPosition(id: TimelineID.bottom, anchor: .bottom)
    @State private var geometryStore = TimelineGeometryStore()
    @State private var stickyTopic: String?
    @State private var isAtBottom = true
    @State private var anchorBottomSpace: CGFloat = 0
    @State private var transition: TimelineTransition?
    @State private var transitionTask: Task<Void, Never>?
    @State private var isComposing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(model: ConversationModel, onBack: @escaping () -> Void = {}) {
        self.onBack = onBack
        _model = State(initialValue: model)
        _selectedTopic = State(initialValue: model.initialTopic)
        _presentations = State(initialValue: Self.rows(model.messages, topic: model.initialTopic))
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                MessageTimelineView(
                    presentations: presentations, width: geometry.size.width,
                    bottomSpace: anchorBottomSpace,
                    currentUserID: model.currentUserID, baseURL: model.client.baseURL,
                    geometry: geometryStore, onGeometryChanged: updateStickyTopic,
                    onNavigate: switchMode
                )
                .opacity(transition == nil ? 1 : 0)
                .accessibilityHidden(transition != nil)
                .allowsHitTesting(transition == nil)
            }
            .coordinateSpace(name: "conversationViewport")
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                viewportTop = $0.minY
                viewportBottom = $0.maxY
                geometryStore.bottomBleed = max(0, containerBottom - $0.maxY)
                geometryStore.topBleed = max(0, $0.minY)
                geometryStore.viewportHeight = $0.height
            }
            .scrollPosition($position)
            .defaultScrollAnchor(.bottom, for: .initialOffset)
            .defaultScrollAnchor(.bottom, for: .alignment)
            .defaultScrollAnchor(anchorBottomSpace > 0 ? nil : .bottom, for: .sizeChanges)
            .transaction { transaction in
                if transition != nil {
                    transaction.scrollContentOffsetAdjustmentBehavior = .disabled
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .onScrollPhaseChange { _, phase in
                if phase == .tracking || phase == .interacting {
                    cancelTransition()
                }
            }
            .simultaneousGesture(TapGesture().onEnded { isComposing = false })
            .onScrollGeometryChange(for: TimelineScrollMetrics.self) { value in
                // containerSize is the usable viewport, excluding the safe-area insets.
                // Express its bottom limit in contentOffset coordinates (whose top is -topInset).
                let maximumOffset = ConversationScrollState.maximumOffset(
                    contentHeight: value.contentSize.height,
                    viewportHeight: value.containerSize.height,
                    topInset: value.contentInsets.top
                )
                return TimelineScrollMetrics(
                    offset: value.contentOffset.y, topInset: value.contentInsets.top,
                    maximumOffset: maximumOffset,
                    height: value.containerSize.height,
                    contentHeight: value.contentSize.height,
                    bottomInset: value.contentInsets.bottom,
                    visibleBottom: value.visibleRect.maxY,
                    atBottom: value.contentOffset.y >= maximumOffset - 2
                )
            } action: { _, value in
                trace("geometry offset=\(value.offset) max=\(value.maximumOffset) inset=\(value.topInset) bottomInset=\(value.bottomInset) height=\(value.height) content=\(value.contentHeight) visibleBottom=\(value.visibleBottom) transition=\(transition != nil) progress=\(transition?.progress ?? -1)")
                geometryStore.offset = value.offset
                geometryStore.topInset = value.topInset
                geometryStore.maximumOffset = value.maximumOffset
                geometryStore.viewportHeight = value.height
                let atMessageBottom = value.atBottom && anchorBottomSpace < 0.5
                if transition == nil, isAtBottom != atMessageBottom { isAtBottom = atMessageBottom }
                updateStickyTopic()
            }
            .overlay(alignment: .topLeading) {
                if let transition {
                    TimelineTransitionOverlay(
                        progress: transition.progress, rows: transition.rows,
                        currentUserID: model.currentUserID, baseURL: model.client.baseURL,
                        topBleed: max(0, viewportTop), bottomBleed: max(0, containerBottom - viewportBottom)
                    )
                }
            }
            .onChange(of: geometry.size) { _, _ in cancelTransition() }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            MessageComposerView(
                suggestedTopic: composerTopic,
                isExternallyFocused: $isComposing, onSend: sendMessage
            )
        }
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .top, spacing: -20) {
            ConversationNavigationBar(
                channel: model.channel.name, selectedTopic: selectedTopic,
                feedTopic: composerTopic, navigationDisabled: transition != nil,
                onToggle: {
                    switchMode(to: selectedTopic == nil ? composerTopic : nil,
                               fixedMessageID: scrollSnapshot.centerMessageID)
                },
                onStickyPosition: { stickyTopicTop = $0 }, onBack: onBack
            )
        }
        .onChange(of: model.messages) { _, messages in
            guard transition == nil else { return }
            updateMessages(messages)
        }
        .onChange(of: dynamicTypeSize) { _, _ in cancelTransition() }
        .onAppear { model.startPolling() }
        .onDisappear {
            transitionTask?.cancel()
            transitionTask = nil
            transition = nil
            model.stopPolling()
        }
        .background(Color(.systemBackground))
        // Measure the full container edge, including the home-indicator safe area,
        // rather than estimating coverage from the composer height.
        .onGeometryChange(for: CGFloat.self) {
            $0.frame(in: .global).maxY + $0.safeAreaInsets.bottom
        } action: {
            containerBottom = $0
            geometryStore.bottomBleed = max(0, $0 - viewportBottom)
        }
    }

    private var scrollSnapshot: ConversationScrollState {
        var result = ConversationScrollState()
        result.frames = geometryStore.rows
        result.viewportHeight = geometryStore.viewportHeight
        result.isAtBottom = isAtBottom
        return result
    }

    private var composerTopic: String {
        scrollSnapshot.composerTopic(
            messages: model.messages, selectedTopic: selectedTopic, stickyTopic: stickyTopic
        )
    }

    private func updateStickyTopic() {
        guard transition == nil else { return }
        let next = scrollSnapshot.topicAtTop(
            presentations: presentations, stickyOffset: stickyTopicTop - viewportTop
        )
        if stickyTopic != next { stickyTopic = next }
    }

    private static func rows(_ messages: [Message], topic: String?) -> [TimelinePresentation] {
        var records = TimelineRecords()
        records.merge(TimelineSnapshot(messages: messages, topic: topic))
        return records.presentations(topic: topic).values.sorted {
            ($0.row.message.timestamp, $0.row.message.id) < ($1.row.message.timestamp, $1.row.message.id)
        }
    }

    private func updateMessages(_ messages: [Message], followBottom: Bool = true) {
        let followsBottom = followBottom && isAtBottom
        presentations = Self.rows(messages, topic: selectedTopic)
        if followsBottom {
            anchorBottomSpace = 0
            position.scrollTo(id: TimelineID.bottom, anchor: .bottom)
        }
    }

    private func switchMode(to topic: String?, fixedMessageID: TimelineID?) {
        guard transition == nil, topic != selectedTopic else { return }
        let messages = model.messages
        let next = Self.rows(messages, topic: topic)
        let source = geometryStore.snapshot(presentations)
        let requested = fixedMessageID ?? scrollSnapshot.centerMessageID
        // Prefer a bubble that survives the mode switch, nearest the requested bubble.
        let oldY = requested.flatMap { source[$0]?.bubbleTop } ?? geometryStore.viewportHeight / 2
        let surviving = next.filter { !$0.row.isSummary && source[$0.row.id] != nil }
        let anchorID = surviving.first { $0.row.id == requested }?.row.id
            ?? surviving.min {
                abs((source[$0.row.id]?.bubbleTop ?? 0) - oldY)
                    < abs((source[$1.row.id]?.bubbleTop ?? 0) - oldY)
            }?.row.id
        let destinationID = anchorID ?? next.first {
            $0.row.id == requested || $0.row.summarizedMessages.contains { .message($0.id) == requested }
        }?.row.id ?? next.first?.row.id
        let anchorY = anchorID.flatMap { source[$0]?.bubbleTop } ?? oldY
        trace("BEGIN anchor=\(String(describing: destinationID)) y=\(anchorY) offset=\(geometryStore.offset)")
        let state = TimelineTransition(source: source)
        withoutAnimation {
            transition = state
            selectedTopic = topic
            presentations = next
            anchorBottomSpace = 0
            if let destinationID { position.scrollTo(id: destinationID, anchor: .center) }
        }
        transitionTask = Task { @MainActor in
            defer {
                if transition?.id == state.id {
                    trace("REVEAL offset=\(geometryStore.offset) max=\(geometryStore.maximumOffset) footer=\(anchorBottomSpace)")
                    withoutAnimation {
                        // Pixel positioning is only for preparing the destination. Release
                        // that request before native lazy-layout adjustments resume.
                        position.isPositionedByUser = true
                        transition = nil
                    }
                    transitionTask = nil
                    isAtBottom = anchorBottomSpace < 0.5 && geometryStore.offset >= geometryStore.maximumOffset - 2
                    updateStickyTopic()
                    if model.messages != messages { updateMessages(model.messages, followBottom: false) }
                }
            }
            do {
                // Prepare native bounds before freezing the overlay's destination.
                if let destinationID {
                    guard try await settleAnchor(destinationID, at: anchorY, transitionID: state.id) else { return }
                }
                try Task.checkCancellation()
                guard transition?.id == state.id else { return }
                let destination = geometryStore.snapshot(next)
                guard !destination.isEmpty else { return }
                withoutAnimation { transition?.destination = destination }
                // Give the overlay a source frame before changing its one progress value.
                try await Task.sleep(for: .milliseconds(16))
                guard transition?.id == state.id else { return }
                if !reduceMotion {
                    withAnimation(.easeInOut(duration: 0.3)) { transition?.progress = 1 }
                    try await Task.sleep(for: .milliseconds(320))
                }
                // Lazy estimates may change while the overlay is animating. Match the
                // exact destination we displayed before handing pixels back to native rows.
                if let destinationID {
                    _ = try await settleAnchor(destinationID, at: anchorY, transitionID: state.id)
                }
            } catch {
                // Dragging, resizing, disappearing and cancellation all reveal native content.
            }
        }
    }

    private func settleAnchor(
        _ id: TimelineID, at screenY: CGFloat, transitionID: UUID
    ) async throws -> Bool {
        var previousFrame: CGRect?
        var previousMaximum: CGFloat?
        var stableSamples = 0
        var awaitingFooter: CGFloat?
        // Bounded and cancellable; a drag never waits for layout or completion.
        for _ in 0..<32 {
            try await Task.sleep(for: .milliseconds(16))
            guard transition?.id == transitionID else { throw CancellationError() }
            if let requested = awaitingFooter {
                guard abs(geometryStore.appliedBottomSpace - requested) < 0.5 else { continue }
                awaitingFooter = nil
                // Content bounds arrive in a separate geometry callback.
                continue
            }
            guard let row = geometryStore.rows[id] else { continue }
            let bubble = geometryStore.bubbles[id] ?? row
            let target = max(-geometryStore.topInset, geometryStore.offset + bubble.minY - screenY)
            trace("SETTLE bubble=\(bubble.minY) want=\(screenY) offset=\(geometryStore.offset) target=\(target) max=\(geometryStore.maximumOffset)")
            let extraSpace = target - geometryStore.maximumOffset
            if extraSpace > 0.5 {
                stableSamples = 0
                withoutAnimation { anchorBottomSpace += extraSpace }
                awaitingFooter = anchorBottomSpace
                continue
            }
            if abs(target - geometryStore.offset) > 0.5 {
                stableSamples = 0
                withoutAnimation { position.scrollTo(y: target + geometryStore.topInset) }
            } else if let previousFrame, let previousMaximum,
                      abs(previousFrame.minY - bubble.minY) < 0.5,
                      abs(previousFrame.height - bubble.height) < 0.5,
                      abs(previousMaximum - geometryStore.maximumOffset) < 0.5 {
                stableSamples += 1
                if stableSamples >= 3 { return true }
            } else {
                stableSamples = 0
            }
            previousFrame = bubble
            previousMaximum = geometryStore.maximumOffset
        }
        trace("SETTLE timed out before reaching the requested anchor")
        return false
    }

    private func cancelTransition() {
        guard transition != nil else { return }
        transitionTask?.cancel()
        transitionTask = nil
        withoutAnimation { transition = nil }
        isAtBottom = anchorBottomSpace < 0.5 && geometryStore.offset >= geometryStore.maximumOffset - 2
        updateMessages(model.messages, followBottom: false)
        updateStickyTopic()
    }

    private func withoutAnimation(_ action: () -> Void) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction, action)
    }

    private func trace(_ message: String) {
        #if DEBUG
        if ProcessInfo.processInfo.environment["XZ_TIMELINE_TRACE"] == "1" {
            print("[Timeline] \(message)")
        }
        #endif
    }

    private func sendMessage(_ text: String, topic: String) {
        Task { try? await model.send(text, topic: topic) }
    }
}

struct ConversationView_Previews: PreviewProvider {
    static var previews: some View { ConversationPreview.previews }
}
