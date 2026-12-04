# Q013: targeted screen matrix for the import times (I002) and the Genetics cut-file refusal (U049)

Run of `tools/flutter_screen_matrix.mjs` at f5d6d28 (the Q013 tool commit; its app code equals 5b7e389, the second Q013 fix). Fresh development web builds of 5b7e389 (`--release` and `--debug`, `APP_ENV=development`, `--no-web-resources-cdn`, `SOURCE_REVISION=5b7e389`), Chromium 153.0.8010.12, a new empty cache directory, working tree clean (`working_tree_dirty: false`). Build hashes (main.dart.js sha256): release `da4990bb…`, debug `973fe319…`. Builds and cache were deleted after the run; `matrix.json` names them `scratch/…`.

This is a targeted run, not the full matrix. Two invocations ran side by side with one cache, then a third read every group back from the cache and wrote `matrix.json` and `matrix.md` (124 cells):

| Invocation | Filters | Cells | Time (UTC) |
|---|---|---|---|
| A | `MATRIX_ONLY='^(q013\|q012\|q010-data\|u046)'`, `MATRIX_CELLS='^(Import\|Genetics)'` | 54 | 10:23–10:57 (34 min) |
| B | `MATRIX_ONLY='^q011'`, `MATRIX_CELLS='^(Import\|Timeline: imported record)'` | 70 | 10:23–10:52 (29 min) |
| Assembly | both filters joined; every group from the cache | 124 | under 1 min |

Each invocation ran the release pass, then the debug pass (overflow and framework exceptions).

## New cells (Q013)

Groups `q013` (320x640 and desktop 1440x900) and `q013-text-2x` (320x640, 2× text, against `q013`), in EN and TR. In these groups the browser's zone is set to UTC (`timezoneId`), so the zone notes do not depend on the machine. One page per group, walked in this order:

| Cell | What it does |
|---|---|
| `Import: times and zones` | Your data > Import measurements, the times file chosen; target: the row whose zone differs |
| `Import: garbled line` | the same preview; target: the garbled row |
| `Genetics: cut ClinVar, none before` | the Q010 DNA file, then a ClinVar summary cut inside a row, with no earlier ClinVar result |
| `Genetics: cut .gz after ClinVar` | the complete Q012 summary, then a gzipped summary cut in half |
| `Genetics: cut .txt after ClinVar` | (the complete summary still shown) then the cut `.txt` |

30 new cells (6 groups × 5).

**The SYNTHETIC files.** Written by the tool at run time and never committed. All values, dates, rsIDs and genes are invented.

`q013-synthetic-times.csv`: a header line, then:

| Line | Text | Outcome |
|---|---|---|
| 2 | `2026-11-20 07:45:30,Body weight,72.4,kg` | added (seconds kept) |
| 3 | `2026-11-20T08:15:00Z,…` | added; note: same zone as this device (UTC) |
| 4 | `2026-11-21T07:45:30+03:00,…` | added; note: UTC+03:00 differs from this device's UTC |
| 5 | `2026-11-21T08:00:00.5Z,…` | skipped: a fraction of a second |
| 6 | `2026-11-21T09:00:00+15:00,…` | skipped: “+15:00” is not a real time zone |
| 7 | `2026-11-22 24:00,…` | skipped: 24:00, its own reason (fix 1) |
| 8 | 120 letters and digits, no space or separator | skipped: not four parts |

The garbled line holds a "k" and a "p" in every 8 characters, so every drawn line has a letter above and one below the line, for the text-size check.

ClinVar: `q013-synthetic-variant_summary-cut.txt` is the Q012 summary's comment, header and two whole rows, then half of its third row with no line break. Read so far, it would give 4 or 5 lines and 2 matches, so a partial count differs from the complete one (7 lines, 3 matches). `q013-synthetic-variant_summary.txt.gz` is the whole Q012 summary gzipped, cut to its first 324 of 648 bytes.

