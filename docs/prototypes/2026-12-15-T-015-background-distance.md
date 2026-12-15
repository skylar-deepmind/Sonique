---
id: EXP-010
task: T-015
title: "Test quieter music dominated by room reflections"
type: experiment
status: partial
created: "2026-12-15"
updated: "2026-12-15"
owner: "Sonique"
related: [Q-004, EXP-009]
---

# Test quieter music dominated by room reflections

## Context and scope

The listener preferred F in [EXP-009](2026-12-15-T-015-measured-rooms.md) but still found the music too close. Under [A14](../project-prompt.md#acceptance-criteria), the priority is background music that draws little attention during another activity. Check whether a weaker directional cue is acceptable for greater distance. This comparison is offline only.

## Decision and evidence plan

Listen to H while doing something else. If it sounds too muffled or loses the ceiling image, compare G. Use the same three excerpts at equal loudness to see if increased distance persists. If only the level change helps, retain more of the measured overhead response. No app preset has been selected.

## Processing

Use the same 48.7-second stereo arrangement and [measured responses and licenses](2026-12-15-T-015-measured-rooms.md#sources-and-processing) as F. Both treatments soften attacks, reduce peaks with linked stereo gain and attenuate bass and upper harmonics. No extra sound source. The local WAV files include adaptation credits under CC BY-SA 4.0.

- G retains 11.5% of the initial response amplitude, rising to 32% by 7 ms and full strength by 70 ms. Low-pass cutoff 5.3 kHz.
- H removes the first 3.6 ms, rising to 2.8% by 7 ms and full strength by 103 ms. Low-pass cutoff 2.55 kHz. This may reduce perceived height.

## Findings

| Start | Treatment | First 50 ms vs remaining response energy | Full track loudness | True peak |
| --- | --- | --- | --- | --- |
| 0 s | F | −0.9 dB | −30.0 LUFS | −16.2 dBTP |
| 12 s | G | −9.7 dB | −37.0 LUFS | −25.7 dBTP |
| 24 s | H | −27.9 dB | −43.0 LUFS | −32.3 dBTP |

Both 36-second comparisons matched their respective excerpts sample for sample at 44.1 kHz stereo. The first preserved playback levels through the first ten seconds of each excerpt. The second measured −35.0 LUFS per excerpt. The full tracks differed by less than 0.3 dB between channels in RMS level. Perceived distance, height and distraction still need listener feedback.
