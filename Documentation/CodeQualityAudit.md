# Conversation code-quality audit

Updated December 7, 2026. Covers ConversationView, its model, timeline, transition overlay, row components, navigation, composer, and shared previews.

## Ownership and data flow

| Area | Owner | Contract |
| --- | --- | --- |
| Messages, account identity, polling | ConversationModel | Authoritative incoming history and immutable current user ID. No layout or animation state. |
| Active mode and displayed rows | ConversationView | Owns selected topic and a presentation array. Defers incoming updates until a transition completes. |
| Presentation building | TimelinePresentation.make | Pure transformation: last duplicate ID wins, chronological ordering, summary aggregation, grouping, headers and navigation anchors. |
| Content | TimelineRow | Message or summary membership, stable row identity, topics and participants. |
| Native layout | MessageTimelineView | LazyVStack owns content sizing. Reports realized row and bubble geometry. |
| Geometry | TimelineGeometryStore | Nonobservable measurements: row/bubble frames, one scroll-metrics value, global viewport/container bounds and measured footer space. |
| Scroll decisions | ConversationView / ConversationScrollState | Native ScrollPosition, center/sticky-topic selection, bottom following and bounded anchor settlement. |
| Animation | TimelineTransition / TimelineTransitionOverlay | Frozen source/destination snapshots and interpolation; no network or model ownership. |
| Row styling | Timeline/Rows | Bubbles, avatars, topic pills and horizontally scrolling summaries. |
| Composer focus | ConversationView | One FocusState binding, shared with composer and text-field component. |
| Draft | MessageComposerView | Draft text, pinned topic and topic-sheet presentation. |
| Topic editing | ComposerTopicEditor | Local edit buffer; Done commits, Cancel discards; dismissal restores message focus. |
| Preview composition | ConversationPreview | Shared conversation preview for conversation, timeline and composer. |

The conversation prepares destination rows behind the overlay, reserves any necessary footer space, and settles the requested bubble at its original screen Y. A single progress value animates frozen row snapshots. Settlement runs again before reveal. The temporary pixel-scroll request is released before native lazy-layout adjustments resume.

## Completed cleanup

- Removed TimelineRecords, TimelineRecord and TimelineSnapshot. The old merge/retained-inactive-record mechanism was recreated on every update and provided no retention in the live application.
- Replaced dictionary-based presentation output and repeated sorting with one ordered presentation array. Incoming membership remains authoritative; duplicate IDs still use the last supplied message.
- Removed unused overlay topBleed/bottomBleed initializer parameters and the commented-out outer clipping modifier.
- Kept snapshot coverage behind the navigation and composer bars, expressed as derived snapshot extensions rather than unused overlay inputs.
- Consolidated scroll measurements into one TimelineScrollMetrics value. Removed diagnostic-only content-height, bottom-inset and visible-bottom fields; bottom status is derived.
- Moved global viewport, container and sticky-capsule measurements into the nonobservable geometry store. The scroll callback owns usable viewport height.
- Removed the unused normalized scroll-anchor helper and tests that exercised only that unused implementation.
- Replaced composer focus synchronization through two states with a shared FocusState binding; removed the redundant explicit composer initializer.
- Extracted the composer text-field section and expanded message-row section into private View types in their existing files.
- Removed the unused summary color-scheme environment read, commented brightness modifier and unreachable outgoing-name styling branch.
- Made the spacer decoration opt-in rather than always visible in Debug builds.
- Removed the retired configured API key, email and global mock default at the user's request. Mock clients now use a credential-free factory; signed-in clients retain account credentials.
- Consolidated the three small App files into XZ_ChatApp.swift at the user's request. The app entry point, root view and default-server declaration remain separate types; the test harness extracts the actual configuration declaration without compiling the app entry point.

## Deliberately retained

| Structure or behavior | Why it remains |
| --- | --- |
| TimelineRow and TimelinePresentation | Content membership and layout metadata have separate roles. Combining them would mix model-derived summary data with row styling. |
| Displayed presentation array | Model updates can arrive during an animation. Recomputing directly from the model would invalidate its frozen destination. |
| Source and destination snapshots | These are immutable animation endpoints, not competing sources of message truth. |
| Row and bubble frames | Headers and spacing change row origins independently of bubble origins. Anchoring requires both. |
| Spacer request and measured spacer height | Requested SwiftUI state is not proof the lazy layout has applied it. Settlement waits for measured geometry. |
| Transition UUID and task | Prevent stale asynchronous work from completing a newer transition; allow cancellation on interaction/disappearance. |
| Nonobservable geometry plus observable sticky/bottom state | Frequent geometry updates should not invalidate the entire conversation. Only UI-facing derived changes trigger view updates. |
| Draft topic and topic-editor buffer | Draft pinning is intentional; editing is a cancellable transaction, not redundant topic state. |
| Explicit currentUserID and baseURL inputs | Two narrow dependencies are preferable to injecting the whole conversation model or introducing a broad context object. |
| Per-row clipping | Collapsing rows and overflowing summary content must remain clipped even though the outer overlay clip is unnecessary. |

## Scroll regressions that must stay fixed

