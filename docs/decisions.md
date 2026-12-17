# Decision index

## T-019 · 2026-12-17

- [ADR-001](decisions/2026-12-13-T-001-routing.md#t-019--protocol-compatibility) · The listener approved checking protocol compatibility for native mode changes. This replaces the fixed firmware requirements below for Clip and XM5. Keep device binding, fresh state checks and readback. [A19](project-prompt.md#acceptance-criteria) covers compatibility across revisions.

## T-016 · 2026-12-15

- Q-002 and Q-004 · 2026-12-15 revision. Prioritize native mode changes on Mac and the headset. A failed iPhone mode read need not block listening or a handoff. Retain experimental reads and require verification before showing a mode. The requested Clip cycle would replace Sound Leakage Reduction with Background Music if supported. [EXP-014](prototypes/2026-12-15-T-016-clip-taps.md) found no such assignment on firmware 2.0.3. Keep all four Mac choices and the stock headset gesture.

- Q-003 · 2026-12-15 second review. The listener chose B for both [headset illustrations and spacing](design/2026-12-13-T-001-clip.md#t-016--mac-output-icons). Center the controls to avoid large gaps. Replace permanent labels with hover names. Keep three distance waves in one row above the Clip cup during adjustment. A normal click keeps the current distance and leaves the slider visible. The follow-up keeps both headsets graphite in light appearance and gives them a common warm white finish in dark appearance. Remove the rectangular focus ring around the cup.
- Earlier Q-003 · 2026-12-15. The listener approved the headset-first [Mac menu](design/2026-12-13-T-001-clip.md#t-016--mac-output-icons) with seven selected mode icons. Click the active headset to disconnect from Mac, the other to connect or select it. Keep ordinary outputs behind the right-hand menu. This replaces the output grid in 0c2d280 because two rows of circles were hard to distinguish. See [A18](project-prompt.md#acceptance-criteria).
- Earlier Q-003 · 2026-12-15, superseded above. The listener wanted compact circular icons in the Mac menu and direct access to other audio outputs even without a Sony headset. [SCR-002](design/2026-12-13-T-001-clip.md#t-016--mac-output-icons) replaces the expandable picker and text rows from the earlier T-016 layout. This revision leaves iPhone unchanged. See [A18](project-prompt.md#acceptance-criteria).

- Q-001 and Q-003 · The listener now wants both Clip and WH-1000XM5 on Mac and iPhone, current output volume and minimal surfaces. This extends T-013 and T-014 while retaining explicit handoff and menu-only Mac access.
- Q-002 and Q-004 · Native modes only. Keep the four Clip choices, including [firmware background music](https://www.sony.com/electronics/support/software/00377959). Add [noise cancellation, ambient sound and off](https://helpguide.sony.net/mdr/wh1000xm5/v1/en/contents/TP1000541015.html) on XM5 for Mac. This replaces all T-015 simulation and tuning requirements. [A15–A17](project-prompt.md#acceptance-criteria) supersede A14. See [EXP-012](prototypes/2026-12-15-T-016-xm5-control.md).

## T-001 · 2026-12-13

- D-001 · Confirmed by the [opening brief](intent.md). Target macOS and iOS only. Prioritize recognition and easier sound adjustment. Revisit platform scope on user request.
- Q-001 · Confirmed by the user in round 1. Start with LinkBuds Clip only. Supersedes the initial two-model proposal for this milestone.
- Q-002 · Confirmed by the user in round 1. The requested modes are “标准、背景音、人声增强、漏音抑制”. Drop generic EQ and ANC controls from the startup scope. Check the meaning and availability of each mode before designing writes.

### Earlier proposals · superseded by round 1

- Q-001 · Original proposal. Which models should lead? Consider a second model as a negative test case. Start with both for recognition and XM5 for control research unless the user prefers another order. Inventory alone cannot establish hardware control.
- Q-002 · Original proposal. Which sound task matters most? Preset switching offers a short path. Manual EQ and ambient sound need separate capability checks. Preserve this choice independently of device recognition.

### Startup recommendations · 2026-12-13

- [PROD-001](design/2026-12-13-T-001-clip.md) · Light purple and four tiles provisionally accepted on 2026-12-13, superseding the initial unconfirmed layout proposal. Keep the list for accessibility and revisit styling with feedback.
- [ADR-001](decisions/2026-12-13-T-001-routing.md) · Proposed native output readers and independent device verification. Revisit with A6 hardware evidence.

## T-002 · 2026-12-13

- D-002 · Confirmed. Public personal GitHub repository Sonique, with sensitive data excluded from history. Use the [publication checks](task-workflow.md#public-repository-checks).
- D-003 · Confirmed GPL-3.0. Use [version 3 only](../LICENSE) for the public code. Revisit only with explicit authorization.

## T-003 and T-004 · 2026-12-13

- [ADR-001](decisions/2026-12-13-T-001-routing.md) · The Mac implementation now includes user-initiated reads and confirmed changes after [EXP-001](prototypes/2026-12-13-T-003-clip-readback.md). The original restriction to the tested firmware and device was revised by [T-019](#t-019--2026-12-17) for firmware only.
- [PROD-001](design/2026-12-13-T-001-clip.md) · ACT-004 supersedes the initial Mac preview. iPhone controls remain local. The light purple grid stays provisional.

## T-015 · 2026-12-15

- Q-004 · The listener reported that adjusting the three modes could not recover the sound quality. [EXP-011](prototypes/2026-12-15-T-015-stereo-detail.md) supports a separate stereo path. **自然** prioritizes preserving detail. Its spatial effect remains unverified.

- Q-004 · The listener wants multiple modes with independent adjustments. [ACT-011](design/2026-12-13-T-001-clip.md#t-015--act-011-background-music) retains the Mac switch. The three starting mixes, parameter ranges and per-mode persistence are implementation choices. [A14](project-prompt.md#acceptance-criteria) covers tuning and separation from activation.

- Q-004 · The listener preferred F in [EXP-009](prototypes/2026-12-15-T-015-measured-rooms.md) but still found it too close. Prioritize music that stays far in the background. Keep the ceiling source as a separate listening goal. [EXP-010](prototypes/2026-12-15-T-015-background-distance.md) compares two quieter alternatives offline.
- Q-001 and Q-003 · Extend the Clip-first milestone on Mac to the observed WH-1000XM5. This replaces the XM5 deferral under T-011. Keep T-012 and right-only trials deferred.
- Q-004 · The listener described a ceiling or rear source on Clip and found 8a09d9c perceptually different. Target an elevated rear image under [A14](project-prompt.md#acceptance-criteria). The two virtual speakers are an implementation choice. Perceived direction needs listener confirmation.
- Q-004 · Confirmed by the listener. Simulate music playing farther away on Mac. No ambient passthrough, extra sound source or XM5 firmware commands. One temporary trial was authorized with user-managed system permission and shutdown afterward. See [ACT-011](design/2026-12-13-T-001-clip.md#t-015--act-011-background-music) and [ADR-001](decisions/2026-12-13-T-001-routing.md#t-015--mac-background-music).

## T-014 · 2026-12-15

- Q-003 · Confirmed Mac menu bar only. Keep iPhone behavior unchanged. This replaces the two Mac surfaces and provisional desktop grid in T-005 and T-011. [SCR-002](design/2026-12-13-T-001-clip.md#t-014--scr-002-mac-menu-only) keeps output and mode changes one click away. See [A7 and A11](project-prompt.md#acceptance-criteria).

## T-013 · 2026-12-14

- Q-003 · The listener wants to request Clip from inside Sonique on iPhone without repeated Control Center navigation. This revises the T-011 iPhone entry point only. Keep the system picker and Settings fallback. Continue [T-012](progress.md#t-012-choose-the-iphone-output) independently.
- [ACT-010](design/2026-12-13-T-001-clip.md) and [ADR-001](decisions/2026-12-13-T-001-routing.md) use an optional shortcut configured on the phone. The physical result must be verified separately under [A13](project-prompt.md#acceptance-criteria).

## T-011 · 2026-12-14

- Q-003 · The listener prioritizes quick two-ear use on one host at a time. Keep both devices paired and leave multipoint as configured. Choose the listening host explicitly. Start with Mac menu access, then the iPhone system picker and ordinary mode verification. This supersedes the priority order under T-009 and defers the right-only part of T-006. No audio mixing or notification forwarding. Confirm WH or WF when starting XM5 work. Extra effects remain future work.
- [ACT-008](design/2026-12-13-T-001-clip.md) and [ADR-001](decisions/2026-12-13-T-001-routing.md) supersede read-only Mac output discovery for explicit actions only. Manual Bluetooth handoffs have worked reliably for the listener. Verify app behavior separately under [A11](project-prompt.md#acceptance-criteria).

## T-005 and T-006 · 2026-12-13

- Q-003 · Confirmed for T-006. Prioritize reading the active mode directly on iPhone. Measure app recognition with working Bluetooth audio, including right-only use. [Sony's tap assignments](https://helpguide.sony.net/mdr/2999/v1/en/contents/F015_About_the_tap_controls.html) put mode switching on the left and playback on the right by default. Changing gestures is not the requested solution. [A9](project-prompt.md#acceptance-criteria) separates readback from later authorized switching.
- Q-003 · 2026-12-13 clarification. Continue [T-006](progress.md#t-006-check-whether-clip-exposes-an-iphone-compatible-service) independently. A working Sound Connect session is optional comparison evidence. It must never gate Sonique development, verification or normal operation.
- [ADR-001](decisions/2026-12-13-T-001-routing.md) and [ACT-006](design/2026-12-13-T-001-clip.md) · After a successful right-only trial, local iPhone Debug builds can query the mode through External Accessory. Release and preview controls remain unchanged.
- D-004 · The owner requests synchronization with the public GitHub main branch after each completed round once the outgoing changes pass tests, sanitization and privacy review. Revisit if publication instructions change or upstream diverges. No force pushes or unrelated refs.

## T-009 · 2026-12-13

- Q-003 · After a failed build 9 switch, establish two-ear read, tap and refresh behavior first under [A10](project-prompt.md#acceptance-criteria). Keep the right-only A9 goal open. [ADR-001](decisions/2026-12-13-T-001-routing.md) allows brief foreground reuse starting with build 10.

- Q-003 · Prioritize real iPhone mode switching, then background effects, runtime analysis, mixing and finally design refinements. [ACT-007](design/2026-12-13-T-001-clip.md) supersedes the preview constraint for local iPhone Debug builds. [ADR-001](decisions/2026-12-13-T-001-routing.md) originally limited writes to a verified Clip on 2.0.3 following a tap. [T-019](#t-019--2026-12-17) replaces the firmware restriction. Device trials need user participation. Release remains unchanged.
- [PROD-001](design/2026-12-13-T-001-clip.md) and [ADR-001](decisions/2026-12-13-T-001-routing.md) · Reuse the provisional four-tile layout in a smaller Mac menu bar panel. Only retry reads. Verify mobile Bluetooth service availability before enabling any iPhone commands.

## T-010 · 2026-12-13

- D-005 · Keep Sonique during development. When the planned features are ready and preparation for the first public app release begins, remind the owner to check for name conflicts and decide whether to keep Sonique. If the owner chooses a new name, coordinate the app, project, documentation and GitHub repository changes. Review the bundle ID separately. No rename is authorized yet.

## T-012 · 2026-12-14

- [ACT-009](design/2026-12-13-T-001-clip.md) and [ADR-001](decisions/2026-12-13-T-001-routing.md) · Use a public system picker for Q-003 on iPhone. Show the observed session route and maintain a manual fallback. Verify picker availability with both earbuds before claiming an in-app handoff.
