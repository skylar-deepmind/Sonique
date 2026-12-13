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

**Simulation.** In Debug 0.1 (12), Foundation memory streams acknowledged a playback message in the baseline and a fragmented mode notification in the tap window without issuing a query. The same streams then sent seven GETs and returned Voice Boost. Silent windows produced one initial query and no new session. A damaged checksum and invalid fields never produced a verified mode. Controller tests covered a failed first condition, a successful second read and subsequent selection and refresh with synthetic results. The isolated workspace is retained outside Git.

**Hardware setup.** Verified update from build 11 to 12 and launch of the comparison. The listener starts each observation on the phone.

**First comparison excluded.** The listener heard computer audio after taking the earbuds out of the case. A subsequent Mac inventory showed Clip as both the default output and the system sound output. This violates the single-host condition. It cannot establish which source was active at each step or whether the Mac affected the control channel.

At the listener’s request, relaunched the installed build 12 in comparison mode, clearing the prior in-memory results. A fresh Mac inventory no longer listed Clip as an audio output. No installation, pairing change or automatic mode command was needed.

During the two-minute observation after relaunch, all 61 Mac audio inventory samples were free of Clip outputs. Samples were two seconds apart. This observation cannot rule out brief changes between samples, establish Bluetooth disconnection or verify what the iPhone received.

**Both conditions passed A10.** The listener reported turning off **Connect to two devices simultaneously** in Sound Connect and normal operation in both apps. The restarted build 12 results screen showed the following outcomes on a physical iPhone.

| Condition | Quiet window | Tap window | Initial read | Verified change | Manual refresh |
| --- | --- | --- | --- | --- | --- |
| Continuous wear | No data | Mode notification | Standard | Voice Boost | Voice Boost |
| Fresh start | No data | Mode notification | Sound Leakage Suppression | Background Music | Background Music |

The initial reads followed the observation windows. A notification during the prompt is independent of the full read and does not confirm its own cause. A confirmed change required a matching readback on firmware 2.0.3 with unchanged background distance. The results screen does not give the distance value, session count or timing. Only the categorical outcomes are retained.

**Interpretation.** A fresh start was unnecessary in the successful continuous-wear trial. Disabling multipoint on Clip and disconnecting one host are distinct conditions. The setting is a useful recovery lead. Earlier attempts also differed in startup timing, accessory state and interaction. There was no matched comparison with multipoint enabled. Neither causation nor a general success rate follows from these two observations.

**Follow-up.** The ordinary Debug flow shares the change and refresh operations. Its initial read skips the observation windows. Check it without a preceding left tap before attributing success to the setting alone. Keep right-only use and operation with multipoint enabled separate. Do not change the headset setting automatically.
