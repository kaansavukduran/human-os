# Screen matrix (Chromium) at 71907897a413

Tool: `tools/flutter_screen_matrix.mjs` · 2026-12-03T19:23:05.129Z · chromium 153.0.8010.12 · working tree dirty: false
Release build main.dart.js sha256 `1508aaeb3197a47e0175ac73ae8c23728820ece9f0263c4ce9a3e6fb790e9cc9` · debug build sha256 `5e255d7263a7574591c9df59ffc825bbb91b1716a85c93d538033cfb695d10df`

**82 cells: 82 PASS, 0 FAIL.**

Touch sizes run as Android Chrome (touch, mobile user agent); desktop runs as desktop Chromium. 2× text sets the browser font size to 32px (Flutter web reads it as its text scale). Checks are listed in matrix.json → checks.

## u046

| Screen | small-phone 320x640 · en-US | desktop 1440x900 · en-US | small-phone 320x640 · tr-TR | desktop 1440x900 · tr-TR |
|---|---|---|---|---|
| Genetics | PASS | PASS | PASS | PASS |

## u046-text-2x

| Screen | small-phone 320x640 · en-US | small-phone 320x640 · tr-TR |
|---|---|---|
| Genetics | PASS | PASS |

## q010-data

| Screen | small-phone 320x640 · en-US | desktop 1440x900 · en-US | small-phone 320x640 · tr-TR | desktop 1440x900 · tr-TR |
|---|---|---|---|---|
| Genetics: synthetic file | PASS | PASS | PASS | PASS |

## q010-data-text-2x

| Screen | small-phone 320x640 · en-US | small-phone 320x640 · tr-TR |
|---|---|---|
| Genetics: synthetic file | PASS | PASS |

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
