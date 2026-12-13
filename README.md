# Sonique

A native macOS and iPhone starter for Sony LinkBuds Clip (WF-LC900). Check whether the system sees Clip and try a single-screen layout for 标准, 背景音, 人声增强 and 漏音抑制.

**The four controls demonstrate selection only.** They do not change audio, save a preference or read the earbud mode. On macOS the app checks live Bluetooth output devices and marks the current default. Choose **读取耳机音效** to request Bluetooth access and read a snapshot directly from a connected Clip. The result is independent of the preview. Click the last reading to sample again. On iPhone it checks the current audio session route only. A renamed Clip may be missed. Refresh after changing the system output.

## Run locally

Use macOS with Xcode, an iOS Simulator SDK, XcodeGen and Python 3.9+. The verified setup is recorded in [progress](docs/progress.md).

```sh
./scripts/check
open .build/xcode/Build/Products/Debug/Sonique.app
```

Open the generated Sonique.xcodeproj in Xcode and run SoniquePhone on an iPhone simulator or SoniqueMac on My Mac. The source of truth is [project.yml](project.yml). Regenerate with `xcodegen generate` after adding files. Physical iPhone deployment requires a local signing team. The app does not need an account or internet access.

## Verify

The check script runs Swift formatting checks, tests, native builds and staged documentation validation. Run `swift test` alone for the logic tests, read-only Mac inventory and three sample images under `.build/previews/`. The rendered previews use simulated data. Compare the Mac status to System Settings → Sound, then try each preview button. No audio should change.

With a single paired and connected Clip, run `SONIQUE_LIVE_READ=1 swift test --filter readConnectedClip` for an optional read-only device check. The Mac reader uses IOBluetooth and a small MDR V2 implementation informed by [community protocol research](https://github.com/mos9527/SonyHeadphonesClient/issues/62).

See the [acceptance scenarios](docs/project-prompt.md), [implementation boundary](docs/decisions/2026-12-13-T-001-routing.md) and [documentation index](docs/README.md).

## Privacy and contributions

Sonique works locally. Please omit hardware addresses, serial numbers, diagnostic captures, personal paths and account information from issues, screenshots and commits. See the [public repository checks](docs/task-workflow.md#public-repository-checks) before contributing.

## License

Copyright (C) 2026 Sonique contributors. Sonique is free software under the [GNU General Public License, version 3 only](LICENSE) (GPL-3.0-only), without warranty.

This is an independent project with no affiliation with or endorsement by Sony.
