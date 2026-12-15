---
id: EXP-007
task: T-015
title: "Check directional headphone rendering on Mac"
type: experiment
status: completed
created: "2026-12-15"
updated: "2026-12-15"
owner: "Sonique"
related: [Q-004, ADR-001, EXP-006]
---

# Directional headphone rendering

## Context and scope

The listener described Clip background music as coming from the ceiling or behind them. The first Mac effect sounded different. [A14](../project-prompt.md#acceptance-criteria) now separates distance from perceived direction.

## Decision to resolve

Use a manually driven environment node if the headphone algorithm shapes the two ears differently, distinguishes a change in source direction and has a controllable room tail. If it collapses to stereo panning, investigate other binaural filters before changing the app.

## Evidence plan

On macOS 15.6.1 feed a synthetic unit impulse to one left-side point source using a real-time manual graph running without hardware. Use a frontal source as control. Keep its lateral offset and approximate distance constant while moving it behind and then up behind the listener. Compare direct peak timing, normalized response similarity and late energy at 44.1 and 48 kHz. Require a near-ear lead below 1 ms, different front and rear responses, and decaying room energy. Limit each condition to 100 blocks of 512 frames. Stop on a render error. No tap, microphone, headset session or playback.

## Findings and evidence

Supported for signal processing. The elevated rear position produced a near-ear lead of 14 and 15 samples at the two rates. Its near-ear response had 0.82 normalized similarity to the frontal control. The level rear source measured 0.79. Changing elevation changed the peak gap from 12 to 14 samples at 44.1 kHz and from 13 to 15 at 48 kHz. With a medium room and a blend of 0.2, the response norm after 400 ms was below 3 percent of the 10–80 ms norm at both rates. A higher blend increased the tail.

These measurements support using the [manual graph](https://developer.apple.com/documentation/avfaudio/avaudioengine) for directional cues. They cannot establish externalization, a perceptual match to Clip or real-time stability on the headset. The isolated workspace remains local. The app uses two sources and has separate [callback tests](https://github.com/skylar-deepmind/Sonique/blob/33deb01c86c1df6908e0d36a834f61366bae48a2/Tests/SpatialMusicTests.swift).
