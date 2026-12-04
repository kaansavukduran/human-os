# I002 independent review

Reviewed: `f03bf1e` (parent `967dcd6`) against docs/DESIGN.md "## I002", D-059 (LORE) and D-057 (project_state). Fixes: `946d10c`.

**Verdict: APPROVE WITH FOLLOW-UPS.** The time parsing is correct in every case checked. The development web batch is all-or-nothing. The vault, desktop and non-development web paths are unchanged. One Medium screen regression and one wording issue were fixed here, and two test gaps were closed. The Low items below stay open.

## Checks run

- `dart format --set-exit-if-changed lib test`: clean. `flutter analyze`: no issues (before and after the fixes).
- I001/I002 parser, save and screen tests, the Q011/U047 import screen tests, `backup_test`, `encrypted_backup_test` and `f005s3_dev_import_test`, under `TZ=UTC`, `America/New_York` and `Europe/Istanbul`: 169 tests pass in each zone. `test/application`, `test/data` and `test/domain` under New York: 757 tests pass.
- A throwaway probe ran about 37 time strings against three zones: UTC, a CET rule zone and the process zone under `TZ=Europe/Berlin` (plus `Europe/Istanbul` for the 1905 case). It was deleted afterwards.
- Mutations, each reverted after the run:
  - Dropping the second future check fails `the future is checked with the seconds`.
  - Taking the device offset at "now" instead of at the instant fails `the preview shows it in this device's time…` (CET rule zone).
  - Accepting non-zero fractions fails the fraction test.
  - Writing a batch line by line fails `a batch of 1,000 … is one write`. The original "refused (full)" test did **not** fail, because its quota was smaller than one line (see T-1).
  - Dropping the `_tailOpen` close from the batch path failed no original test (see T-1).

## Time parsing: verified

| Case | Result |
|---|---|
| `HH:MM:SS` local, ISO without a zone | Read in the device's zone. The seconds are exact, and `HH:MM` gets no seconds (`hasSeconds`) |
| `Z`, `z`, `±HH:MM`, a space before the zone, lowercase `t` | Exact instant, whatever the device zone |
| Clock change (CET 2026-03-29 02:30:15 / 2026-10-25 02:30:15) | Skipped (does not exist / happens twice). With `+01:00` it is resolved |
| Offsets | `+14:00`, `-12:00`, `+05:45` accepted. `+14:15`, `-12:30` and `+03:20` skipped and named. `+0300` and `+03` get the format reason |
| `:60`, `24:00` | "Not on the calendar" (see L-2) |
| Fractions | `.000`, `.000000000` read as the whole second. `.5` and `.0001` skipped. `,000` works only in semicolon files (in a comma file it splits the line) |
| Future | With now 10:00:30Z: `10:05:30Z` accepted, `10:05:31Z` and `13:05:31+03:00` skipped. Local times are checked with their seconds |
| Before 1900 | Checked by the instant (`1900-01-01T00:00+01:00` skipped, `-01:00` accepted) |
| Trailing space | Cells are trimmed, so it never reaches the grammar |
| Device offset in the note | Taken at that instant (`zone.toLocal(at)`), not now. `localText` matches it |
| FR-92 | No precision is added: `HH:MM` gives seconds 0 and is shown without seconds. Fractions are never rounded |

## SlotLogSink and the development web batch: verified

- One `setItem` per batch, built from the current value plus every line. A refused `setItem` changes nothing, and memory is updated only after the write. `_tailOpen` is left as it was on a refusal, which is correct because nothing was written.
- The rule check (ids, `VaultState.check`) and the checkpoint run before the write.
- The existing value is the prefix of the new one, so order and data are kept. The line format and key (`hhos.vault.v1`) are unchanged, so text written by the old `_BrowserLogSink` still reads.
- It is used only in `storage_web.dart`, after `profileGate(config)`, so non-development web stays memory only. `BatchLogSink` is implemented only by `SlotLogSink`, so the encrypted vault, the desktop log and memory still write line by line. No change to `encrypted_vault.dart` or `storage_io.dart`.
- `slot_log_sink.dart` imports only pure Dart (`data_files.dart` has no `dart:io`), so it is safe in a web build.

