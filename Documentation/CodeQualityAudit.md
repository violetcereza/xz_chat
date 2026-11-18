# Code quality audit and architecture

## Ownership after the refactor

| Area | Owner | Contract |
| --- | --- | --- |
| Channel history and polling | `ConversationModel` | Authoritative message array; initial topic only controls initial loading. No animation or display filtering state. |
| Active topic | `ConversationView` | The only mutable display-topic selection. Navigation callbacks carry the adjacent message anchor. |
| Scroll position and compensation | `ConversationView` / `ConversationScrollState` | Own native scroll position, viewport, observed layout snapshot, origin and settlement. |
| Timeline reconciliation and animation | `MessageTimelineView` / `TimelineState` | Retain message identities; measure pending rows; publish the displayed layout. |
| Row presentation | `TimelinePresentation` | Pure summary aggregation, joining rules, headers and navigation anchors. |
| Row appearance | `Timeline/Rows` | Width limits, padding, typography, bubble shapes, avatars and topic pills. |
| Row transition effects | `TimelineRowTransition` | Position interpolation, fade, scale and visibility effects. |
| Draft and keyboard focus | `MessageComposerView` | Draft text, pinned destination topic, message focus and editor presentation. |
| Topic-edit buffer | `ComposerTopicEditor` | Local transaction committed on Done; cancellation discards it. |
| Transport | `ZulipClient` | Request encoding, decoding and mock routing; domain types live in Models. |
| Mock mutations | `MockStore` | Explicit MainActor isolation, matching the existing method execution model. |
| Preview composition | `ConversationPreview` | Shared full-screen preview used by conversation, timeline and composer. |

Pending and displayed timeline snapshots deliberately coexist. Pending content is measured without disturbing visible rows; displayed content changes inside the animation. The conversation's layout copy is an observation received from the timeline, not an independently computed layout. These copies must not be merged into one mutable source.

## Layout protocol

Timeline frames use timeline-local coordinates. `onPrepare` reserves sufficient scroll extent before the change. `onApply` publishes the destination layout and anchor displacement within the timeline animation. `onComplete` releases the navigation anchor and permits scroll settlement. The conversation converts timeline coordinates into viewport coordinates using the observed content offset and top inset. Settlement compensates observed offsets rather than assuming a requested offset was immediately applied.

## Completed cleanup

- Feature folders separate channels, conversation, timeline rows, composer, networking, models, app setup and preview/mock support.
- Removed the model's stale mutable topic and unused computed timeline rows.
- Removed the write-only `TimelineRecord.collapsed` property; placement remains the visibility source.
- Made conversation-owned model state private and externally readable messages immutable through `private(set)`.
- Routed conversation data operations through model methods.
- Extracted row animation modifiers and composer topic/editor components without changing their styling.
- Removed stale comments and commented-out modifiers in extracted components.

## Deferred behavior and quality issues

This pass preserves current behavior. The following findings need separate changes:

1. **Send failure loses the draft:** the composer clears immediately and the conversation ignores send errors. A future async send contract should retain the draft until success and expose retry/error state.
2. **Silent load failures:** channel/topic loading and polling do not expose errors. Cancellation is swallowed in mock delay; an interrupted mock send may still execute. Polling task lifetime should also be tested through rapid disappearance/reappearance.
3. **Shared preview mutations:** previews use the same singleton mock store, so sending in one can affect another. Initial preview data is topic-only even for a feed preview; polling subsequently fills channel context.
4. **Appearance/accessibility:** fixed topic-pill text size, hard-coded white composer banner, and summary-avatar brightness need a separate Dynamic Type/dark-mode review. Current user-selected styling is preserved.
5. **Transport robustness:** URL and encoding force unwraps remain, and server error bodies are discarded. Credentials remain prototype configuration, not an authentication flow.
6. **Timeline scale:** retained inactive records and hidden measurement rows grow with loaded history. Markdown is parsed during bubble rendering. Measure real workloads before changing caching, virtualization or retention policies.
7. **App dependencies:** the root view constructs a client and small list screens load directly. This is adequate for the prototype; introduce a session owner when authentication or shared account state requires it, rather than adding empty view-model layers now.

## Validation

Run `python3 Scripts/check-conversation-core.py` on macOS with Swift 6.2 or later. The harness creates a temporary Swift package and compiles the actual message, presentation, layout and scroll-state files. Swift Testing covers summary aggregation, retained identity, content refresh, joining, navigation anchors, layout heights and anchor compensation. It does not add a package or test dependency to the app target.

Xcode remains responsible for the app build. UI verification should cover rapid feed/topic switching, incoming messages during animation, keyboard resizing, draft topic pinning, Cancel/Done/swipe dismissal, and reduced motion. Build success and core checks do not establish UI animation correctness.
