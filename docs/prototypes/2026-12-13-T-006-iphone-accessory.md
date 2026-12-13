---
id: EXP-003
task: T-006
title: "Read Clip mode through an iPhone accessory session"
type: experiment
status: inconclusive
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

[Sony's Clip guide](https://helpguide.sony.net/mdr/2999/v1/en/index.html) also lists model YY2999. The first probe did not test that alias or retain raw device fields. A revised isolated build checks the exact alias, rejects partial matches and reports only match categories. Eleven synthetic checks passed. This is a hypothesis, not an observed model value. The external workspace is retained for an independently authorized follow-up. Keep iPhone mode tiles in preview.
