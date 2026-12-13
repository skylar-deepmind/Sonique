---
id: EXP-003
task: T-006
title: "Read Clip mode through an iPhone accessory session"
type: experiment
status: partial
created: "2026-12-13"
updated: "2026-12-13"
owner: "Sonique"
related: [Q-003, ADR-001, EXP-002]
---

# Read Clip mode through an iPhone accessory session

## Context and scope

Bluetooth audio can work while an app cannot read the headset. [EXP-002](2026-12-13-T-006-iphone-services.md) tested BLE, not Apple's [External Accessory](https://developer.apple.com/documentation/externalaccessory) framework. A [different headset on an older iPhone](https://github.com/PDWYX/xm6-connect-oldios) used an accessory session for MDR V2. Its [protocol declaration](https://github.com/PDWYX/xm6-connect-oldios/blob/main/project.yml) suggests a candidate, not proof of Clip compatibility or permission to distribute an integration. Manufacturers control app access.

## Decision to resolve

Can an ordinarily signed iPhone build obtain a complete [Clip reading](../decisions/2026-12-13-T-001-routing.md) with only the right unit active? A successful read supports developing a read-only transport. Otherwise retain previews, identify the last verified step and investigate that step rather than assuming Bluetooth dropped. Do not try unrelated protocols.

## Evidence plan

- With installation approval, temporarily replace the development build and restore it after the trial. Start with the right earbud alone, left in the case, and Clip already selected for audio. No gesture, pairing, route or settings changes. Compare with both earbuds when available.
- Allow one foreground attempt of up to 10 seconds. Check for one current Clip output and one matching connected accessory offering the exact candidate protocol. Apple notes that [protocols may appear after authentication](https://developer.apple.com/documentation/externalaccessory/eaaccessory/protocolstrings). Wait within the same deadline. Do not open an ambiguous session or displace another app.
- Use only GET requests and transport acknowledgements. Require MDR version, model, firmware, capabilities and three consistent mode flags. Stop on route loss, backgrounding, invalid replies, stream failure or timeout. Keep only categorical results and elapsed times. Do not record identifiers or packets.
- One valid snapshot establishes feasibility, not accuracy across all modes or an advantage over Sound Connect. Verify the returned mode independently and repeat under [A9](../project-prompt.md#acceptance-criteria) before claiming reliability.

## Findings and evidence

The isolated probe stopped without a session when no Clip was routed in iOS 18.6 Simulator. The signed device build contained the read-only query and no Mac change transaction.

### First authorized launch

Inconclusive for mode reads. In one physical iPhone launch, the probe recognized Clip audio after 28 ms. It found exactly one connected accessory advertising the candidate protocol, but neither its name nor its model number matched LinkBuds Clip or WF-LC900. The probe stopped at 50 ms, before opening a session or sending a query. The later console timeout was not a headset timeout. The wearing condition was not independently established.

The original signed Sonique 0.1 build was reinstalled and verified in the phone's app inventory. No settings, audio route or pairing changes were requested. Protocol visibility alone does not identify the accessory or prove that the app can open the session.

### Follow-up

[Sony's Clip guide](https://helpguide.sony.net/mdr/2999/v1/en/index.html) also lists model YY2999. The first probe did not test that alias or retain raw device fields. A revised isolated build checks the exact alias, rejects partial matches and reports only match categories. Eleven synthetic checks passed.

### Second authorized launch · Both earbuds

Supported for a two-ear read. The user confirmed both earbuds were in use. In one attempt on a physical iPhone, the revised probe matched the current Clip audio route at 11 ms, identified one eligible accessory by model YY2999 at 21 ms and created a session at 25 ms. The accessory name alone did not match. Times are relative to the start of the foreground check, not app launch.

The first valid reply arrived at 955 ms. All seven checks passed: protocol version, Clip model, firmware, capabilities and three effect flags. The complete snapshot indicated **标准** (Standard) at 1.279 seconds. Only queries and acknowledgements were sent. The console attachment timed out after the completed read. The original signed Sonique 0.1 build was reinstalled and verified.

This establishes feasibility for one development build, not independent confirmation of the current setting, reliable recognition, right-only operation or switching.

### Third and fourth authorized launches · Right earbud only

The user confirmed right-only use for both trials. The first used the same probe as the two-ear baseline. The second added stream and query progress markers, not new commands. Both retained the same eligibility checks and 10-second deadline. Elapsed time includes the final deadline check.

| Attempt | Current Clip audio | Eligible accessory | Session created | Validated replies | Outcome |
| --- | --- | --- | --- | --- | --- |
| Right only, first | 14 ms | YY2999 at 23 ms | 26 ms | 0 | Read timeout at 10.14 s |
| Right only, diagnostic | 13 ms | None observed | No | 0 | Discovery timeout at 10.09 s |

The first attempt did not establish whether the stream accepted the initial query or any bytes arrived. The second never reached the stream diagnostics: no connected accessory offering the required protocol became visible. Neither attempt reported route loss. Both timeouts occurred in the probe before console detachment. The signed Sonique 0.1 app was restored and verified after each test. No settings, pairing or audio route changes were requested.

Inconclusive for right-only support. [Sony's single-unit guide](https://helpguide.sony.net/mdr/2999/v1/en/contents/F011_Using_only_one_headset_unit.html) describes audio and tap behavior, not protocol availability. Two failures at different stages do not isolate the wearing condition or explain Sound Connect behavior. Never substitute the earlier Standard result for an unavailable read.

### Fifth authorized launch · Left earbud only

The user confirmed left-only use. The same signed diagnostic build used for the second right-only attempt matched Clip audio at 16 ms. No connected accessory offering the required protocol appeared before the discovery timeout at 10.13 seconds. No session opened and no mode query was sent. The later console timeout was separate. The original Sonique 0.1 installation was restored and verified. No settings, pairing or audio route changes were requested.

Both single-ear attempts with this build stopped at discovery. That does not establish a left-side advantage or a requirement to wear both earbuds. The earlier successful two-ear read used the build without stream diagnostics.

### Sixth authorized launch · Both earbuds, diagnostic build

The user confirmed both earbuds were in use. The same signed diagnostic build used for the right-only retry and left-only trial matched Clip audio at 14 ms. Discovery timed out at 10.05 seconds. No eligible accessory appeared, no session opened and no mode query was sent. The later console timeout was separate. The original signed Sonique 0.1 installation was restored and verified. No settings, pairing or audio route changes were requested.

All three launches of this build detected Clip audio and stopped at the same discovery step. This two-ear control did not reproduce the earlier successful read. Wearing one earbud is not necessary for this failure. The observations do not establish a left/right difference, a build regression or the cause of Sound Connect failures.

### Next investigation

The protocol declared in the signed probe matches the discovery filter. The filter combines connection and protocol availability, so the timeout cannot distinguish an absent accessory from one not offering the expected protocol. The stream diagnostics run too late to explain this failure.

Retain the probe outside Git. Before repeating physical trials, distinguish these discovery outcomes using only categorical observations, without logging accessory names, identifiers or protocol lists. With separate approval, compare launches and foreground returns in one installation with a stable Clip audio route. Keep identity checks and the read-only boundary unchanged.
