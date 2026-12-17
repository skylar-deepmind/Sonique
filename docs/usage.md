# Using Sonique

Sonique is an independent SwiftUI companion for LinkBuds Clip (WF-LC900) and WH-1000XM5. It uses the current system output and the headphones’ built-in modes. Processing stays local. Sonique does not capture or modify the audio stream.

| Platform | Controls |
| --- | --- |
| macOS 14+ | Connect a paired headset, select an output, adjust system volume and mute where supported, then choose a verified mode. |
| iOS 17+ | Choose an output, request either headset with a shortcut and adjust system volume. Clip also supports battery and firmware reads. Local Debug builds include experimental Clip modes. |

## Use on Mac

1. Open the waveform in the Mac menu bar. Pair each headset in Bluetooth settings first. Click the Clip or XM5 icon to request that output. Allow Bluetooth access if prompted and click again if needed. The icon pulses while connecting. A short blue line marks the current headset.
2. Click the other headset to switch. Click the active headset to disconnect it from this Mac. Playback can move to speakers. Sonique tries to restore the previous ordinary output if it is still available. A switch can leave the other headset connected.
3. Open the menu on the right (ellipsis or current output icon) to choose speakers, wired headphones, displays and other outputs. Use the same menu to refresh or quit. Apps that manage their own output may differ.
4. Drag the slider to change the current system volume. Hover for the percentage. The speaker button toggles mute where available. Changing outputs never copies the previous level.
5. Select a circle below the volume slider to change a headset mode. A blue fill marks a verified setting. An outline indicates a pending request. Hover over a circle for its name.
6. On Clip, click the musical cup to use Background Music at the current distance. Hold or drag the cup horizontally to see three waves in place of the slider. From left to right they represent 我的房间 (My Room), 客厅 (Living Room) and 咖啡厅 (Café). Release to request the highlighted setting. Move vertically more than 65 points to cancel. With the cup focused, use the left and right arrows to step between distances.

