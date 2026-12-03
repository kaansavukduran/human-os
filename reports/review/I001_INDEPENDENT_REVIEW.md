# I001 independent review: measurements from a file

Scope: `git diff 05b8125..989e999` (commits 1798276, 5918df4, 989e999): `heartbeat_import.dart`, `measurement_import_screen.dart`, `HealthRepository.appendRecords` / `LogRepository._appendRecords`, the Your data entry, the Timeline line, EN/TR strings, three test files, `docs/DESIGN.md` "## I001", D-057. The code was read; the docs were checked against it. Synthetic data only. Linux test host only.

## Verdict

**APPROVE WITH FOLLOW-UPS.**

The import keeps the invariants that matter at import: an empty value is never 0, units are never converted, nothing is derived, averaged or judged, body fat stays `reported`, every record carries provenance `imported` with the file name and `hhos-measurements-csv-1`, every row is previewed with a reason in words before anything is written, and cancel writes nothing. The batch write validates every record before the first line and goes through the existing save queue, so the storage rules are unchanged. Two defects found in review were fixed (a 2 MB line could freeze the preview; a file name could carry direction or control marks into every record), plus a usability gap (a kind name with a comma could not be used in a comma file). One honesty question needs an owner decision: a date without a time is stored as 12:00, and nothing in the stored record says the time was invented (F-1).

## Findings