| Check | What it reads |
|---|---|
| `times_rows_read` | the counts ("3 will be added · 4 skipped" / "3 eklenecek · 4 atlanacak"), and each of the 7 rows read back from its row: what the line holds as shown (date and time as written, the kind in the page's language, value and unit; the garbled line quoted) and its outcome, the reason exact in the page's language |
| `zone_note_whole` | lines 3 and 4: the note in this device's time is read whole in its row, and the other note is not; the row is inside the window and the reading column |
| `times_rows_in_window` | each row, brought into view and scrolled as a person would, lies inside the window's width and the reading column, and wholly below the page's top bar when it fits there |
| `garbled_row_whole` | the 120 characters read whole and quoted, with the reason; the row inside the window's width and column |
| `garbled_keeps_text_size` | from a screenshot of the row: the garbled lines' ink is at least 0.85 as tall as the first line of the row's outcome words (body text at the person's size); at 2× also at least 1.6× as tall as the same row at 1× |
| `cut_reason_whole` | the reason read whole, exactly the page's text, inside the window and the column |
| `no_partial_counts` | no "Reading…" line left; every counts sentence on the page (also inside a parent node's joined text) is the complete summary's; with no earlier summary, none at all, no card and no line about an earlier file |
| `earlier_result_kept` | after the complete summary and a cut file: its counts line and its 3 cards still shown, and the line saying they are the earlier file's (fix 2) |

The existing checks run on every new cell as before: heading, stacked headings, list end, page and console errors, requests, horizontal scroll, `controls_named`, `touch_targets`, `theme_applied`, `no_english_on_tr`, `text_scaled_2x` (per line on the preview counts and on the reason), and the debug build's overflow and exceptions.

**Allow-list (`no_english_on_tr`).** The import cells need no exception. The three new Genetics cells get the same exact entries the Q012 Genetics cells have (the dbSNP menu path, the two ClinVar file names, six UniProt labels) and the Q012 files' whole tokens, for these three cell ids only. The web `.gz` reason quotes `"variant_summary.txt"`, an entry already listed. No existing check or entry was changed.

## Result

Script counts and by-eye counts are kept apart.

| | Cells | PASS | FAIL |
|---|---|---|---|
| Script (`matrix.md`, f5d6d28): new q013 cells | 30 | 30 | 0 |
| Script: q011 (import, all 7 variants × EN/TR) | 70 | 70 | 0 |
| Script: q012, q010-data "Genetics: synthetic file", u046 "Genetics" | 24 | 24 | 0 |
| **Script total** | **124** | **124** | **0** |
| By eye, on the final build (cells listed below) | 19 | 19 | 0 |
| By eye, during development on builds of f60f8da (before fix 2) | 5 | 4 | 1 (finding 1) |

Per check, new q013 cells (30):

| Check | PASS | Not applicable |
|---|---|---|
| heading_visible, no_stacked_headings, not_cut_at_list_end, no_page_errors, no_console_errors, no_failed_requests, no_horizontal_scroll, controls_named, theme_applied, no_flutter_overflow, no_flutter_exceptions | 30 each | |
| touch_targets | 20 | 10 (desktop) |
| cut_reason_whole, no_partial_counts | 18 each | |
| no_english_on_tr | 15 | |
| earlier_result_kept | 12 | |
| text_scaled_2x | 10 | |
| times_rows_read, zone_note_whole, times_rows_in_window, garbled_row_whole, garbled_keeps_text_size | 6 each | |

Per check, the re-run groups (94 cells), all PASS:

| Check | PASS | Not applicable |
|---|---|---|
| heading_visible, no_stacked_headings, not_cut_at_list_end, no_page_errors, no_console_errors, no_failed_requests, no_horizontal_scroll, controls_named, no_flutter_overflow, no_flutter_exceptions | 94 each | |
| touch_targets | 76 | 18 (desktop) |
| theme_applied | 64 | |
| no_english_on_tr | 47 | |
| palette_applied | 30 | |
| title_whole | 20 | |
| text_scaled_2x | 18 | |
| guide_whole, preview_counts, skip_reasons_read, long_line_clipped, no_judging_colour, cancel_writes_nothing, summary_shown, provenance_line_shown, expanded_state_read | 14 each | |
| synthetic_file_loaded, loaded_line_in_view, reading_column, clinvar_loaded, no_stale_clinvar, clinvar_note_whole | 6 each | |

What the new cells measured:

- **Garbled row, text size.** The garbled lines' ink is 14 px at 1× (the outcome's first line 14–15 px, ×0.93–1.00) and 27 px at 2× (×1.93 against 1×). At 320 1× the 120 characters take 4 lines, at 2× 7 lines, and on the desktop 2. The line is never drawn smaller.
- **Zone notes.** Both notes are read whole in all 6 import cells, EN and TR. At 2× on 320, line 4's row (ISO time, kind, value, the four-sentence note, the outcome) is taller than the space under the top bar: its top is in view and it runs to the window's bottom (see the notes below).
- **2× text per line.** Preview counts 29.6 → 57.6 (×1.95); the cut-file reason 21.2 → 41.1 (×1.94), EN and TR.
- **Top bar at 2× on 320.** Its bottom is at 140 px in EN and 176 px in TR; at 1× it is 64.
- **Cut files.** The `.txt` cut is refused as INCOMPLETE in every cell, with and without an earlier result. The cut `.gz` is refused before reading in this web build (GZ_HERE: "This build cannot unpack .gz files…"), as U049 documents. In the 12 "after" cells, the complete result's "7 lines read; 3 ClinVar entries match …" and its 3 cards are still shown, with the new line above them. No other counts sentence and no "Reading…" line appeared. With no earlier result, no counts, no card and no such line appeared.

## Findings

1. **After a refused ClinVar file, the earlier result's counts read as the refused file's.** Fixed in 5b7e389. It was seen by eye during development, at 320x640 EN, on a release build of f60f8da (the trial run before the committed one). Right under "This file looks incomplete; … Nothing from it was used. …" the page showed "7 lines read; 3 ClinVar entries match variants in your DNA file." and the cards. These belonged to the complete file loaded before (D-058: an earlier complete result stays, as with every refusal), but nothing said so. That is the very contradiction the cut-file refusal is meant to prevent. The script checks did not catch it: they confirm the documented state (counts kept), not how it reads.

   Fix: under any refusal, when an earlier result is still shown, one line says so: "The results below are from the ClinVar file you loaded before." / "Aşağıdaki sonuçlar daha önce yüklediğin ClinVar dosyasından." It is a `WholeWordText` in a live region. Without an earlier result, or without a refusal, it is not shown. The behaviour itself (refuse whole, keep the earlier result) is unchanged.

   Test: `test/widget/q013_clinvar_earlier_kept_test.dart` (EN/TR; wide at 1×, and 320x640 at 2×). It reads the exact words from the screen. On the code without the fix, 4 of its 6 tests fail: the 2 that check the line is absent with no earlier result pass there too. With the fix, 6 of 6 pass. The matrix's `earlier_result_kept` now requires the line, and `no_partial_counts` requires its absence with no earlier result.

2. **I002 review L-2: `24:00` had the reason "not on the calendar".** Fixed in f60f8da, as asked. ISO 8601 allows 24:00 as the end of the day. The line is still skipped (no time is moved for the person), with a reason of its own that gives the line's time as 00:00 of the next day, in the line's own form:
   - EN: "24:00 is the end of the day. Human OS reads that moment only as 00:00 of the next day, so this line is skipped. To add it, write 2026-11-23 00:00."
   - TR: "24:00 günün sonudur. Human OS bu anı yalnız ertesi günün 00:00'ı olarak okur; bu yüzden bu satır atlanır. Eklemek için 2026-11-23 00:00 yaz."

   `24:00`, `24:00:00` and `24:00:00.000`, with `T` or a space, with or without a zone, are covered. The next day crosses month, year and leap-day ends. `24:01`, `24:00:01`, `24:00:00.5`, `25:00`, and `24:00` on a day not on the calendar stay "not on the calendar".

   Tests:
   - `test/application/q013_end_of_day_test.dart` (parser and EN/TR wording);
   - `test/widget/q013_end_of_day_screen_test.dart` (EN/TR, 320x640 at 1× and 2×; the next day's date never broken inside at 1×; at 2× the test font's square glyphs make the date wider than the line).

   Both fail to compile on the old code (the new skip kind does not exist there). The matrix reads the new reason on line 7 in all 6 import cells.

Notes, not fixed (judged, not defects):

- **2× text, 320 dp, pushed page title.** The import page's title wraps onto 2 (EN) or 3 (TR) lines, and the top bar ends at 140 or 176 px. The row with the differing zone note is then taller than the space left; it is read by scrolling. This is the same top bar on every pushed page with a long title, not new here.
- **Zone note and 24:00 reason.** The device time "2026-11-21 04:45:30" and the suggested "2026-11-23 00:00" may break between the date and the time (seen on the desktop and at 320 TR). The date itself is never broken inside (word joiners).
- **2× ISO time.** At 2× the ISO time in a row's first line is drawn a little smaller to stay one word (`WholeWordText`, the I002 design). The garbled line, longer than 40 characters, keeps the person's size and breaks (the I002 M-1 design). Both are as documented.
- **Error colour.** The refusal is in the theme's error colour. It is about a file, not a health value; no row of the import preview uses a status colour.
- **Unscaled icons and padding.** The 20 dp outcome icons do not grow at 2× (noted in Q011).

## By eye

Against the standard: anti-slop, accessible, responsive, understandable with zero prior knowledge, complete Turkish, no judging colours, never diagnoses.

On the final build, 19 cells were looked at; all PASS:

| Group | Cells looked at |
|---|---|
| q013 320 EN | cut `.gz` after ClinVar; cut ClinVar, none before |
| q013 320 TR | cut `.txt` after ClinVar; times and zones (zone row); garbled line (row) |
| q013 2× EN | cut `.gz` after ClinVar; times and zones (zone row); garbled line (row) |
| q013 2× TR | cut `.txt` after ClinVar; times and zones (zone row); garbled line (row) |
| q013 desktop EN | cut `.txt` after ClinVar; times and zones (zone row) |
| q013 desktop TR | cut ClinVar, none before; garbled line (row) |
| q011 | 2× TR preview; Trans TR preview |
| q012 | desktop TR second file; 2× EN ClinVar loaded |

That is 15 of the 30 new cells, at least one from each new group and each new cell type, and 4 of the 94 re-run cells.

During development, on builds of f60f8da, 5 cells were looked at:
- 320 EN: cut `.txt` after ClinVar (finding 1), times and zones, garbled line;
- 2× TR: times and zones, garbled line.

The other 15 new cells and 90 re-run cells keep only the script's verdict.

What was seen:

- **Times preview.** Each row reads "Line N", then the line as written, then the outcome. The ISO time with its zone is one unbroken word. The zone note says plainly which zone the file used, this device's zone at that moment, the time on this device's clock, and that it is the same moment. The Z line says the zones are the same. TR is complete and natural ("Dosya bu saati UTC+03:00 saat dilimine göre veriyor; …").
- **Reasons.** The fraction, offset and 24:00 reasons say what was found, why the line is skipped and how to write it, without judging. All outcome icons and words are one quiet grey, with no status colour.
- **Garbled row.** The 120 characters are drawn at body size and broken where the line ends, at 1×, 2× and on the desktop. The row stays inside the column and does not stall or overlap anything.
- **Genetics.** The reason is whole at 2× in both languages, with no word broken. With no earlier result, nothing else appears under it. After a complete result, the new line makes clear that the counts and cards below are the earlier file's. The web `.gz` reason tells the person what to do instead.
- **Re-run groups.** The q011 TR 2× preview breaks the file name before a hyphen. The name is wider than the line, and the U047 rule says such a name "still breaks, where it must". q012 is unchanged.

## Not reached

- **The INCOMPLETE reason for a cut `.gz`.** A web build refuses every `.gz` before reading (GZ_HERE), so the gzip check of U049 (D-058) is not reachable in the browser. It is covered only by the Linux widget and unit tests (`u049_clinvar_cut_file_test.dart`). Native desktop, Android and iOS builds were not run.
- **The rest of the matrix**:
  - base, the palette and text-2x groups, sheets, u041, u043, q008, q009;
  - the other u046 and q010 cells;
  - q010's palette groups.

  Not re-run. The app changes touch only the import preview's reason for 24:00 and the Genetics ClinVar refusal block.
- **The import page's other paths**: the filter chips tapped, a refused file (over 2 MB, not UTF-8), a semicolon file with decimal commas, a 10,000-line file, a failing save, and a duplicate of an already saved record. Also browser zones other than UTC, including a clock-change zone; a zone with seconds in its offset (I002 L-1); and `-00:00` (L-3).
- **Storage**: the encrypted vault and the memory-only web build. A development web build writes the labelled log.
- **Platforms**: real devices, Firefox, Safari, the native desktop apps, the system file choosers outside Chromium's, and screen readers (TalkBack, VoiceOver, NVDA). The live regions of the reason and the new line were read from the DOM, not heard.

## Screenshots

19 are kept here (the cells looked at by eye on the final build). For the import cells, the kept shot is the row screenshot each cell takes once the row is scrolled clear of the top bar (`…_Import-zone-row.png`, `…_Import-garbled-row.png`). The other 118 were deleted for disk space; their checks remain in `matrix.json`, whose `screenshot` fields still name the deleted files. The development screenshots (f60f8da) were not kept.

## Checks on the fixes

- At f60f8da:
  - `dart format`: 355 files, 0 changed;
  - `flutter analyze`: no issues;
  - `TZ=UTC flutter test`: 1934 passed, 1 skipped, 0 failed (8 new).
- At 5b7e389:
  - `dart format`: 356 files (the new test file formatted before the commit);
  - `flutter analyze`: no issues;
  - `TZ=UTC flutter test`: 1940 passed, 1 skipped, 0 failed (6 new).

## Commits

- f60f8da: 24:00 in an imported file has its own reason (write 00:00 of the next day), with its EN/TR tests.
- 5b7e389: a refused ClinVar file over an earlier result says the counts below are the earlier file's, with its EN/TR test.
- f5d6d28: Q013 tool: the q013 cells and their checks (the matrix's source hash, this folder).
- The commit holding this report.