## Findings

| ID | Severity | Where | Finding | Status |
|---|---|---|---|---|
| M-1 | Medium | `human_health_os/lib/src/features/import/measurement_import_screen.dart:578` (was `WholeWordText(unbrokenId(what))`) | Every preview row was drawn with `WholeWordText`. A garbled or wrongly separated line with a long unbroken run (up to 120 characters, e.g. a 100-character kind cell) shrank the **whole row** until that run fit: measured at 0.18× (about 2.5 px) at 1× and at 2× on 320 px. Before I002 that text broke and stayed readable | **Fixed** (`946d10c`): `_WhatText` (`:458`) uses whole-word drawing only while the longest unbroken run is at most 40 characters (the longest valid time, `…T07:45:30.000000000+05:45`, is 35). Otherwise it is a plain `Text` at the person's size. ISO times stay whole. Test: `test/widget/i002_review_screen_test.dart` (EN/TR, 1×/2×). It failed on `f03bf1e` |
| W-1 | Low | `human_health_os/lib/src/l10n/strings.dart:2842` | The "zone differs" note said "this device **was in** UTC−05:00 then" (TR "o tarihte … dilimindeydi"). The offset comes from the device's **current** zone rules at that instant. The app does not know where the device was, so the note was untrue for anyone who has moved zones. TR "o tarihte" also means "on that date", not "at that moment" | **Fixed**: "at that moment this device's time zone is UTC−05:00" / "o anda bu cihazın saat dilimi UTC−05:00". The DESIGN.md quote was updated. Test in `i002_review_screen_test.dart` |
| T-1 | Low (test gap) | `human_health_os/test/data/i002_import_save_test.dart:204` | The "refused (full)" test used a quota smaller than one line, so a sink that wrote line by line also passed it. No test covered the batch closing an open last line, or old line-by-line records kept in order before a batch | **Fixed**: `test/data/i002_review_save_test.dart`. It covers room for 5 of 20 lines, keeping none (fails on a line-by-line sink); old records first and in order, then reload; an open last line closed before the batch, also after a refused batch (fails without `if (_tailOpen) ''`) |
| L-1 | Low | `human_health_os/lib/src/application/measured_at.dart:52` | `_instantsFor` cuts each instant to the minute. In zones whose historical offset had seconds (local mean time; e.g. `Europe/Istanbul` before 1910, +01:56:56), a local `1905-06-01 07:45:30` is stored as 05:48:30Z instead of 05:48:34Z. The zone label also drops the seconds ("UTC+01:56"). Typed entry already had this at the minute. It touches only dates before about 1920 in such zones | Open. The fix (keep `t` exact) changes typed entry and the "seconds 0" contract, so it belongs in its own bounded change |
| L-2 | Low | `human_health_os/lib/src/application/heartbeat_import.dart:503` | ISO 8601 allows `24:00` (end of day). It is skipped as "not on the calendar", which is safe but slightly inexact wording for that case | Open (acceptable: no time is guessed) |
| L-3 | Info | `heartbeat_import.dart:511` | RFC 3339 `-00:00` ("UTC known, local offset unknown") is read as UTC. The instant is right, and the note calls the file's zone "UTC" | Open (acceptable) |

## Wording (EN/TR)

The guide's date bullet, the ISO bullet, the fraction and offset reasons and the zone notes are complete and natural in both languages. "ISO 8601" and "offset" are kept because exporters use those words. The examples explain them. The ISO example and the row times stay whole at 2× (I002 screen test). After M-1, that is true without making garbled rows unreadable.

## Not verified

No web build was made (disk), so `SlotLogSink` over real `localStorage` and a real `QuotaExceededError` were exercised only through the stand-in store. Phones, the system file chooser and a screen reader were not checked. Test host: Linux only.