| Id | Severity | Finding | State |
|---|---|---|---|
| F-1 | MEDIUM | **A date-only row is stored at 12:00 local, and the record cannot say the time is unknown.** The preview row says "no time in the file: saved at 12:00", but after saving, the Timeline shows an ordinary 12:00 measurement marked only "Imported · From the file …". The record model has no time-precision flag for measurements: `HealthRecord.observedDateOnly` is derived from the kind (`labResult` only), and there is no other precision or time-known field in the envelope, the TS oracle or the contracts. Master FR-92 ("the UI does not fabricate extra measurement precision") applies to time too. The 12:00 choice itself is the least harmful placeholder (D-057 rightly rejects midnight), and nothing is computed from time of day today, so it is not a silent wrong value in any result yet. Proper fix (needs an owner decision, out of proportion for a review): an additive record schema 17 that makes "observed on a calendar day" a record property (generalising `observedDateOnly`, with the same ordering rule as lab results), written by the import and shown as a date without a time; TS oracle and golden vectors updated with it. Until then, options: keep as is (documented), or refuse date-only rows. Not using `context` or `source_version` to carry it: both would misuse fields with another meaning. | Open, follow-up |
| F-2 | LOW | **Today's date without a time, before noon, is skipped as "in the future".** Checked: it is skipped, with the reason "a date without a time is saved at 12:00, which is still ahead today. Add the time." I did not change it. Comparing date-only rows by day would store an observation up to 12 hours in the future (a measurement that "has not happened yet", which reads like a plan); clamping to the import time would invent a different time and break the re-import duplicate rule (the same file imported again later the same day would get another instant and be added twice). The reason is clear and actionable, and the case is one row per file at most. The F-1 fix (a calendar-day record) removes this case naturally. | Open, follows F-1 |
| F-3 | HIGH (fixed) | **A file of one huge line froze the preview.** The 2 MB limit is checked before reading (from the file's size, as for backups), but a line without separators became a "not four parts" row whose whole text (up to 2 MB) was put into one `Text`. Confirmed by mutation: with the fix removed, the new widget test did not finish (the test process spun at 100 % CPU for over 10 minutes and was killed). Fixed: `importShownText` shortens every piece of file text shown in a row or a skip reason to 120 characters plus "…". Parsing itself stays linear and is unchanged. | Fixed |
| F-4 | MEDIUM (fixed) | **Hidden marks in the file name went into every record.** The name was only trimmed, so a right-to-left override, a line break or another control character in a chosen file name was stored in `provenance.source_id` of each record and shown on the preview, the summary and the Timeline, where it could reorder the surrounding sentence. Values from the file (kind, unit, date text) could likewise show such marks in the preview. Fixed: `importFileName` removes C0/C1 control characters and the direction marks U+200E/F, U+202A–E, U+2066–9 before the name is shown or kept; `importShownText` shows them in preview text as "�". | Fixed |
| F-5 | LOW (fixed) | **"Body fat, as the device showed" could not be used in a comma file.** The guide lists the display names as accepted names, but the English and Turkish body-fat names contain a comma, and quoted parts were split at the separator, so such a line was "does not have four parts". Spreadsheet programs quote such a cell. Fixed: a part in double quotes may hold the separator, `""` inside it is one quote; an unclosed quote or text after the closing quote leaves the part as written. A quoted decimal comma in a comma file (`"72,4"`) is unambiguous and is read; `"1,500"` is still skipped as a possible thousands mark. The separator rule in the guide now says so (EN, TR). D-057 and DESIGN updated by one sentence each. | Fixed |
| F-6 | LOW | **Partial failure is honest, not atomic.** `appendRecords` checks every record first (a broken rule writes nothing; tested and mutation-checked), then writes line by line; a disk failure part way leaves the earlier complete lines. The screen says how many landed, and importing the same file again adds only the rest (duplicate rule, tested). Acceptable for an append-only log. Edge: if the repository is closed between the failure and the count (`records()` returns nothing when closed), the screen says "Nothing was saved" although some lines landed; they are still in the store and the next import skips them. | Accepted |
| F-7 | LOW | **Development web cost.** The dev-web localStorage sink rewrites the whole stored string per line, so a 10,000-line batch copies O(n²) text and may hit the ~5 MB quota part way (then F-6 applies). Development web only; already named as not verified in DESIGN. | Open |
| F-8 | INFO | **CSV injection.** The only free text kept from the file is the file name (`source_id`); kind and unit are mapped to the app's own spellings, and value texts must parse as numbers, so `=cmd` cannot reach a stored value. There is no CSV export in the app today. A future CSV export must escape `source_id` (a file may be named `=HYPERLINK(…).csv`). | Note for later |
| F-9 | LOW | **Common export formats are skipped, not read:** `YYYY-MM-DD HH:MM:SS` (seconds) and `YYYY-MM-DDTHH:MM`. The reason names the expected format, so nothing is guessed; accepting seconds (dropping `:00`) would be a cheap later improvement. | Open |
| F-10 | INFO | Two literal invisible characters in source: the BOM check used a literal U+FEFF. Replaced by `'﻿'` so the source shows what it tests. | Fixed |

Checked and found correct: BOM; CRLF/CR/LF; separator from the first non-empty line; header only when all four names match; impossible dates (2026-02-30, 25:00); clock-change gap and repeat (refused, never guessed); before 1900; future with the 5-minute allowance; unit case-insensitive but never converted; `1.500` refused as ambiguous; sign, zero, ∞ (300 digits) refused; blood pressure order and zero; upper limits match typed entry (weight 700 kg, SpO2 and body fat 100 %) and the domain validation, so a previewed "will be added" row cannot fail the batch's validation; duplicates against live heads only (withdrawn and deleted entries excluded) and within the file; the 10,000-row cap counted, not read; parse yields every 500 lines; lazy `SliverList.builder`; storage goes only through the session's repository (dev plaintext labelled, encrypted vault after unlock and refused once closed, non-dev web memory with the "not saved" sentence); no judging colour (one `onSurfaceVariant` colour and outline icons for both outcomes); `MergeSemantics` per row, live regions for counts, summary and notices; EN and TR complete for every new string.

## Mutation check

Each mutation was applied, the three I001 test files run, and the code restored.

| Mutation | Result |
|---|---|
| validation moved out of the pre-write loop in `_appendRecords` | caught |
| an empty value read as 0 (`_readRow`) | caught |
| an empty part read as 0 inside `_importNumber` | survived: equivalent (that branch is unreachable, empty values are caught earlier and the blood-pressure grammar needs non-empty parts) |
| provenance `manual` instead of `imported` | caught |
| no re-check of duplicates at save | caught |
| any unit accepted | caught |
| one notice per record instead of per batch | caught |
| no 10,000-row cap | caught |
| body fat stored as `observed` | caught |
| no blood pressure order check | caught |
| date-only at 00:00 instead of 12:00 | caught |
| Cancel calls save | caught |
| partial-write count ignored | caught |
| no duplicate-of-row rule | caught |
| weight limit 7000 | caught |
| review fix removed: no clipping in `importShownText` | caught (the widget test hung on the 2 MB line, killed after 10 min: the original defect) |
| review fix removed: screen shows `row.date` unclipped | caught (same hang) |
| review fix removed: file name not cleaned | caught |
| review fix removed: hidden marks not replaced | caught |
| review fix removed: no quote parsing | caught |

## Fixes

- `a4e42ff` I001 review fixes: F-3 (`importShownText`, used for every piece of file text in a preview row and skip reason), F-4 (`importFileName`, used for the kept `source_id` and the name shown), F-5 (quote-aware `_cells`, guide sentence EN/TR, one sentence each in D-057 and DESIGN I001), F-10. New tests: parser (quoted parts, hostile text, file name), save (kept file name), screen (a 2 MB line and direction marks at 320x640).
- This report is in the commit after it.

The review's branch was fast-forwarded from 05b8125 to 989e999 before the fixes; nothing was pushed.

## Gates

- `dart format`: no changes.
- `flutter analyze`: no issues.
- `TZ=UTC flutter test` (whole suite): 1763 passed, 1 skipped, 0 failed (on `a4e42ff`'s tree). The three I001 files alone: 57 passed (53 before the review).

## Not verified

- A real file chooser on any platform (tests use the picker interface), phones, the browser (no web build: disk), Windows and macOS.
- A real screen reader; the screen matrix beyond the widget tests at 320x640, 1× and 2×.
- The dev-web localStorage cost of a 10,000-line batch (F-7).
- Behaviour when the app lock closes the vault while the preview is open, beyond the repository refusing the write (`VAULT_LOCKED`) and the screen saying nothing was saved.
- Time zones other than UTC and the synthetic offset zones in the tests.

## Follow-up

- `7ab5b66` closes F-1 and F-2 by owner decision: a line with a date and no time is skipped (`ImportSkip.timeMissing`, reason in EN/TR: the file gives no time, a measurement is saved only with the time it was taken, add the time HH:MM), never saved at 12:00. The 12:00 path and `ImportRow.dateOnly` are removed; the guide's date rule and example require a time; D-057 amended, DESIGN "## I001" updated, G-31's open list names day-precision measurements (a calendar-day record kind) for files without times.
- Mutation: restoring the 12:00 path fails 6 tests (parser, save, and the four EN/TR screen tests).
- Gates on `7ab5b66`: `dart format` no changes; `flutter analyze` no issues; `TZ=UTC flutter test` 1766 passed, 1 skipped, 0 failed (the three I001 files: 60 passed).
