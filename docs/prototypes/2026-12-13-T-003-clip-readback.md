---
id: EXP-001
task: T-003
title: "Read-only Clip service verification on macOS"
type: experiment
status: supported
created: "2026-12-13"
updated: "2026-12-13"
owner: "Sonique"
related: [ADR-001, Q-002]
---

# Read-only Clip service verification on macOS

## Context and scope

[ADR-001](../decisions/2026-12-13-T-001-routing.md) requires a device response independent of the output route. This checks only the read side of [A6](../project-prompt.md).

## Decision to resolve

Use a native Mac service reader if one unambiguous connected Clip reports its identity, firmware, listening capabilities and mode. Otherwise leave recognition at the audio layer and investigate the missing step.

## Evidence plan

Use a single previously paired and connected Clip. Require the expected service, a fresh model response and a complete, consistent set of listening parameters. Compare the protocol interpretation with [community documentation](https://github.com/Wunderfitz/SonyHeadphonesClient/blob/mdr-v2-session-correctness-and-listening-modes/docs/device-support/WF-LC900.md). Bound the read to 18 seconds overall and two seconds per reply. Stop on ambiguity, missing service, timeout or invalid data. No pairing, mode changes, metadata requests for other devices or persistent identifiers.

## Findings and evidence

Supported on one physical Clip with the documented 2.0.3 feature set. The Mac reported a matching cached RFCOMM service. A separate session confirmed the model, firmware and listening functions. The three alternative modes returned inactive, consistent with Standard. The background distance field was present. The channel closed after reading. No raw packets, identifiers or probe code are included. The isolated workspace remains outside Git.

This establishes one successful read, with no claims about reconnect reliability, switching, other firmware, iPhone support or App Sandbox behavior. Recheck on new firmware or inconsistent replies. See [progress](../progress.md).
