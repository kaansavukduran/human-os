# Screen matrix (Chromium) at 131348634e73

Tool: `tools/flutter_screen_matrix.mjs` · 2026-12-05T04:54:11.490Z · chromium 153.0.8010.12 · working tree dirty: false
Release build main.dart.js sha256 `8e37f558556161f15965eab6df6438acf7f60139bad2cd8f1bcb8d32b6054b39` · debug build sha256 `9b3f761c15b2b07b20d25e79037307164d500315dbba91ae1d4c94b5a86c31be`

**130 cells: 129 PASS, 1 FAIL.**

Touch sizes run as Android Chrome (touch, mobile user agent); desktop runs as desktop Chromium. 2× text sets the browser font size to 32px (Flutter web reads it as its text scale). Checks are listed in matrix.json → checks.

## q010-data

| Screen | small-phone 320x640 · en-US | desktop 1440x900 · en-US | small-phone 320x640 · tr-TR | desktop 1440x900 · tr-TR |
|---|---|---|---|---|
| Genetics: synthetic file | PASS | PASS | PASS | PASS |
| Plant chemicals: synthetic file | PASS | PASS | PASS | PASS |
| Derived: with numbers | PASS | PASS | PASS | PASS |

## q010-data-text-2x

| Screen | small-phone 320x640 · en-US | small-phone 320x640 · tr-TR |
|---|---|---|
| Genetics: synthetic file | PASS | PASS |
| Plant chemicals: synthetic file | PASS | PASS |
| Derived: with numbers | PASS | PASS |

## q011

| Screen | small-phone 320x640 · en-US | tablet-portrait 820x1180 · en-US | desktop 1440x900 · en-US | small-phone 320x640 · tr-TR | tablet-portrait 820x1180 · tr-TR | desktop 1440x900 · tr-TR |
|---|---|---|---|---|---|---|
| Import: guide | PASS | PASS | PASS | PASS | PASS | PASS |
| Import: preview | PASS | PASS | PASS | PASS | PASS | PASS |
| Import: cancel | PASS | PASS | PASS | PASS | PASS | PASS |
| Import: summary | PASS | PASS | PASS | PASS | PASS | PASS |
| Timeline: imported record | PASS | PASS | PASS | PASS | PASS | PASS |

## q011-text-2x

| Screen | small-phone 320x640 · en-US | small-phone 320x640 · tr-TR |
|---|---|---|
| Import: guide | PASS | PASS |
| Import: preview | PASS | PASS |
| Import: cancel | PASS | PASS |
| Import: summary | FAIL | PASS |
| Timeline: imported record | PASS | PASS |

## q011-palette-matrix

| Screen | small-phone 320x640 · en-US | small-phone 320x640 · tr-TR |
|---|---|---|
| Import: guide | PASS | PASS |
| Import: preview | PASS | PASS |
| Import: cancel | PASS | PASS |
| Import: summary | PASS | PASS |
| Timeline: imported record | PASS | PASS |

## q011-palette-axolotl

| Screen | small-phone 320x640 · en-US | small-phone 320x640 · tr-TR |
|---|---|---|
| Import: guide | PASS | PASS |
| Import: preview | PASS | PASS |
| Import: cancel | PASS | PASS |
| Import: summary | PASS | PASS |
| Timeline: imported record | PASS | PASS |

## q011-palette-trans

| Screen | small-phone 320x640 · en-US | small-phone 320x640 · tr-TR |
|---|---|---|
| Import: guide | PASS | PASS |
| Import: preview | PASS | PASS |
| Import: cancel | PASS | PASS |
| Import: summary | PASS | PASS |
| Timeline: imported record | PASS | PASS |

## q012

| Screen | small-phone 320x640 · en-US | desktop 1440x900 · en-US | small-phone 320x640 · tr-TR | desktop 1440x900 · tr-TR |
|---|---|---|---|---|
| Genetics: ClinVar loaded | PASS | PASS | PASS | PASS |
| Genetics: second file after ClinVar | PASS | PASS | PASS | PASS |

## q012-text-2x

| Screen | small-phone 320x640 · en-US | small-phone 320x640 · tr-TR |
|---|---|---|
| Genetics: ClinVar loaded | PASS | PASS |
| Genetics: second file after ClinVar | PASS | PASS |

## q013

| Screen | small-phone 320x640 · en-US | desktop 1440x900 · en-US | small-phone 320x640 · tr-TR | desktop 1440x900 · tr-TR |
|---|---|---|---|---|
| Import: times and zones | PASS | PASS | PASS | PASS |
| Import: garbled line | PASS | PASS | PASS | PASS |
| Genetics: cut ClinVar, none before | PASS | PASS | PASS | PASS |
| Genetics: cut .gz after ClinVar | PASS | PASS | PASS | PASS |
| Genetics: cut .txt after ClinVar | PASS | PASS | PASS | PASS |

## q013-text-2x

| Screen | small-phone 320x640 · en-US | small-phone 320x640 · tr-TR |
|---|---|---|
| Import: times and zones | PASS | PASS |
| Import: garbled line | PASS | PASS |
| Genetics: cut ClinVar, none before | PASS | PASS |
| Genetics: cut .gz after ClinVar | PASS | PASS |
| Genetics: cut .txt after ClinVar | PASS | PASS |

## FAIL list

- **Import: summary** · q011-text-2x · small-phone 320x640 · en-US (q011-text-2x_small-phone_en-US_Import-summary.png)
  - text_scaled_2x: height per line 33.9 → 24.7 (×0.73; 33.882354736328125 px / 1 lines → 24.666671752929688 px / 1 lines)

## NOT TESTED

| What | Status | Reason |
|---|---|---|
| Real Android phones and tablets | NOT TESTED | not available in this container |
| Real iPhones and iPads (iOS/iPadOS) | NOT TESTED | not available in this container |
| Windows desktop app | NOT TESTED | not available in this container |
| macOS desktop app | NOT TESTED | not available in this container |
| Firefox | NOT TESTED | not available in this container |
| Safari | NOT TESTED | not available in this container |
| Screen readers: TalkBack | NOT TESTED | not available in this container |
| Screen readers: VoiceOver | NOT TESTED | not available in this container |
| Screen readers: NVDA | NOT TESTED | not available in this container |
