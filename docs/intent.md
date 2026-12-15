# Sonique

## Users and outcomes

The [current priority](decisions.md#t-016--2026-12-15) is to connect either LinkBuds Clip or WH-1000XM5 on Mac and iPhone, adjust the current output volume and switch the selected headset’s native modes on Mac. Keep both interfaces minimal. Retire synthesized listening effects, including XM5 background music.

The existing Clip priority under [Q-003](decisions.md#t-013--2026-12-14) is listening with both earbuds. Offer a single tap in Sonique on iPhone after initial setup. Let the listener choose Mac or iPhone on demand, see the actual output and adjust verified modes. Keep Sonique from automatically taking the connection back.

### Earlier use case · right-only work deferred

A listener wants to switch modes from an iPhone or Mac when Bluetooth audio already works but Sony | Sound Connect sometimes fails to recognize the Clip. The reported problem is app recognition, not audio dropouts. With only the right earbud in use, the listener cannot use the left earbud's default mode gesture. The goal is to switch without taking out the left earbud, opening Sound Connect or reconnecting Bluetooth. The cause and failure rate remain unknown.

## Scope and acceptance

Start with a runnable project on both platforms. Show what the OS can see, let the listener recover from stale results and distinguish detection from the ability to adjust sound. Require device readback before confirming a setting. See [T-004](progress.md) for Mac controls and the remaining iPhone work. Keep other inconveniences open until a concrete use case appears. Other operating systems are outside the initial scope. Sonique is now a public GPL-3.0-only project.

See [decisions](decisions.md) for open choices and [progress](progress.md) for verification.

## Ideas for later evaluation · 2026-12-13

The [T-011 decision](decisions.md#t-011--2026-12-14) supersedes this earlier order. The original plan under [Q-003](decisions.md) was to prioritize iPhone switching, then background effects, runtime analysis and mixing. Defer visual refinements until the functions are clearer.

- **Hear alerts during music on another device.** [Clip multipoint](https://helpguide.sony.net/mdr/2999/v1/en/contents/F034_Connecting_the_headset_to_2_devices_simultaneously.html) continues playing the first source. Check whether [iPhone notifications on Mac](https://support.apple.com/zh-cn/120684) cover the common direction and produce audible alerts. For simultaneous content, evaluate sending [authorized Mac audio](https://developer.apple.com/documentation/CoreAudio/capturing-system-audio-with-core-audio-taps) to an [iPhone mixer](https://developer.apple.com/documentation/avfaudio/avaudiosession/categoryoptions-swift.struct/mixwithothers) over the local network. Measure delay and energy use. Delivery of every system sound is unproven.
- **Customize background listening.** Compare the [three reported Clip distance settings](https://github.com/mos9527/SonyHeadphonesClient/blob/6d6296ad48e02d58a9d1eb65a6f546a3a8069824/docs/device-support/WF-LC900.md) on the same track. Sonique already preserves distance on Mac. More flexible room effects could process app-owned audio in [AVAudioEngine](https://developer.apple.com/documentation/avfaudio/avaudioengine). No evidence of support for uploading custom effects to Clip.
- **Understand short runtime.** Compare charge loss per hour on the same earbud with matched playback, volume, codec and call time. Use start and end samples. Vary one [Sony-documented power factor](https://helpguide.sony.net/mdr/2999/v1/en/contents/F017_Available_operating_time.html) at a time. Keep phone energy and earbud runtime separate. The cause of the reported drain is unknown.

## Initial model and design · 2026-12-13

Focus on LinkBuds Clip (WF-LC900). Present 标准, 背景音, 人声增强 and 漏音抑制 in that order. The light purple grid is provisional. Review it as real device control becomes available. [Startup acceptance](project-prompt.md) separates an operating system observation and local UI preview from the eventual hardware behavior.
