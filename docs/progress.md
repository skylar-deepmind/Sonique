# Progress and handoff

See the [task workflow](task-workflow.md) and [documentation index](README.md).

## Current stage

[A1–A5](project-prompt.md) are complete. Assess [A6](decisions/2026-12-13-T-001-routing.md) with a read-only Clip session.

## T-002 Prepare the public repository

- Status **Completed**
- 2026-12-13 · Recorded provisional acceptance of the light purple grid, GPL-3.0 and privacy requirements in [decisions](decisions.md). Created the public GitHub repository. Kept pre-public development history private and prepared an independent public baseline. Added ignores, history checks and a local publication workflow.

- Verified `./scripts/check`, staged links and whitespace. Local history check rejected private metadata in the original commits. Synthetic cases covered contact details, home paths, team IDs, Bluetooth addresses, signing files and traces. Gitleaks 8.30.1 flagged a randomized test token. Simple low-entropy placeholders may evade scanning, so manual review remains required.

## T-001 Start Sonique

- Status **Completed**
- 2026-12-13 · Built the SwiftUI starter with Core Audio and AVAudioSession readers, manual refresh and a four-choice interaction preview. See the [design](design/2026-12-13-T-001-clip.md) and [architecture](decisions/2026-12-13-T-001-routing.md).
- Starter 0.1 · Seven tests passed on macOS with Xcode 26.3, Swift 6.2.4 and XcodeGen 2.49.0. Verified Mac detection against system output and exercised all four preview buttons. Inspected the missing-route state and large type in iOS 18.6 Simulator. See [verification](task-workflow.md).
- No physical iPhone or controlled reconnect test. Hardware mode changes and comparison with Sound Connect remain unverified.
