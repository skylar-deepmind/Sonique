# Sonique

Sonique is an independent SwiftUI companion for Sony LinkBuds Clip (WF-LC900) and WH-1000XM5. It checks audio outputs locally. Clip has four headset modes. On Mac, WH-1000XM5 has one experimental software effect.

| Platform | Available now |
| --- | --- |
| macOS 14+ | Request a paired Clip connection and select a Mac output. Read and change modes on a verified Clip running firmware 2.0.3. Simulate background music on WH-1000XM5 from macOS 14.2. |
| iOS 17+ | Show the current session output and offer the system picker or a configured shortcut. Read battery and firmware. Local Debug builds include experimental mode switching on Clip 2.0.3. Release keeps preview tiles. |

## Use on Mac

### WH-1000XM5 background music

Choose the Bluetooth **WH-1000XM5** as the Mac output and start playing music. Open the menu bar waveform and turn on **背景音**. Allow system audio access when macOS asks. The hourglass means Sonique is waiting for sound. If the switch returns to off, check the permission and retry while music plays.

Click the sliders beside **背景音**. **自然** keeps the stereo recording and adds quiet reflections. Start with **空间感** at zero for the original at your chosen level, then raise it to add space. This is the default for new users. Existing mode choices are retained.

**咖啡馆**, **天花板** and **远景** use the room response for the entire signal. Move **距离** right for less direct sound, **明亮度** left for softer treble and **音量** left for more attenuation. Settings apply during playback. Each mode remembers its own values on this Mac. **重置** restores only the current mode. Editing while off never starts the effect.

