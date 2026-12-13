---
id: EXP-002
task: T-006
title: "Clip service discovery on a physical iPhone"
type: experiment
status: inconclusive
created: "2026-12-13"
updated: "2026-12-13"
owner: "Sonique"
related: [ADR-001, EXP-001]
---

# Clip service discovery on a physical iPhone

## Context and scope

[ADR-001](../decisions/2026-12-13-T-001-routing.md) separates route observations from a verified control transport. Test Core Bluetooth independently of the Mac reader while Clip is the iPhone audio output.

## Decision to resolve

Only pursue mode queries over an identified, supported channel. Otherwise preserve preview-only mode controls and evaluate standard, read-only device information.

## Evidence plan

Check for an existing connection, then limit foreground discovery to 12 seconds. Use one matching Clip, stop if ambiguous, enumerate capabilities without sending commands and compare with the [community BLE service reference](https://github.com/Wunderfitz/SonyHeadphonesClient/blob/mdr-v2-session-correctness-and-listening-modes/libmdr/include/mdr-c/Base.h). Check battery and firmware using [standard Bluetooth characteristics](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/Assigned_Numbers/out/en/index-en.html). No mode writes or audio route changes.

## Findings and evidence

Supported for device information, inconclusive for mode control. The current audio output matched. A connected-peripherals lookup alone missed the Clip. Foreground discovery found it. The expected candidate service was absent among ten services. Some other services support writes and notifications, which does not establish their purpose. No proprietary command was sent. Standard battery and firmware reads succeeded. The model field was not a reliable marketing-name match.

Keep mode switching off on iPhone until a verified protocol is available. Recheck on other firmware and after transport documentation changes. Retain only findings in the repository. Removed the isolated workspace after verification and replaced the temporary app with the signed SoniquePhone development build. See [progress](../progress.md).
