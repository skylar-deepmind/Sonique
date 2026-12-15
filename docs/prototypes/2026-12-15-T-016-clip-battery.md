---
id: EXP-013
task: T-016
title: "Check native Clip battery reporting"
type: experiment
status: completed
created: "2026-12-15"
updated: "2026-12-15"
owner: "Sonique"
related: [EXP-002, ADR-001]
---

# Check native Clip battery reporting

## Context and scope

[T-016](../progress.md#t-016-native-headphone-controls) received zero twice from the generic Bluetooth battery field while the iPhone Batteries widget reported a full Clip. A firmware read worked. The widget is a comparison, not an app data source.

## Decision to resolve

Use separate native battery information only if the headset advertises a compatible read and returns a validated pair. Otherwise withhold the disputed zero and keep the firmware result.

## Evidence plan

On one current physical Clip, verify the model and firmware and inspect the advertised read capabilities against the [community field definitions](https://raw.githubusercontent.com/mos9527/SonyHeadphonesClient/6d6296ad48e02d58a9d1eb65a6f546a3a8069824/libmdr/include/mdr/Generated/ProtocolV2T1.hpp). Allow one eight-second session per check, at most two sessions. Require two levels in range and a recognized charging status per ear. Stop on ambiguity, mismatch, unsupported fields, timeout or route loss. No settings, private identifiers or packet logs. Compare the result with the system indicator before deciding whether to test it on iPhone. A Mac result alone cannot establish iPhone access.

## Findings and evidence

Supported on macOS 15.6.1 for one Clip on firmware 2.0.3. The iPhone Batteries widget reported 100% through accessibility while Debug 19 displayed 0%. Debug 20 received zero again from the generic field on both the initial read and the delayed check.

An initial channel attempt failed before sampling. The first complete session stopped before the battery query because the command number did not identify a capability. After checking the [supported function identifiers](https://github.com/mos9527/SonyHeadphonesClient/blob/6d6296ad48e02d58a9d1eb65a6f546a3a8069824/libmdr/include/mdr/Generated/ProtocolV2.hpp) and the [status fields](https://github.com/mos9527/SonyHeadphonesClient/blob/6d6296ad48e02d58a9d1eb65a6f546a3a8069824/libmdr/include/mdr/Generated/ProtocolV2T1.hpp), the second session confirmed support for separate ear levels. One read returned 100% left and 99% right. The comparisons were sequential. They establish a conflict with the generic zero without establishing how iOS calculates its value.

Keep native reads optional and limited to the verified model, firmware and capability. Never derive one ear from the other or infer a case value. Retained the isolated experiment locally. See [T-016](../progress.md#t-016-native-headphone-controls) for the separate iPhone trials.
