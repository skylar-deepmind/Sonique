# Progress and handoff

See the [task workflow](task-workflow.md) and [documentation index](README.md).

## Next Steps

- **Current stage** — Mac supports four Clip modes. The iPhone probe read Standard with the right earbud alone. The first integrated build failed to confirm the mode in that scenario. Build 3 is installed and the phone tiles remain previews.
- **Confirmed next action** — For [T-006](#t-006-check-whether-clip-exposes-an-iphone-compatible-service), distinguish missing input from unrecognized replies to the initial query. Keep build 3 installed until an update is approved.
- **Recommendations** — Compare a mode-first launch with manual reads. Verify a complete read before testing foreground and refresh recovery or comparing multipoint reliability.
- **Blockers and decisions needed** — Multipoint interference is unproven. Further installations and physical trials require approval. No setting changes or deliberate disconnections. Review manufacturer access before distribution.
- **Resume here** — Follow [EXP-003](prototypes/2026-12-13-T-006-iphone-accessory.md) and [A9](project-prompt.md#acceptance-criteria). Check the [reader](../Sources/PhoneModeReader.swift) and [accessory session](../Sources/PhoneModeChannel.swift) against [ADR-001](decisions/2026-12-13-T-001-routing.md).
- **Verification** — [A1–A5](project-prompt.md#acceptance-criteria) complete. T-004 confirmed all four Mac modes on firmware 2.0.3. Menu access, five consecutive Mac reads and iPhone device information were verified on hardware. A6 still lacks iOS mode control and a deliberate disconnect test. No measured advantage over Sound Connect.

## T-002 Prepare the public repository

- Status **Completed**
- 2026-12-13 · Recorded provisional acceptance of the light purple grid, GPL-3.0 and privacy requirements in [decisions](decisions.md). Created the public GitHub repository. Kept pre-public development history private and prepared an independent public baseline. Added ignores, history checks and a local publication workflow.

- Verified `./scripts/check`, staged links and whitespace. Local history check rejected private metadata in the original commits. Synthetic cases covered contact details, home paths, team IDs, Bluetooth addresses, signing files and traces. Gitleaks 8.30.1 flagged a randomized test token. Simple low-entropy placeholders may evade scanning, so manual review remains required.

## T-001 Start Sonique

- Status **Completed**
- 2026-12-13 · Built the SwiftUI starter with Core Audio and AVAudioSession readers, manual refresh and a four-choice interaction preview. See the [design](design/2026-12-13-T-001-clip.md) and [architecture](decisions/2026-12-13-T-001-routing.md).
- Starter 0.1 · Seven tests passed on macOS with Xcode 26.3, Swift 6.2.4 and XcodeGen 2.49.0. Verified Mac detection against system output and exercised all four preview buttons. Inspected the missing-route state and large type in iOS 18.6 Simulator. See [verification](task-workflow.md).
- No physical iPhone or controlled reconnect test. Hardware mode changes and comparison with Sound Connect remain unverified.

## T-003 Verify read-only Clip communication

- Status **Completed**
- EXP-001 · If a single connected Clip exposes the expected service and answers read-only model, firmware and listening queries, use a native Mac transport for the next step. Otherwise record the last verified layer and leave mode selection in preview. Stop at ambiguity, denied permission, a failed handshake or timeout. Do not pair, change settings or record identifiers.
- [EXP-001](prototypes/2026-12-13-T-003-clip-readback.md) supported the native Mac approach. Added ACT-003 and updated ADR-001. Proceed with an independently implemented read-only client and synthetic tests. No raw data or probe code in the source tree.
- Added an on-demand, sandboxed Mac reader and opt-in live test. `./scripts/check` passed for both app targets. Protocol fixtures exercised all four modes, escaped bytes, corrupt frames, missing capabilities, wrong model and contradictory flags. `SONIQUE_LIVE_READ=1 swift test --filter ProtocolTests` passed all five protocol tests including a physical read. The first app read waited on Bluetooth authorization. After authorization two reads succeeded, including a refresh with a different preview selection. Reviewed three renderings. No device changes in this step.

## T-004 Switch and verify listening modes on Mac

- Status **Completed**
- 2026-12-13 · Authorized a bounded physical test covering all four listening modes with restoration. Gate writes on one verified Clip, the tested firmware and complete capability and mode responses. Keep background distance. No pairing, firmware update, route, volume or EQ writes.
- Built the transaction state machine and connected Mac tiles to it. Added tests for stale acknowledgements, firmware gating, background distance, confirmation, unsupported modes, contradictory results and inactive controls. The current [architecture](decisions/2026-12-13-T-001-routing.md) and [interaction](design/2026-12-13-T-001-clip.md) supersede the Mac preview.
- The first rapid sequence timed out after two confirmed changes. An independent read found Standard. Added serialized channel access and an 850 ms interval after closing. The next opt-in physical run passed in 9.5 s, exercising all four modes and independently verifying the restored starting mode and distance. The precise cause of the first timeout is unproven.
- `./scripts/check` passed Swift lint, 16 routine tests and both builds. Two hardware tests are excluded by default and were exercised separately. The sandboxed Mac app read Standard, showed a pending state and confirmed Standard on re-selection. Actual changes were verified through the same transport using the physical test. Reviewed all three example layouts. No iPhone hardware or deliberate disconnect test.

## T-005 Recover Mac reads and add menu bar access

- Status **Completed**
- 2026-12-13 · Started from a clean main at 35be465. Follow A1–A6 with simulated disconnects and opt-in read-only hardware checks. Do not replay settings or interrupt playback.

- Added an app-owned controller, route invalidation, a single transient read retry and a menu bar panel. `SONIQUE_LIVE_READ=1 swift test --filter RecoveryTests` passed four simulated cases and five consecutive read-only sessions in 5.7 seconds. Covered stale completions, same-name replacement, permission denial, concurrent actions and no replay. No deliberate physical disconnect or mode changes.
- Verified both app builds and rendered menu layout. Used the menu bar action to read the physical Clip, checked the selection in both surfaces and returned to the main window. Updated synchronization rules under D-004.

## T-006 Check whether Clip exposes an iPhone-compatible service

- Status **In progress** — Isolate why the initial mode query did not produce a valid reply.
- EXP-002 · If an already connected Clip exposes the candidate service and a usable pair of characteristics, pursue a read-only mobile transport. If service discovery is inconclusive, keep iOS mode controls in preview and add a bounded on-device diagnostic. Never issue mode changes or retain identifiers.
- [EXP-002](prototypes/2026-12-13-T-006-iphone-services.md) found a real audio match, battery and firmware, but did not identify a control channel. Choose limited standard reads for ACT-006. Keep temporary builds and all signing inputs outside Git.
- Added foreground, read-only iPhone battery and firmware checks with partial-result handling, timeout, cancellation and retry. The signed SoniquePhone target replaced the temporary app on a paired iPhone. Debug console flags reported both values available. The console attachment later timed out as configured. The app remained installed and running. No mode, route or pairing changes. Removed the external device workspace.
- Verified default and accessibility-large empty states on iOS 18.6 Simulator and inspected the rendered phone fixture, Mac window and menu. Physical iPhone UI automation was unavailable without an additional agent, so physical verification covers the values returned to the app, not the screen layout. Fixed a Swift lint issue in the Mac recovery test fixture.
- `./scripts/check` covers 23 routine tests, Swift lint, both debug builds and staged documentation. Three live hardware tests are opt-in. See T-005 for the separate read-only run. No physical disconnect or mode write attempted this round.
- 2026-12-13 · Reopened under [Q-003](decisions.md) for app recognition during working audio, especially right-only use. Shared MDR decoding and GET requests with iOS. The app still uses BLE for details only. Prepared [EXP-003](prototypes/2026-12-13-T-006-iphone-accessory.md) outside Git. No physical trial yet.
- `./scripts/check` passed on macOS: 24 routine tests, 3 opt-in tests skipped, lint, both debug builds and staged documentation checks. Verified the exact GET and ACK sequence. On iOS 18.6 Simulator, all four synthetic mode snapshots decoded and the probe stopped without a Clip route. A6 and A9 remain open.
- 2026-12-13 · [EXP-003](prototypes/2026-12-13-T-006-iphone-accessory.md) on a physical iPhone with the query from 201816a: one launch, one Clip route match, one protocol candidate, no identity match, zero sessions and zero mode reads. No command sent. Restored and verified Sonique 0.1. The revised probe passed 11 synthetic checks and signed compilation outside Git.
- After restoration, `./scripts/check` passed on macOS with 24 routine tests, both debug builds, lint and staged documentation checks. Three optional Mac hardware tests were skipped. No right-only comparison or iPhone switching verified.
- 2026-12-13 · Second authorized [EXP-003](prototypes/2026-12-13-T-006-iphone-accessory.md) launch, both earbuds: one current Clip route, one YY2999 match, one session and one complete Standard read in 1.279 seconds. Restored and verified Sonique 0.1. No settings changed. This is a baseline for A9, not a right-only result.
- Rechecked the 11 synthetic identity cases and verified the signed probe contained no mode change transaction. `./scripts/check` passed on macOS with 24 routine tests, lint, both debug builds and staged documentation checks. Three optional Mac hardware tests were skipped.
- 2026-12-13 · [Two authorized right-only launches](prototypes/2026-12-13-T-006-iphone-accessory.md) on iPhone: two matching audio routes, one session, zero complete mode reads. The diagnostic retry stopped before stream setup. Verified restoration of Sonique 0.1 after each attempt. No setting changes. A9 remains open.
- Eleven synthetic identity checks passed. Neither signed build contained the mode change transaction. After restoration, `./scripts/check` passed on macOS: 24 routine tests, both debug builds, lint and staged documentation checks. Three optional Mac hardware tests were skipped.
- 2026-12-13 · [One authorized left-only launch](prototypes/2026-12-13-T-006-iphone-accessory.md) matched Clip audio but timed out during discovery, as in the right-only diagnostic trial. No session, query or mode change. Restored and verified Sonique 0.1 on the phone.
- Verified the signed read-only build and 11 synthetic identity checks. `./scripts/check` passed on macOS with 24 routine tests, both debug builds, lint and staged documentation checks. Three optional Mac hardware tests were skipped.
- 2026-12-13 · [Two-ear diagnostic control](prototypes/2026-12-13-T-006-iphone-accessory.md) on iPhone: Clip audio at 14 ms, discovery timeout at 10.05 seconds, no session or query. The signed protocol declaration matched the filter. Restored and verified Sonique 0.1. Single-ear use alone cannot explain the failures.
- Verified the unchanged probe and 11 synthetic identity cases. `./scripts/check` passed on macOS with 24 routine tests, both debug builds, lint and staged documentation checks. Three optional Mac hardware tests were skipped.
- 2026-12-13 · Revised the isolated [EXP-003 probe](prototypes/2026-12-13-T-006-iphone-accessory.md) to separate accessory presence, identity and protocol availability. Added an opt-in foreground comparison. Verified 11 identity cases, 20 discovery cases, 343 combinations, delayed readiness, interruption and retry limits. iOS 18.6 Simulator decoded four synthetic modes and stopped on a missing route. No physical trial or production app change.
- Verified the signed probe excluded mode changes. `./scripts/check` passed on macOS: 24 routine tests, both debug builds, lint and staged documentation checks. Three optional Mac hardware tests were skipped. A9 remains open.
- 2026-12-13 · [Two-ear launch and foreground comparison](prototypes/2026-12-13-T-006-iphone-accessory.md) in one installation: same Clip route, empty app-visible accessory list through the launch timeout and at the first return sample. The return ended without a captured result. Verified Sonique 0.1 restoration. No mode read confirmed.
- Updated the external probe only. Rebuilt the signed read-only target and verified interruption reporting, timeout retention, stale mode clearing, discovery cases, foreground limits, four synthetic modes and the missing-route stop in iOS 18.6 Simulator. No further physical run.
- `./scripts/check` passed on macOS with 24 routine tests, both debug builds, lint and staged documentation checks. Three optional Mac hardware tests were skipped. A9 remains open.
- 2026-12-13 · [Notification and single-host comparison](prototypes/2026-12-13-T-006-iphone-accessory.md): both registration orders returned empty lists. With Mac disconnected, Standard read in 1.219 seconds and again in 1.208 seconds with only the right earbud active. An intervening loss of audio stopped discovery. Verified restoration of Sonique 0.1 after every installation. The observations support read-only integration but do not establish causality.
- Verified synthetic notification timing, receipt recovery and interruption handling on iOS 18.6 Simulator. Eleven host simulations checked trial limits and restoration. `./scripts/check` passed on macOS with 24 routine tests, both debug builds, lint and staged documentation checks. Three optional Mac hardware tests were skipped.
- 2026-12-13 · Added an independent 10-second read action to iPhone Debug 0.1 (2). Only a single current Clip route and a matching accessory can start a session. Leaving the foreground or replacing the output invalidates the last read. The local preview stays independent. See [ACT-006](design/2026-12-13-T-001-clip.md).
- `./scripts/check` passed on macOS with 29 routine tests, lint, both Debug builds and staged documentation checks. Skipped three opt-in Mac hardware tests. Synthetic tests covered all four modes, fragmented streams, exact read-only traffic, ambiguous accessories, retry and delayed results. Inspected fixture layouts and the empty route at normal and accessibility sizes on iOS 18.6 Simulator. Verified the signed Debug app contains the reader and no change transaction. The Release simulator build excludes the accessory declaration and framework.
- 2026-12-13 · With permission, installed and launched the signed iPhone Debug 0.1 (2) from 8f7c564. Verified the signature, protocol declaration, installed version change from build 1 to 2 and successful launch. Left build 2 installed as requested. The user confirmed right-only audio and a disconnected Mac before launch. Launch alone does not query the listening mode.
- After installation, `./scripts/check` passed on macOS with 29 routine tests, Swift lint, both Debug builds and staged documentation checks. Three optional Mac hardware tests were skipped. No mode changes or connection changes were requested by the app.
- 2026-12-13 · [A9](project-prompt.md#acceptance-criteria) on iPhone Debug 0.1 (2), right earbud only, Mac disconnected. One manual attempt matched the audio route and returned the generic failure. Zero verified mode reads. Session creation, query delivery, reply count and elapsed time are unknown. The message did not distinguish these stages.
- A synthetic regression failed on build 2 logic when a complete query was followed by a queued acknowledgement. Build 3 tracks the query boundary separately and still rejects a reply before the query is fully sent. It consumes input in the stream callback, retains the delegate until cleanup and shows the failed stage or the count of verified replies. The synthetic failure does not establish the cause on hardware.
- `./scripts/check` passed on macOS with 35 routine tests, lint, both Debug builds and staged documentation checks. Three opt-in Mac hardware tests were skipped. The regression passed along with partial-query, stream-event, late-callback and error presentation checks. Verified the signed build 3 contains the reader without mode transactions. The Release simulator build still excludes the accessory protocol and framework.
- 2026-12-13 · Updated the paired iPhone with permission. Verified the signature of Debug 0.1 (3) from eba488f, the change from build 2 to 3 in the app inventory and successful launch. Left build 3 installed. No automatic mode read or change.
- Two right-only manual reads on build 3 with Mac disconnected matched Clip audio, opened two sessions and timed out at the 10-second budget with no validated first reply. The second was a retry after the information reader had stopped. Both output streams accepted the first query. Neither result establishes delivery to Clip, absence of incoming bytes or the cause. No settings changed.
- After installation, `./scripts/check` passed with 35 routine tests, lint, both Debug builds and staged documentation checks. Three optional Mac hardware tests were skipped.

## T-007 Simplify the project guide

- Status **Completed**
- 2026-12-13 · Started from a clean main at d514ea0. Moved task and skill instructions to the [workflow](task-workflow.md) and specialist links to the [index](README.md). Kept prerequisites, device-state distinctions, privacy and synchronization visible in the [root guide](../AGENTS.md).
- Checked local links and section anchors from the root and index, including setup, UI, device boundaries and publication. Repeated read-only previews were stable. `./scripts/check` passed on macOS with 23 routine tests, both debug builds and staged documentation checks. Three opt-in hardware tests were skipped for this documentation change.
- 2026-12-13 · Follow-up to e0cbe7f. Reviewed both directory guides. Kept the version and local triggers in [docs/AGENTS.md](AGENTS.md), moved detail rules to the [writing guide](writing.md) and extended Markdown link checks to guides at any depth.
- In a temporary repository, a staged `modules/audio/clip/AGENTS.md` linking to a missing sibling previously passed. The checker now reports the missing file, passes once the target is staged and reports a subsequent deletion. Root and nested links, unstaged edits, symlinks and repeat previews were checked. `./scripts/check` passed with 23 routine tests and both builds. The three opt-in hardware tests were outside scope.

## T-008 Preserve next steps across sessions

- Status **Completed**
- 2026-12-13 · Started from clean main at 04d61b1. Replaced the stage summary with a single [handoff](#next-steps) and separated proposed product work from confirmed actions. See the [session workflow](task-workflow.md#task-records-and-closeout).
- Checked the entry link, task anchors, source paths and evidence without relying on chat history. The task parser distinguished an unfinished action from a completed task with only recommendations in temporary repositories. Earlier task records stayed intact. `./scripts/check` passed on macOS with 23 routine tests, both builds and documentation checks. Three opt-in hardware tests were outside scope.