The usable viewport excludes safe-area insets. The maximum content offset is:
`max(-topInset, contentHeight - viewportHeight - topInset)`.

In the recorded simulator case, content height 2657, usable viewport 650 and top inset 130 produce maximum offset 1877. The old calculation overstated it by 224 points, leaving the bottom spacer too short.

At reveal, `position.isPositionedByUser = true` clears the temporary pixel target. Retaining that target previously caused a separate 130-point jump after lazy content estimates changed. Do not remove either fix as redundant state.

## Deferred findings

These require separate behavior decisions or performance evidence, rather than cleanup disguised as refactoring.

1. **Send failures lose drafts.** The composer clears immediately; the conversation ignores send errors. An async success/error contract should preserve failed drafts and expose retry.
2. **Polling lifecycle and errors.** Polling keeps visible history on failures but has no error surface. A task owns the model until stopped. Rapid cancellation/restart and incoming updates during transitions need dedicated integration coverage.
3. **Animation completion.** The overlay still uses a fixed duration wait, with bounded settlement afterward. Replacing it with actual completion signaling should be a separate simulator-tested behavior change. Exhausted settlement can still fall back to revealing native content.
4. **Cancellation handoff.** Normal completion releases the pixel target. User-driven cancellation relies on native interaction to take over; resize/disappearance cancellation deserves separate regression coverage before unifying these paths.
5. **Rendering work.** Markdown is parsed in bubble bodies; summary topics/participants and transition rows are computed on demand. Measure real workloads before introducing caches or additional stored projections.
6. **Initialization work.** ConversationView builds its initial presentations in its initializer. Moving that work must preserve first-load bottom positioning; do not switch to an empty initial render merely to shorten the initializer.
7. **Preview isolation.** Shared previews use the singleton mock store; sending can affect other previews. Feed previews begin with a topic sample before polling fills context.
8. **Accessibility and appearance.** Topic pills use a fixed font size; fixed navigation dimensions and avatar scaling warrant a Dynamic Type review. Existing user-selected styling was preserved.
9. **Topic fallback rules.** Composer input trims whitespace while display fallbacks generally check emptiness. Consolidation must distinguish server topic identity from editable draft normalization.
10. **Coverage boundaries.** Broad transport/authentication refactoring remains outside this audit. The explicitly requested removal of the retired configured-key path is included: ZulipConfig now contains only the server URL; mock clients no longer require configured credentials; real clients still use the signed-in account's API key. Stale configured-mode tests were updated to the current password/mock behavior.

## Files and organization

The existing Conversation, Composer, Timeline and Timeline/Rows folders remain appropriate. Pure presentation construction stays with presentation types; geometry stays with measurement types; transition interpolation stays separate from visual styling. Small private rendering components remain beside their owning views. No new state-owning coordinator, broad environment context or duplicate audit document was introduced.

## Diagnostics

In Debug builds, launch with:
- `XZ_TIMELINE_TRACE=1` for offset, bounds, settlement and handoff logs.
- `XZ_TIMELINE_DEBUG_SPACER=1` for the orange spacer and height label.

Both are off by default. The decoration does not participate in layout or hit testing.

## Validation

Run `python3 Scripts/check-conversation-core.py --timeline-only` on macOS. The temporary Swift package compiles actual app sources, including geometry measurement. Tests cover presentation membership/identity, duplicates and edits, ordering, summaries, joining, navigation anchors, center/sticky-topic selection, composer defaults, interpolation, scroll bounds and snapshot coverage behind glass.

Build the app with Xcode. Simulator checks must cover initial bottom positioning, the bottommost indoor-topic/Hana anchor, earlier-topic/feed roundtrips, scrolling after handoff, composer focus and topic editing, and debug visualization enabled/disabled. Builds and pure tests alone cannot establish animation correctness.

### Cleanup verification results

- Xcode build passed. All 11 timeline core tests passed, including timestamp/ID ordering and snapshot coverage. After removing the retired configured-key path and updating stale tests, the full command `python3 Scripts/check-conversation-core.py` also passed all 18 timeline/authentication tests.
- iPhone 18 Pro simulator, iOS 27.2: initial load at bottom; Hana's anchor drift 0.03 points; earlier topic/feed navigation drift 0.133 points with no late offset change as content height updated; native scrolling remained interactive.
- Composer focus, timeline-tap keyboard dismissal, draft-topic pinning, topic-editor Done/Cancel/swipe dismissal and restored keyboard focus passed. Done committed the edited topic.
- Spacer visualization was present with the debug flag enabled and absent with it disabled.
- A separate issue was observed: presenting the topic editor while the keyboard is already visible can shift the underlying timeline substantially toward earlier messages. Its cause and whether it predates this cleanup were not established; no keyboard-adjustment changes were made to address it.
- Reduce Motion, dragging during an active transition, incoming-message updates during a transition, and physical-device behavior were not exercised in this runtime pass. They remain regression scenarios, not claimed passes.

Runtime artifacts: DeviceInteractionSynthesize captures named `Verify Timeline Audit-15_31_49_349` (navigation), `15_32_43_547` (editor Done), `15_32_58_151` (editor swipe), and `15_33_51_339` (spacer hidden).
