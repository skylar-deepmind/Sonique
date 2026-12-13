---
id: EXP-005
task: T-009
title: "Compare Clip startup and unsolicited mode notifications"
type: experiment
status: partial
created: "2026-12-13"
updated: "2026-12-13"
owner: "Sonique"
related: [Q-003, ADR-001, EXP-004]
---

# Compare Clip startup and unsolicited mode notifications

## Context and scope

Two [A10](../project-prompt.md#acceptance-criteria) launches in the same reported wearing condition submitted initial queries without receiving data. Local tap controls still worked. Neither the delivery of the queries nor the reason for silence is known.

## Decision to resolve

If only the fresh wear cycle yields a full read, prioritize startup and session retention. If a valid mode notification arrives during the tap window but a subsequent read fails, investigate request delivery and initialization. If the channel remains silent throughout, review accessory readiness and transport alternatives. Silence alone cannot establish whether firmware emits tap notifications before initialization.

## Evidence plan

Compare continued two-ear use with a user-confirmed fresh two-ear start on the same iPhone and build. Keep the Mac off Clip. Start each comparison explicitly with Clip as the current output. Stop on route loss, deactivation, ambiguity or stream failure. Allow up to six seconds to open, two seconds of hands-off observation, seven seconds for one user double tap on the left earbud, then up to ten seconds for one complete read on the same streams. Stop within 26 seconds. No automatic session replacement or mode command in the comparison. Protocol acknowledgements are allowed.

Classify input separately before and during the prompt. Count a mode notification only if its frame and mode fields validate. The prompt indicates a time window, not proof of a physical tap. Ask whether the listener heard the change. A tap changes the headset locally. Only the complete seven checks may establish a mode. After a supported result, the listener may select a different mode and refresh once under A10. No automatic retry or restoration.

Use synthetic frames to verify timing, validation, cancellation and write boundaries. Real hardware is required to establish phone behavior. Keep the comparison in memory with no packet logs, stored device identifiers or audio recording. Stop after the two conditions or at the user's request.

## Findings and evidence

**Supported in simulation only.** In Debug 0.1 (12), Foundation memory streams acknowledged a playback message in the baseline and a fragmented mode notification in the tap window without issuing a query. The same streams then sent seven GETs and returned Voice Boost. Silent windows produced one initial query and no new session. A damaged checksum and invalid fields never produced a verified mode. Controller tests covered a failed first condition, a successful second read and subsequent selection and refresh with synthetic results. The isolated workspace is retained outside Git.

**Hardware results pending.** Verified update from build 11 to 12 and launch of the comparison. The listener starts each observation on the phone. Neither causal hypothesis has been established.
