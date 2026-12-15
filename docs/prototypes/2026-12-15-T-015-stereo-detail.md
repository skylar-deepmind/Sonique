---
id: EXP-011
task: T-015
title: "Preserve stereo detail in background playback"
type: experiment
status: partial
created: "2026-12-15"
updated: "2026-12-15"
owner: "Sonique"
related: [Q-004, ADR-001, EXP-010]
---

# Preserve stereo detail in background playback

## Context and decision

The listener reported loss of detail across all three room treatments in 3db4fab. [EXP-010](2026-12-15-T-015-background-distance.md) emphasized distance. Test whether an unfiltered stereo path with quiet reflections can preserve more of the recording. Keep a reference with no added reflections. A good spectral match alone cannot confirm externalization or overhead direction.

## Evidence

Use the same original 48.7-second café passage and the [local room data](2026-12-15-T-015-measured-rooms.md#sources-and-processing). Compare integrated stereo power by band against the original after subtracting the 250 Hz to 2 kHz change. Use Welch spectra with 8,192 samples at 44.1 kHz. The candidate omits the initial room arrival and adds three later groups at an overall coefficient of 0.18. The full recording remains in the direct path.

| Band | Previous distant default | Natural default |
| --- | --- | --- |
| 30–90 Hz | −9.20 dB | −0.42 dB |
| 90–250 Hz | −5.84 dB | −0.14 dB |
| 2–5 kHz | −14.32 dB | −0.31 dB |
| 5–12 kHz | −20.48 dB | −0.42 dB |
| 12–18 kHz | −52.01 dB | −0.57 dB |

These are differences for one passage in broad frequency bands. They do not measure headphone output, fine spectral peaks or listener preference. Quiet reflections preserve more of the original spectrum here. Keeping the direct path may reduce perceived distance.

## Verification

Rendered the final processor offline using the local room response. The 30-second stereo comparison presents the original, previous distant default and natural default in ten-second segments at −29.0 LUFS each. Verified the joined samples against each export, with true peaks below −15 dBTP. The unadjusted natural render measured −39.1 LUFS. The local listening files carry the attribution and license from EXP-009. [Regression tests](https://github.com/skylar-deepmind/Sonique/blob/33deb01c86c1df6908e0d36a834f61366bae48a2/Tests/MusicRoomTests.swift) verify exact stereo samples at zero space and unity gain after the processing delay and bound reflected impulse energy at the default. No system audio was captured or played.
