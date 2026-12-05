# Screen matrix (Chromium) at 786fc8b7fead

Tool: `tools/flutter_screen_matrix.mjs` · 2026-12-05T08:01:37.032Z · chromium 153.0.8010.12 · working tree dirty: false
Release build main.dart.js sha256 `e1ac5ad0c302d93bd5c01e53425453730fc76da867f9a2360fd4ac593a8476d4` · debug build sha256 `52a8e867f128d0b11b267166d7e62e1f3b4b5c0d2c78445541d9b3cda7e0fc3a`

**130 cells: 130 PASS, 0 FAIL.**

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
| Import: summary | PASS | PASS |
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

None.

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
