---
id: EXP-009
task: T-015
title: "Compare measured overhead sound and distant café music"
type: experiment
status: partial
created: "2026-12-15"
updated: "2026-12-15"
owner: "Sonique"
related: [Q-004, ADR-001, EXP-008]
---

# Measured overhead sound and distant café music

## Context and scope

[EXP-008](2026-12-15-T-015-distance.md) still sounded too close to the listener. The target under [A14](../project-prompt.md#acceptance-criteria) is unobtrusive music from an apparent ceiling speaker in a café. Keep the original music intelligible. Add no crowd or table sounds. Compare offline without activating the system tap.

## Decision to resolve

If the top source sounds overhead but close, compare the two room treatments for greater distance without losing height. If the wetter treatment only blurs the music, keep the clearer candidate for further work. If neither sounds overhead, compare a different listener response before adding more reflections. No candidate is selected for the app.

## Evidence plan

Use one 44-second comparison with the same passage as EXP-008. Measure integrated loudness within 0.2 LU of −26 LUFS per segment. Check two longer renders of a quieter original electric piano, bass and percussion arrangement at −30 LUFS. Require stereo at 44.1 kHz, true peaks below −4 dBTP and no segment mismatches. Check perceived height, distance and intrusiveness separately with the listener.

## Sources and processing

- BBC R&D, C. Pike and M. Romanov, [bbcrd-brirs](https://github.com/bbc/bbcrd-brirs/tree/c88a293ed81f4aa820bcbc4138f951552819e001), [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Verified the static WAVs against the repository objects. Used the KU100 T+000 top source and U+180 and U±135 upper rear directions. The [scene layout](https://github.com/bbc/bbcrd-brirs/blob/c88a293ed81f4aa820bcbc4138f951552819e001/ssr-scenes/BBCRDLR_BRS_SystemH.asd) places T+000 above the listener. Resampled the stereo measurements from 48 kHz and trimmed common latency.
- H. Wierstorf and M. Geier, [KEMAR in Auditorium 3](https://doi.org/10.5281/zenodo.160749), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Read two source responses at the initial head orientation. Removed direct arrivals and strong early reflections. Faded in the measured tail 32–50 ms after onset and faded out by 610 ms.
- D convolves the top measurement with a mono fold of the passage. E and F combine top and rear paths, soften the bass, preserve high-frequency direction cues and blend in the filtered hall tails. These are hybrids of two real rooms. Neither set was measured in a café or on the listener. The listening exports carry source and adaptation credits under CC BY-SA 4.0. The isolated workspace and audio files stay local.

## Findings and evidence

| Start | Variant | Integrated loudness | True peak |
| --- | --- | --- | --- |
| 0 s | B, earlier synthetic overhead reference | −26.0 LUFS | −11.2 dBTP |
| 11 s | D, measured top channel | −26.0 LUFS | −11.3 dBTP |
| 22 s | E, greater emphasis on the ceiling source | −26.0 LUFS | −12.8 dBTP |
| 33 s | F, more room energy and softer treble | −26.0 LUFS | −12.6 dBTP |

The four segments matched the individual renders sample for sample. The first 50 ms of response energy relative to the remainder measured +21.9, +2.1 and −0.9 dB for D, E and F respectively. Both 48.7-second café excerpts measured −30.0 LUFS with true peaks of −15.0 and −16.2 dBTP. Signal checks passed. Perceived distance, direction and similarity to Clip remain unknown. No real-time performance or hardware claim.