| Headset | Modes | Verification |
| --- | --- | --- |
| LinkBuds Clip | 标准 (Standard), 背景音 (Background Music), 人声增强 (Voice Boost), 漏音抑制 (Sound Leakage Reduction) | Mode changes verified on firmware 2.0.3. Distance changes tested with fixtures only. |
| WH-1000XM5 | 降噪 (Noise Cancellation), 环境声 (Ambient Sound), 均关闭 (both off) | [All three changes verified](progress.md#t-016-native-headphone-controls) on firmware 2.5.1. Keeps ambient level and voice focus. |

The firmware versions above identify physical tests. After a firmware update, refresh the menu. Sonique checks the protocol, model, advertised functions and current settings. Compatible revisions can change modes. A Clip that reports a valid mode without the write function stays read-only. Missing or inconsistent settings block changes.

A renamed headset or multiple matches can prevent control. Before writing, Sonique checks the device and compares a fresh reading with the previous one, including the firmware revision. It confirms a change only after reading back the requested settings. After a timeout or a change on another host, read again before choosing another mode. If a headset becomes the current Mac output after a connection timeout, Sonique checks the Bluetooth link again and reads the mode once connected. Sonique never repeats a change automatically. If Bluetooth connects without an audio output, check Bluetooth and Sound in System Settings. Sonique does not pair devices, disconnect another host or automatically request a transfer. The OS and headphones can make their own routing choices.

With the default Clip controls, [double-tap the left earbud](https://helpguide.sony.net/mdr/2999/v1/en/contents/F067_Switching_the_sound_according_to_the_content_being_played_or_the_usage_situation.html) to cycle through Standard, Voice Boost and Sound Leakage Reduction. Firmware 2.0.3 offers [no preset to substitute Background Music](prototypes/2026-12-15-T-016-clip-taps.md). Select it on Mac while Clip is the current output. Sonique does not copy mode settings between devices.

## Use on iPhone

Use the output icon in **当前输出** to open the system picker. If the headset is absent, use Settings → Bluetooth. Adjust the current output with the system volume slider on a physical iPhone. [Apple’s volume control](https://developer.apple.com/documentation/mediaplayer/mpvolumeview) cannot change volume in Simulator.

For one-tap requests, connect each headset once in Settings and tap **设置连接** in its row. Create a shortcut containing only **Change Playback Destination** (更改播放位置). Choose that headset. Use **Sonique Clip** for LinkBuds Clip and **Sonique XM5** for WH-1000XM5. Existing Clip setup carries over. Check the action before tapping **已设置，启用一键连接**. Sonique runs shortcuts by name and cannot inspect their contents. Use the ellipsis beside each headset to review or disable its integration.

Tap **连接** beside the desired headset. Shortcuts may open briefly. Check **当前输出** on return. Cancelling or returning from Shortcuts alone cannot confirm a transfer. Playback can move when the request succeeds. Opening or refreshing Sonique never requests a transfer.

On [Debug 19](progress.md#t-016-native-headphone-controls), both shortcuts moved the requested headset from Mac to iPhone. A successful Clip transfer can still be followed by a failed mode read. The [earlier Clip trials](progress.md#t-013-request-clip-from-sonique-on-iphone) also had mixed read results.

iOS controls the list. Sonique cannot take over a named headset directly or verify the output of every other app. In a [physical build 13 trial](progress.md#t-012-choose-the-iphone-output), the picker opened without listing Clip while it was connected to Mac. After connection in Settings, Sonique showed Clip as the current output but received no data on its first mode read.

With Clip as the only current output, tap **读取电量和固件** and allow Bluetooth access. Tap the result to refresh it. The generic Bluetooth check takes up to 12 seconds after permission. It omits conflicting percentages and [unreliable zero readings](prototypes/2026-12-15-T-016-clip-battery.md). You may see only the firmware. No serial number is requested. With several nearby devices of the same name, the association may be ambiguous.

In local Debug builds, tapping the details or reading the mode also requests left and right battery levels after a complete mode read if Clip advertises that function. These readings take precedence, including a confirmed zero. There is no case reading. A connection alone cannot confirm either ear's charge.

In local Debug builds, tap **读取耳机音效** while Clip is the current output. Allow up to 10 seconds. After a verified read with the same Clip protocol and write checks as on Mac, tap a different mode to change the headset. Release omits the mode controls.

After a successful read or change, Sonique can reuse the same session for up to 60 seconds in the foreground. It sends no periodic queries. A tap rechecks the previous settings on the same accessory, preserves the background distance and verifies the result before showing a checkmark. A change has its own 10-second limit and never retries automatically. If the app reports that no command was sent, the change did not start. Otherwise the headset may already have changed. Tap **重新读取音效** before choosing again. Leaving the foreground or changing outputs releases the session and clears the selection.

If audio works but the mode is unavailable, tap **重新读取音效**. If it stays unavailable and you can use just one device, try turning off **Connect to two devices simultaneously** in Sound Connect. Disconnecting the Mac alone leaves that setting unchanged. In a [two-ear Debug comparison](prototypes/2026-12-13-T-009-two-ear-response.md), both changes and subsequent refreshes succeeded with multipoint off. The comparison also included a left-ear tap prompt before reading. The cause of earlier failures remains open. Sonique does not change the multipoint setting.

Right-only support is experimental. In [one build 7 test](progress.md#t-006-check-whether-clip-exposes-an-iphone-compatible-service) with the Mac disconnected, the app read Standard on its first session in 1.843 seconds. This was a mode-first launch. Repeatability and recovery on hardware remain unverified.

If the mode service appears after the read starts, iPhone Debug build 8 checks for the same connection again at least 200 ms later. A service present at the first check can open immediately. This timing change has only been tested in simulation.

Sonique waits for both communication streams to open. During a read only, three seconds of silence after the first query can trigger one fresh app session on the same Clip within the original 10 seconds. Debug build 11 tries the alternate sequence number on that new session's first query. This experimental recovery leaves Bluetooth pairing and the audio route alone. Any incoming data prevents another session. A count such as **已核对 3/7 项** reports progress through the checks. **上次读取的音效** and its selected row show the last verified mode.

Starting with iPhone Debug 0.1 (14), a mode read prints one local timing summary to the attached development console. No launch flag is required. Values are milliseconds since the read began. The summary distinguishes accessory discovery, stream setup, first submission, first incoming data, the last recovery check, any replacement and verified completion. It contains no device identifiers or packet data. See [timing interpretation](decisions/2026-12-13-T-001-routing.md#t-012--iphone-read-timing).

Debug 15 differentiates a query that did not finish sending from a query awaiting a complete reply. After some checks pass, a read may finish sending queued bytes within its original deadline when space returns. It never restarts a partially completed sequence. If the app stops at 4/7, the version, model, firmware and capabilities passed but the background setting is still unknown. Mode choices stay unavailable until all seven checks pass and Clip advertises mode writes. In [ordinary two-ear trials](progress.md#t-012-choose-the-iphone-output), build 14 reached 4/7 and build 15 initially received no data even after reopening the session. On build 15 the listener later reported a successful read after returning the earbuds to the case, then a timeout waiting for the fifth reply after switching to Mac and back. The cause remains unknown.

Debug 16 sends each read-only query and acknowledgement in separate stream writes. If a later query times out after submission, the message distinguishes silence, a communication acknowledgement, other messages, incomplete data and unread input. For example, **第 5 项超时，只收到通信确认** means the app still lacks the background setting. The original ten-second limit and change safeguards remain in place. One ordinary first read on iPhone passed all seven checks in 1.19 seconds. After switching to Mac and back, the phone received other messages but did not verify the version. Handoffs remain unreliable. See [read diagnostics](decisions/2026-12-13-T-001-routing.md#build-16--separate-read-frames-and-classify-input-after-submission).

Debug 17 distinguishes input seen only before the version query finished sending from a communication acknowledgement accompanied by other messages. A reply that began before the corresponding request finished sending cannot confirm a check or advance a change. This protection has been tested locally. See [request boundaries](decisions/2026-12-13-T-001-routing.md#build-17--input-at-the-request-boundary).

For a local Debug comparison, the launch argument `-SoniqueReadModeOnce` requests one mode read at first activation with Clip already selected. It skips automatic battery and firmware reads for that launch and prints the outcome without identifiers. Returning to the foreground never repeats the request. Launch normally to restore automatic information reads and manual mode reads.

## Run locally

Use macOS with Xcode, an iOS Simulator SDK, XcodeGen and Python 3.9+. The verified setup is recorded in [progress](progress.md).

```sh
./scripts/check
open .build/xcode/Build/Products/Debug/Sonique.app
```

Open the generated Sonique.xcodeproj in Xcode and run SoniquePhone on an iPhone simulator or SoniqueMac on My Mac. The source of truth is [project.yml](../project.yml). Regenerate with `xcodegen generate` after adding files. Physical iPhone deployment requires a local signing team. The app does not need an account or internet access.

## Verify

The check script runs Swift formatting checks, tests, native builds and staged documentation validation. Run `swift test` alone for the logic tests, read-only Mac inventory and sample layouts under `.build/previews/`. The rendered previews use simulated data. Compare the Mac status to System Settings → Sound. The menu offers the current headset’s modes after a supported read.

With WH-1000XM5 current, run `SONIQUE_XM5_READ=1 swift test --filter readCurrentXM5` for an optional read-only check. With a single paired and connected Clip, run `SONIQUE_LIVE_READ=1 swift test --filter readConnectedClip` for an optional read-only device check. The Mac reader uses IOBluetooth and a small MDR V2 implementation informed by [community protocol research](https://github.com/mos9527/SonyHeadphonesClient/issues/62).

See the [acceptance scenarios](project-prompt.md), [implementation boundary](decisions/2026-12-13-T-001-routing.md) and [documentation index](README.md).

## Privacy and contributions

Sonique works locally. Please omit hardware addresses, serial numbers, diagnostic captures, personal paths and account information from issues, screenshots and commits. See the [public repository checks](task-workflow.md#public-repository-checks) before contributing.

## License

Copyright (C) 2026 Sonique contributors. Sonique is free software under the [GNU General Public License, version 3 only](../LICENSE) (GPL-3.0-only), without warranty.

This is an independent project with no affiliation with or endorsement by Sony.