Sonique uses a local stereo room response or generates one from two elevated rear speakers in the Mac headphone environment. See [room processing](docs/decisions/2026-12-13-T-001-routing.md#t-015--mac-background-music) for local file support. Perceived height and distance vary by listener. The effect applies to system sounds sent to that output, including other apps. It leaves the headset settings and system volume alone. Audio stays in memory and is never saved or uploaded. Turn it off to restore normal playback. Changing the default output or quitting stops the effect. Returning to XM5 leaves it off.

This experimental path requires a single matching stereo Bluetooth output at 44.1 or 48 kHz. A renamed headset, a call profile or a protected source may prevent processing. Changing the effect may briefly interrupt sound. See [the trial and limits](docs/progress.md#t-015-background-music-on-wh-1000xm5).

### LinkBuds Clip

1. Pair Clip in macOS Bluetooth settings once. Launch Sonique and click the waveform in the menu bar. If prompted, use **检查蓝牙** to allow access. Choose **连接 Clip** when disconnected.
2. Check **声音输出**. If Clip appears but is not current, choose **切到 Clip**. Expand the output row to select speakers or another available device. This changes the Mac default media output and can move playing audio. Apps with their own output settings may differ.
3. With Clip current, choose **读取耳机音效** if needed. Allow Bluetooth access when prompted.
4. Choose **标准** (Standard), **背景音** (Background Music), **人声增强** (Voice Boost) or **漏音抑制** (Sound Leakage Reduction). A selection appears after the headset confirms its settings. Sonique preserves the background distance.
5. Click the refresh arrow to check the output and read the current Clip again.

A renamed device can be missed. Only the tested firmware and complete capability set allow changes. If a switch times out, the headset may already have changed. Read again before choosing another mode. In [one two-ear trial](docs/progress.md#t-011-quick-access-on-mac), a single menu bar connection request brought Clip back from iPhone and macOS selected it as default. Switching to built-in speakers and back also worked while Bluetooth stayed connected. If Bluetooth connects without an audio output, use macOS Bluetooth settings to connect Clip. Use Sound settings if the default does not change. Sonique never pairs, disconnects another host or automatically requests a connection or output switch. The OS and headphones can still make their own routing choices.

### Menu bar

Sonique runs in the menu bar without a main window or Dock icon. Click outside to dismiss the panel or use **退出 Sonique** to quit. After Bluetooth authorization, a Clip returning as the default output triggers a fresh read. A transient read may retry once. Mode changes are never retried automatically.

## Use on iPhone

For one-tap requests in build 18, pair and connect Clip to iPhone first. Tap **设置一键连接**. Create a shortcut named **Sonique Clip** with just **Change Playback Destination** (更改播放位置) set to LinkBuds Clip. Return and tap **已设置，启用一键连接**. Check the action before enabling it. Sonique runs the shortcut by name and cannot inspect its contents. Use the sliders button to review or disable the integration.

When listening elsewhere, tap **连接 Clip** once. Shortcuts may open briefly. Check **当前输出** on return. If the output stays unchanged, try the purple output icon or tap Clip in Settings → Bluetooth. The request can interrupt playback. Launching or refreshing Sonique never requests a transfer.

The listener [confirmed two consecutive transfers from Mac](docs/progress.md#t-013-request-clip-from-sonique-on-iphone) with mode readback on build 18. A separate read failed on that build.

iOS controls the list. Sonique cannot take over a named headset directly or verify the output of every other app. In a [physical build 13 trial](docs/progress.md#t-012-choose-the-iphone-output), the picker opened without listing Clip while it was connected to Mac. After connection in Settings, Sonique showed Clip as the current output but received no data on its first mode read.

With Clip as the only current output, tap **读取电量和固件** and allow Bluetooth access. Tap the result to refresh it. A snapshot shows available values only. The percentage is the single level reported by the earphones, without a breakdown by ear or case. A foreground Bluetooth check is limited to 12 seconds after permission. No serial number is requested. With several nearby devices of the same name, the association may be ambiguous.

In local Debug builds, tap **读取耳机音效** while Clip is the current output. Allow up to 10 seconds. After a verified read on firmware 2.0.3, tap a different tile under **耳机音效** to change the headset. Other firmware stays read-only. Release retains the local **音效预览**.

After a successful read or change, Sonique can reuse the same session for up to 60 seconds in the foreground. It sends no periodic queries. A tap rechecks the previous settings on the same accessory, preserves the background distance and verifies the result before showing a checkmark. A change has its own 10-second limit and never retries automatically. If the app reports that no command was sent, the change did not start. Otherwise the headset may already have changed. Tap **重新读取音效** before choosing again. Leaving the foreground or changing outputs releases the session and clears the selection.

If audio works but the mode is unavailable, tap **重新读取音效**. If it stays unavailable and you can use just one device, try turning off **Connect to two devices simultaneously** in Sound Connect. Disconnecting the Mac alone leaves that setting unchanged. In a [two-ear Debug comparison](docs/prototypes/2026-12-13-T-009-two-ear-response.md), both changes and subsequent refreshes succeeded with multipoint off. The comparison also included a left-ear tap prompt before reading. The cause of earlier failures remains open. Sonique does not change the multipoint setting.

Right-only support is experimental. In [one build 7 test](docs/progress.md#t-006-check-whether-clip-exposes-an-iphone-compatible-service) with the Mac disconnected, the app read Standard on its first session in 1.843 seconds. This was a mode-first launch. Repeatability and recovery on hardware remain unverified.

If the mode service appears after the read starts, iPhone Debug build 8 checks for the same connection again at least 200 ms later. A service present at the first check can open immediately. This timing change has only been tested in simulation.

Sonique waits for both communication streams to open. During a read only, three seconds of silence after the first query can trigger one fresh app session on the same Clip within the original 10 seconds. Debug build 11 tries the alternate sequence number on that new session's first query. This experimental recovery leaves Bluetooth pairing and the audio route alone. Any incoming data prevents another session. A count such as **已核对 3/7 项** reports progress through the checks. **上次读取的音效** and its selected tile show the last verified mode.

Starting with iPhone Debug 0.1 (14), a mode read prints one local timing summary to the attached development console. No launch flag is required. Values are milliseconds since the read began. The summary distinguishes accessory discovery, stream setup, first submission, first incoming data, the last recovery check, any replacement and verified completion. It contains no device identifiers or packet data. See [timing interpretation](docs/decisions/2026-12-13-T-001-routing.md#t-012--iphone-read-timing).

Debug 15 differentiates a query that did not finish sending from a query awaiting a complete reply. After some checks pass, a read may finish sending queued bytes within its original deadline when space returns. It never restarts a partially completed sequence. If the app stops at 4/7, the version, model, firmware and capabilities passed but the background setting is still unknown. The tiles stay disabled until all seven checks pass on supported firmware. In [ordinary two-ear trials](docs/progress.md#t-012-choose-the-iphone-output), build 14 reached 4/7 and build 15 initially received no data even after reopening the session. On build 15 the listener later reported a successful read after returning the earbuds to the case, then a timeout waiting for the fifth reply after switching to Mac and back. The cause remains unknown.

Debug 16 sends each read-only query and acknowledgement in separate stream writes. If a later query times out after submission, the message distinguishes silence, a communication acknowledgement, other messages, incomplete data and unread input. For example, **第 5 项超时，只收到通信确认** means the app still lacks the background setting. The original ten-second limit and change safeguards remain in place. One ordinary first read on iPhone passed all seven checks in 1.19 seconds. After switching to Mac and back, the phone received other messages but did not verify the version. Handoffs remain unreliable. See [read diagnostics](docs/decisions/2026-12-13-T-001-routing.md#build-16--separate-read-frames-and-classify-input-after-submission).

Debug 17 distinguishes input seen only before the version query finished sending from a communication acknowledgement accompanied by other messages. A reply that began before the corresponding request finished sending cannot confirm a check or advance a change. This protection has been tested locally. See [request boundaries](docs/decisions/2026-12-13-T-001-routing.md#build-17--input-at-the-request-boundary).

For a local Debug comparison, the launch argument `-SoniqueReadModeOnce` requests one mode read at first activation with Clip already selected. It skips automatic battery and firmware reads for that launch and prints the outcome without identifiers. Returning to the foreground never repeats the request. Launch normally to restore automatic information reads and manual mode reads.

## Run locally

Use macOS with Xcode, an iOS Simulator SDK, XcodeGen and Python 3.9+. The verified setup is recorded in [progress](docs/progress.md).

```sh
./scripts/check
open .build/xcode/Build/Products/Debug/Sonique.app
```

Open the generated Sonique.xcodeproj in Xcode and run SoniquePhone on an iPhone simulator or SoniqueMac on My Mac. The source of truth is [project.yml](project.yml). Regenerate with `xcodegen generate` after adding files. Physical iPhone deployment requires a local signing team. The app does not need an account or internet access.

## Verify

The check script runs Swift formatting checks, tests, native builds and staged documentation validation. Run `swift test` alone for the logic tests, read-only Mac inventory and sample layouts under `.build/previews/`. The rendered previews use simulated data. Compare the Mac status to System Settings → Sound. The four Mac controls become live after a supported read.

With a single paired and connected Clip, run `SONIQUE_LIVE_READ=1 swift test --filter readConnectedClip` for an optional read-only device check. The Mac reader uses IOBluetooth and a small MDR V2 implementation informed by [community protocol research](https://github.com/mos9527/SonyHeadphonesClient/issues/62).

See the [acceptance scenarios](docs/project-prompt.md), [implementation boundary](docs/decisions/2026-12-13-T-001-routing.md) and [documentation index](docs/README.md).

## Privacy and contributions

Sonique works locally. Please omit hardware addresses, serial numbers, diagnostic captures, personal paths and account information from issues, screenshots and commits. See the [public repository checks](docs/task-workflow.md#public-repository-checks) before contributing.

## License

Copyright (C) 2026 Sonique contributors. Sonique is free software under the [GNU General Public License, version 3 only](LICENSE) (GPL-3.0-only), without warranty.

This is an independent project with no affiliation with or endorsement by Sony.
