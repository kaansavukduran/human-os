# Screen matrix (Chromium) at d8028f9bd576

Tool: `tools/flutter_screen_matrix.mjs` · 2026-12-04T06:50:32.502Z · chromium 153.0.8010.12 · working tree dirty: false
Release build main.dart.js sha256 `929b40dce60d0591b51defe2d0134395dae994e170565f47ccbb77d58f60b5a4` · debug build sha256 `4bd3b89c68f753dcb340eec1d16a2c9b5d8745f032b7a8984a849ba4a5ac5e24`

**60 cells: 60 PASS, 0 FAIL.**

Touch sizes run as Android Chrome (touch, mobile user agent); desktop runs as desktop Chromium. 2× text sets the browser font size to 32px (Flutter web reads it as its text scale). Checks are listed in matrix.json → checks.

## base

| Screen | small-phone 320x640 · en-US | small-phone 320x640 · tr-TR | phone 390x844 · en-US | phone 390x844 · tr-TR | tablet-portrait 820x1180 · en-US | tablet-portrait 820x1180 · tr-TR | tablet-landscape 1180x820 · en-US | tablet-landscape 1180x820 · tr-TR | desktop 1440x900 · en-US | desktop 1440x900 · tr-TR |
|---|---|---|---|---|---|---|---|---|---|---|
| Settings | PASS | PASS | PASS | PASS | PASS | PASS | PASS | PASS | PASS | PASS |

## palette-matrix

| Screen | phone 390x844 · en-US | desktop 1440x900 · en-US |
|---|---|---|
| Settings | PASS | PASS |

## palette-axolotl

| Screen | phone 390x844 · en-US | desktop 1440x900 · en-US |
|---|---|---|
| Settings | PASS | PASS |

## palette-trans

| Screen | phone 390x844 · en-US | desktop 1440x900 · en-US |
|---|---|---|
| Settings | PASS | PASS |

## text-2x

| Screen | small-phone 320x640 · en-US | small-phone 320x640 · tr-TR |
|---|---|---|
| Settings | PASS | PASS |

## sheets

| Screen | small-phone 320x640 · en-US | desktop 1440x900 · en-US | small-phone 320x640 · tr-TR | desktop 1440x900 · tr-TR |
|---|---|---|---|---|
| Settings: palettes | PASS | PASS | PASS | PASS |
| Settings: app lock | PASS | PASS | PASS | PASS |
| Settings: about | PASS | PASS | PASS | PASS |

## sheets-text-2x

| Screen | small-phone 320x640 · en-US | small-phone 320x640 · tr-TR |
|---|---|---|
| Settings: palettes | PASS | PASS |
| Settings: app lock | PASS | PASS |
| Settings: about | PASS | PASS |

## u046

| Screen | small-phone 320x640 · en-US | desktop 1440x900 · en-US | small-phone 320x640 · tr-TR | desktop 1440x900 · tr-TR |
|---|---|---|---|---|
| Settings: theme under palette | PASS | PASS | PASS | PASS |

## u046-text-2x

| Screen | small-phone 320x640 · en-US | small-phone 320x640 · tr-TR |
|---|---|---|
| Settings: theme under palette | PASS | PASS |

## q010-palette

| Screen | small-phone 320x640 · en-US | desktop 1440x900 · en-US | small-phone 320x640 · tr-TR | desktop 1440x900 · tr-TR |
|---|---|---|---|---|
| Settings: note under Matrix | PASS | PASS | PASS | PASS |
| Settings: note under Axolotl | PASS | PASS | PASS | PASS |
| Settings: note under Trans | PASS | PASS | PASS | PASS |

## q010-palette-text-2x

| Screen | small-phone 320x640 · en-US | small-phone 320x640 · tr-TR |
|---|---|---|
| Settings: note under Matrix | PASS | PASS |
| Settings: note under Axolotl | PASS | PASS |
| Settings: note under Trans | PASS | PASS |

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
