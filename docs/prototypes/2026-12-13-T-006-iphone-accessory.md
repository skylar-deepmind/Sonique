---
id: EXP-003
task: T-006
title: "Read Clip mode through an iPhone accessory session"
type: experiment
status: proposed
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

Not measured on hardware. The isolated probe built for iPhone without signing and stopped without a session when no Clip was routed in iOS 18.6 Simulator. The device build contained the read-only query and no Mac change transaction. The private workspace is retained outside Git for the pending trial. No phone installation or physical changes were made.
