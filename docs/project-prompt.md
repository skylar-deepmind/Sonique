# Start Sonique · T-001

## Users, goals and inputs

Help a Mac and iPhone listener locate LinkBuds Clip when Sound Connect misses them and reach four listening options directly. Inputs are the current OS audio outputs, foreground and route changes, a manual refresh and a chosen mode. See the [project scope](intent.md).

## Confirmed scope and decision IDs

[D-001, Q-001 and Q-002](decisions.md) cover macOS and iOS, LinkBuds Clip first and four options in order, 标准, 背景音, 人声增强 and 漏音抑制. These are the target outcomes. The following startup milestone is an engineering proposal under the requested Start Project workflow.

## Deliverables and limits

Build a native starter on each platform, implement read-only route detection, exercise the four choices locally with an explicit preview label and give the next contributor a single check command. No competing model controls, EQ editor, accounts, network service, firmware updates, audio interruption or unverified writes. Leave new inconveniences unallocated until observed.

## Acceptance criteria

| ID | Starting conditions | Action | Observable result | Verification |
| --- | --- | --- | --- | --- |
| A1 | Clip is the current Bluetooth output | Launch or refresh | Identify Clip as current | Fixture and real host if available |
| A2 | Mac lists Clip but another output is current | Refresh | Identify the available Clip separately | Fixture and Core Audio inventory |
| A3 | Another model, a wired namesake or no route | Launch | No false Clip success. iOS requires a matching session output before reading details | Fixture and simulator |
| A4 | Route changes, read fails or app returns | Observe or retry | Replace stale state, show a recovery action and never change playback | Transition tests and manual smoke |
| A5 | No verified control channel | Inspect the four choices | Mac and local iPhone Debug keep controls disabled until verification. iPhone Release marks a local selection as preview only | State tests and rendered examples |
| A6 | Verified session on a physical Clip | Choose each advertised mode, disconnect during a change and reconnect | Only matching readback confirms a mode. Clear stale results and withhold unavailable options | Mac 2.0.3 switching verified. Two iPhone targets verified under A10. Remaining targets and deliberate disconnects pending |
| A7 | The Mac desktop app is running | Open the waveform in the menu bar and refresh | Menu and main window show one confirmed selection, without duplicating a write | Menu smoke and injected recovery tests |
| A8 | Clip is the iPhone output | Allow Bluetooth and request details | Show available battery and firmware values, with no mode writes. Clear on route loss | Physical device read, decoder tests and simulator fallback |
| A9 | Clip audio already works on iPhone, with the left earbud in its case and only the right in use | In Debug, tap **读取耳机音效** on launch, after returning to the foreground and after refresh without opening Sound Connect or reconnecting | Distinguish the audio route from an app session. Read the actual mode or report it unavailable. Clear the result on loss of foreground activity. On verified 2.0.3, tap another mode and confirm by full readback. Keep the distance and never replay an interrupted change | [Build 7](progress.md#t-006-check-whether-clip-exposes-an-iphone-compatible-service) read Standard on the first session in 1.843 seconds during one mode-first launch. Manual refresh, foreground return and session replacement still need hardware evidence. Build 9 read Standard on launch. The user reported a failed switch and subsequent failed reads. The two-ear A10 results do not verify right-only switching. |
| A10 | Both earbuds in use, Clip plays iPhone audio | Read once, tap another mode only after a supported read, then manually refresh after confirmation | Verify the requested mode and original distance. The subsequent read should agree. Stop on the first failure without repeating a change | Passed in [Debug build 12](prototypes/2026-12-13-T-009-two-ear-response.md) with multipoint off and a tap prompt before reading. Standard to Voice Boost and Sound Leakage Suppression to Background Music both matched on refresh. Ordinary startup and multipoint-on reliability remain open. |
| A11 | Mac running with one paired Clip, both earbuds worn | From the waveform request a connection if missing. If available, select Clip or another output and check the window. Switch away externally | Separate Bluetooth status, Mac default audio and verified mode. A click may change playback. Refresh, launch, stale completions and reconnection must never request an output or connection. No repeated writes | [Injected routing tests](../Tests/RoutingTests.swift), renderings and host inventory. [Physical test](progress.md#t-011-quick-access-on-mac) verified speaker and Clip selection while connected, mode readback, and clearing on external disconnect. One explicit menu request reconnected Clip from iPhone and macOS made it the default |
| A12 | iPhone with both earbuds available | Open the system picker. Dismiss once, then select Clip if listed or connect in Settings. Return and refresh. On Debug 13 or later follow A10 without a preceding tap prompt | Show the observed session output, including unchanged and non-Clip routes. Require a single current Clip for reads. Clear stale modes on route loss and never replay a change. Release stays in preview | [State tests](../Tests/ClipTests.swift) and simulator layout. [Physical build 13](progress.md#t-012-choose-the-iphone-output) opened the picker without Clip while Mac was using it. The listener confirmed Clip output after the Bluetooth settings fallback. Build 13 had no incoming data. [Debug 14](progress.md#t-012-choose-the-iphone-output) reached 4/7 on its initial read. Debug 15 initially received no data even after reopening. The listener later reported a successful mode read after returning Clip to the case and taking it out again. A subsequent return from Mac reached 4/7 with the fifth request fully submitted locally. Change and refresh remain unverified in this flow |

## Stopping conditions and deferred items

Stop startup after A1–A5 have repeatable checks, two runnable targets and documented gaps. A6 continues after startup. See T-004 for live Mac controls. For A9, count attempts, route matches, session opens, complete mode reads and time to readback separately for each wearing condition and trigger. Battery, firmware or preview success is not a mode read. Compare equivalent trials before claiming better recognition than Sound Connect. A6 disconnect safety remains separate. Record results in [progress](progress.md).
