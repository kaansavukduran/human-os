# Screen matrix (Chromium) at f9e33b0f3cb0

Tool: `tools/flutter_screen_matrix.mjs` · 2026-12-04T19:23:50.497Z · chromium 153.0.8010.12 · working tree dirty: false
Release build main.dart.js sha256 `fa1645e43a7309750478607c09c144a6153875c4354e02f9b7a7a8215dd13133` · debug build sha256 `b8bdeda6f67535cf990fdf1d92d73b4e2f293ccdb01a70770151726d0bd6f3c4`

**82 cells: 82 PASS, 0 FAIL.**

Touch sizes run as Android Chrome (touch, mobile user agent); desktop runs as desktop Chromium. 2× text sets the browser font size to 32px (Flutter web reads it as its text scale). Checks are listed in matrix.json → checks.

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

## q013

| Screen | small-phone 320x640 · en-US | desktop 1440x900 · en-US | small-phone 320x640 · tr-TR | desktop 1440x900 · tr-TR |
|---|---|---|---|---|
| Import: times and zones | PASS | PASS | PASS | PASS |
| Import: garbled line | PASS | PASS | PASS | PASS |

## q013-text-2x

| Screen | small-phone 320x640 · en-US | small-phone 320x640 · tr-TR |
|---|---|---|
| Import: times and zones | PASS | PASS |
| Import: garbled line | PASS | PASS |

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
