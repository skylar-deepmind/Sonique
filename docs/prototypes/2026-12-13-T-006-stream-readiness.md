---
id: EXP-004
task: T-006
title: "Check iPhone stream readiness before the first Clip query"
type: experiment
status: partial
created: "2026-12-13"
updated: "2026-12-13"
owner: "Sonique"
related: [Q-003, ADR-001, EXP-003]
---

# Check iPhone stream readiness before the first Clip query

## Context and scope

[A9](../project-prompt.md#acceptance-criteria) concerns right-only listening with working audio. The [standalone reader](2026-12-13-T-006-iphone-accessory.md) read Standard once. Integrated builds 4 and 5 submitted the version request but read no bytes. Neither recorded when the input stream opened.

## Decision to resolve

Can build 5 submit a query or a retry while the receive path is still unconfirmed? If so, require both open events and distinguish an unopened stream from an unanswered query. Otherwise retain the send condition and investigate delivery after opening.

## Evidence plan

Use the actual Swift reader and Foundation memory streams on macOS. Deliver synthetic callbacks in both orders, including repeated output readiness and a missing input open. Count bytes accepted before both open events, after both and at retry eligibility. Require zero early bytes, exactly one first request when ready and no retry during incomplete setup. Check the same schedules against the revised reader. Stop after these finite cases or a build failure. No live device, proprietary app, traffic recording or external code in the harness. Simulated schedules establish possible app behavior only.

## Public evidence

| Evidence | Implication for Sonique | Limit |
| --- | --- | --- |
| Sony describes [My Device](https://helpguide.sony.net/mdr/2999/v1/en/contents/F002_Using_the_Sound_Connect_app.html), [listening modes](https://helpguide.sony.net/mdr/2999/v1/en/contents/F067_Switching_the_sound_according_to_the_content_being_played_or_the_usage_situation.html) and [single-unit use](https://helpguide.sony.net/mdr/2999/v1/en/contents/F011_Using_only_one_headset_unit.html). | Compare whether the current mode is accessible while right-only audio works. Exclude calls. | These user-facing guides do not specify the order of messages on iOS. |
| Sony's [app detection guidance](https://www.sony.co.uk/electronics/support/articles/00262840) includes closing and reopening Sound Connect. [Apple](https://developer.apple.com/documentation/externalaccessory/easession/init%28accessory%3Aforprotocol%3A%29) limits a given accessory and protocol pair to one session at a time. | Keep the other client closed during comparison. | This does not establish competition with a Mac or an existing session during earlier failures. |
| [SonyHeadphonesClient iOS transport](https://github.com/mos9527/SonyHeadphonesClient/blob/6d6296ad48e02d58a9d1eb65a6f546a3a8069824/libmdr-bt/src/iOS/ConnectionIOS.mm#L225-L255) requires both open notifications before [allowing send](https://github.com/mos9527/SonyHeadphonesClient/blob/6d6296ad48e02d58a9d1eb65a6f546a3a8069824/libmdr-bt/src/iOS/ConnectionIOS.mm#L378-L401). | Test the ordering in our reader. | Independent implementation. No evidence Sony uses this gate. |
| A [Clip initialization report](https://github.com/mos9527/SonyHeadphonesClient/issues/62) describes an unsolicited notification changing a client's transmit sequence. | Test notifications before and after the version reply. Keep transmit numbering independent and reuse the initial sequence on retry. | This mechanism requires incoming traffic. It does not explain zero bytes read on its own. |
| [XM6 Control](https://github.com/PDWYX/xm6-connect-oldios) describes External Accessory on a different headset and iOS version. | Supports investigating the transport. | Its commands and installation method are outside scope. |

The user reported another failure to connect in Sound Connect during the requested comparison. No exact elapsed time or internal failure stage was observed. This is one qualitative observation. It cannot establish a shared cause or a reliability ranking.

Only public documentation, community reports and open-source behavior informed the implementation. No Sony binary inspection, traffic capture, private interface, third-party source import or redistribution. The development result confers no [manufacturer authorization](https://developer.apple.com/documentation/externalaccessory/) for distribution.

## Findings and evidence

**Supported in simulation.** On macOS, the build 5 reader at 012d00b issued the 11-byte request on the first simulated event in all six schedules. In the three schedules missing at least one open notification, the retry brought the total to 22 bytes. The in-memory output was writable throughout. This tests notification ordering independently of physical delivery.

The revised reader emitted zero early bytes across all six schedules. Input first, output first and repeated writable events followed by input open each produced one initial request after both opens. A simulated timer three seconds later allowed one retry. Output only, repeated input only and writable events alone all stayed at zero bytes through the timer. The external harness was retained outside Git.

Both orders failed the new regression on build 5 and passed on build 6. Further tests cover late callbacks after close, pending input at timeout and notifications around the version reply. Neither the successful standalone probe nor the older integrated builds measured the two open callbacks. The cause on hardware remains unresolved.

## Separate authorized hardware comparison

After the user closed Sound Connect, one right-only launch of Debug 0.1 (6) with the Mac disconnected matched the current audio route and opened one session. Both stream open events preceded the version GET. The output accepted both the original and its single retry. At 10,070 ms there were zero bytes read, no pending input indicated and zero complete mode reads. This includes timer scheduling past the 10-second cutoff. Only a duration and outcome were collected. Build 6 remained installed.

**Refuted as a sufficient fix for this trial.** Waiting for both open events prevents premature submission. It did not restore readback here. The result cannot distinguish failure to deliver a request from a missing device response or an iOS delivery problem. [Sony's 2.0.3 notes](https://service.sony.com.cn/download/firm/00003214.html) give no specific fix for this failure.

Under the [Q-003 clarification](../decisions.md), proceed with independent recovery checks. The following comparison is optional and can be deferred indefinitely.

If a naturally successful Sound Connect session is available, compare a manual Sonique read on the same audio connection after closing the other app. Keep the order and wearing condition explicit. If only Sony succeeds, prioritize client differences. If both succeed, investigate what changed between working and silent sessions. Avoid cycling Bluetooth, forcing reconnections or collecting private traffic.

## Follow-up on service discovery after removal from the case

[Sony's Clip power guide](https://helpguide.sony.net/mdr/2999/v1/en/contents/F019_Turning_on_the_headset.html) and [single-unit instructions](https://helpguide.sony.net/mdr/2999/v1/en/contents/F011_Using_only_one_headset_unit.html) describe independent startup and adding the second unit. The right-first workaround in [Sony's troubleshooting article](https://www.sony.co.uk/electronics/support/articles/00262840) is specific to WF-1000XM5. Searches for WF-LC900, LinkBuds Clip and the iOS protocol found no verified Clip pickup order or general fix for silent sessions.

- [Lauscher](https://github.com/Wunderfitz/harbour-lauscher) targets Clip on Sailfish OS. Its [controller](https://github.com/Wunderfitz/harbour-lauscher/blob/f352b1bdc41f34e01d11e1ad12c7b06a02517027/app/src/MdrController.cpp#L325-L385) allows time for BlueZ services to appear after connection and limits retries. Its timing does not establish an iOS requirement. The author also reported the sequence issue above.
- [Multipoint Switcher](https://github.com/pkhr/multipoint-switcher/blob/44b5398762c756a053eff6f9ee1819371c9ac48e/iOS/App/AccessoryTransport.swift) checks both iPhone streams before sending. Its [session management](https://github.com/pkhr/multipoint-switcher/blob/44b5398762c756a053eff6f9ee1819371c9ac48e/iOS/App/HeadphoneStore.swift) separates accessory access from audio. Neither proves Clip reliability. Sonique already handles both opens and keeps query sequence independent of notifications.

In [memory-stream tests](../../Tests/PhoneSessionTests.swift), build 7 opened on the first late sighting and stopped when the service disappeared. Build 8 waits one existing polling interval and checks again. All three new cases failed before the change and passed afterward. A transient gap restarts confirmation, a different connection fails and a late appearance cannot extend the deadline. The 200 ms value is a local scheduling choice. This cannot recover a permanently missing service or explain silence after a successful open. No hardware evidence yet for this timing change.
