# Q011: screen matrix for the measurement import page, and TR Genetics after the outside-label glosses

Run of `tools/flutter_screen_matrix.mjs` at 7190789 (the second Q011 tool commit; its app code equals 047b5b4, the Q011 fix). Fresh development web builds of 047b5b4 (`--release` and `--debug`, `APP_ENV=development`, `--no-web-resources-cdn`, `SOURCE_REVISION=047b5b4`), Chromium 153.0.8010.12, a new empty cache directory, working tree clean (`working_tree_dirty: false`). Build hashes (main.dart.js sha256): release `1508aaeb…`, debug `5e255d72…`. Builds and cache were deleted after the run; `matrix.json` names them `scratch/…`.

**Filters**: `MATRIX_ONLY='^(q011|q010-data|u046)'`, `MATRIX_CELLS='^(Import|Timeline: imported record|Genetics)'`. That is every new q011 cell, the q010-data "Genetics: synthetic file" cells and the u046 "Genetics" cells, in both languages. One invocation, inside the 2-hour limit (about 50 minutes). The rest of the matrix was not run (see "Not reached").

## New cells (Q011)

Your data > Import measurements from a file. One page per group, walked in this order: guide, preview, Cancel, a second pick of the same file and the confirm, then the Timeline. Cancel therefore comes before the confirm and is checked against an empty store.

| Group | Size | Languages | Cells |
|---|---|---|---|
| `q011` | 320x640, tablet 820x1180, desktop 1440x900 | EN, TR | 30 |
| `q011-text-2x` | 320x640, 2× text (against `q011`) | EN, TR | 10 |
| `q011-palette-matrix`, `-axolotl`, `-trans` | 320x640 | EN, TR | 30 |

Each group has five cells: `Import: guide`, `Import: preview`, `Import: cancel`, `Import: summary`, `Timeline: imported record`.

**The synthetic file.** The file is written by the tool at run time and never committed: `q011-synthetic-measurements.csv`. Line 1 is a header (`date,kind,value,unit`). Lines 2–5 are added:

- line 2: a weight;
- line 3: a blood pressure;
- line 4: a glucose given by its code;
- line 5: `"Body fat, as the device showed"`, a quoted kind name that holds the separator.

Lines 6–14 are skipped, one reason each:

| Line | Reason |
|---|---|
| 6 | unknown kind ("Synthetic kind") |
| 7 | other unit (lb) |
| 8 | date only, no time |
| 9 | future date (2099) |
| 10 | empty value |
| 11 | not a number ("abc") |
| 12 | out of limits (800 kg) |
| 13 | duplicate of line 2 |
| 14 | one 436-character line with no separator (not four parts) |

All values and dates are invented. No real health data was used.

| Check | What it reads |
|---|---|
| `guide_whole` | 26 pieces read from first to last words: the intro, where it is kept, 3 headings, the columns, 8 rules, the example and its note, and 10 kind lines (name, code and unit(s), other name). |
| `preview_counts` | The file name, "4 will be added · 9 skipped" / "4 eklenecek · 9 atlanacak", the chips "All (13)", "Will be added (4)", "Skipped (9)", and "Add 4 measurements". |
| `skip_reasons_read` | Each of lines 2–14 is read back from its row. The expected outcome is "Will be added", or "Skipped: " plus the exact reason in the page's language. |
| `long_line_clipped` | Line 14 shows its first 120 characters and "…" in quotes, never the whole line, and its row stays within the window width. |
| `no_judging_colour` | Each row is cut from a screenshot. The colour of its outcome icon and of its outcome words is read. Every row, added or skipped, must have the same colours (within 3 per channel). On the Standard palette, no row may have more than 2 % vivid ink. |
| `cancel_writes_nothing` | The development log (`localStorage` "hhos.vault.v1") is the identical string before the file was chosen and after Cancel. "Nothing was saved." is in view, and "Choose a file" is offered again. |
| `summary_shown` | "4 added, 9 skipped", where the measurements went, and "See them on the Timeline" are read. The log grew by appending exactly 4 imported records naming the file and `hhos-measurements-csv-1`. |
| `provenance_line_shown` | Reached through "See them on the Timeline": the weight record's Details (opened by the cell, `aria-expanded` false → true) read "Observed · Imported" and "From the file “q011-synthetic-measurements.csv”". TR: "Gözlendi · İçe aktarıldı" and "“…” dosyasından". |

The existing checks run on every new cell as before: heading, stacked headings, list end, page and console errors, requests, horizontal scroll, `controls_named`, `touch_targets`, `no_english_on_tr`, `theme_applied` (non-palette groups), `palette_applied`, the debug-build overflow and exceptions, and `text_scaled_2x` per line. For the 2× guide and Cancel cells, `text_scaled_2x` is measured on the guide's short "columns" paragraph. The intro is taller than the window at 2×, and the Cancel notice's box holds 16 dp of padding that does not scale.

## Result

Script counts and by-eye counts are kept apart.

| | Cells | PASS | FAIL |
|---|---|---|---|
| Script (`matrix.md`, 7190789): q011 | 70 | 70 | 0 |
| Script: Genetics re-run (q010-data with a file, u046 Genetics) | 12 | 12 | 0 |
| Script total | 82 | 82 | 0 |
| By eye, on the final build (the cells listed below) | 25 | 25 | 0 |
| By eye, during development on builds without the fix (947d48b app code) | 2 TR 2× cells (guide and preview, swept screen by screen) | 0 | 2 (finding 1) |

Per check (script, 82 cells), all PASS:

| Check | PASS | Not applicable |
|---|---|---|
| heading_visible, no_stacked_headings, not_cut_at_list_end, no_page_errors, no_console_errors, no_failed_requests, no_horizontal_scroll, controls_named, no_flutter_overflow, no_flutter_exceptions | 82 each | |
| touch_targets | 68 | 14 (desktop) |
| theme_applied | 52 | |
| no_english_on_tr | 41 | |
| palette_applied | 30 | |
| title_whole | 20 | |
| text_scaled_2x | 14 | |
| guide_whole, preview_counts, skip_reasons_read, long_line_clipped, no_judging_colour, cancel_writes_nothing, summary_shown, provenance_line_shown, expanded_state_read | 14 each | |
| synthetic_file_loaded, loaded_line_in_view, reading_column | 6 each | |

What the new cells measured:

- **No judging colour.** On the Standard palette, every row's icon and outcome words are `#8aa0a3`, added or skipped, at all sizes and in both languages, with no vivid ink. On the palettes they are Matrix `#a7baac`, Axolotl `#d6b8c9` and Trans `#4d5869`, the same for both outcomes.
- **2× text per line**:
  - guide columns paragraph: 25.4 → 42.8 EN, 43.2 TR (×1.69 / ×1.70);
  - preview counts: 29.6 → 57.6 (×1.95);
  - summary: 33.9 → 65.8 EN, 57.6 TR (×1.94 / ×1.70);
  - "From the file" line: 16.9 → 32.9 (×1.95).
- **Cancel**: the log is 333 characters (the empty log's header) before the pick and after Cancel.
- **Summary**: the log grew by 4 lines, each an imported record.

**TR Genetics with a file (task 2).** `no_english_on_tr` PASS in all three TR "Genetics: synthetic file" cells (320 1×, 2× and desktop). The only text taken out is the 9 exact allow-list entries: the dbSNP menu path, the two ClinVar file names and the six UniProt labels. The u046 "Genetics" cells pass in both languages. This closes Q010 open item 1 in the browser; before this run, the Q010 review had only inferred it from the tool's function.

## Findings

1. **The import guide and preview broke inside words at 2× text.** Fixed in 047b5b4. It was seen during development, with the matrix's per-step screenshots (`MATRIX_SWEEP_SHOTS`), TR 320 dp 2×, on a build of the unfixed app:
   - kind codes broken inside ("body.waist_circu / mference", "vital.resting_hear / t_rate", "vital.body_tempe / rature");
   - a unit broken at its slash, at 1× as well ("breaths/ / min");
   - the example's lines broken inside words ("Ta / nsiyon", "mmH / g", "gl / ucose.capillary", "m / g/dL");
   - a value split from its unit ("72.0 / kg");
   - "2 / MB";
   - a lone "·" at the start of a line.

   The script checks did not catch it: no check reads where a word breaks.

   Fix:
   - A kind's code-and-unit line is a `WholeWordText` (U042: drawn just small enough rather than broken).
   - A unit has a word joiner after its slash, and a no-break space before the "·".
   - The example is a `WholeWordText` with a break opportunity (U+200B) after each separator, and `wholeWordScaler` now counts U+200B as a place between words.
   - "2 MB" and a row's value and unit are joined by a no-break space.

   The file text is unchanged, and the parser's own test of the example still reads the raw strings. Test `test/widget/q011_import_whole_words_test.dart` (EN/TR × 1×/2×, 320x640) checks that each code, each unit, each example part, "2 MB" and "72.4 kg" is drawn on one line. On the old code it fails 12 of 12; on the new code it passes 12 of 12. The I001 screen test reads the example through the new `importExampleShown`.

**Tool changes that remove false FAILs** (in 9f08c2d and 7190789, kept narrow):

- **TR guide (`Import: guide`, `Import: cancel`, tr-TR only).** The guide lists, for each kind, the code and the English name a file may use (D-057). These are the file's words, not untranslated app text. They are excepted as exact strings `Kod: <code>` and `Bu ad da olur: <English name>`, plus the example's `glucose.capillary;`. Any other English on those pages still fails.
- **TR preview, summary and Timeline cells.** The synthetic file's own name, and the preview's quoted `"Body weight"`, are excepted as exact substrings (the Q010 pattern). The quoted name is a date-only line's kind as written, because the kind is not read once the date fails. Exact substrings are used, not whole tokens, because a parent node's text runs straight into the next line ("…csv4 eklenecek").
- **TR palette groups.** These are new, because Q010's palette groups were EN only. They pick the swatch and wait for its note by the Turkish name (`PALETTE_NAME`, `paletteNoteRe`), for example "Aksolotl". The EN palette groups were not re-run.
- **2× text measurement.** A cell that measures its own paragraph per line is not re-measured on its target. Without this, the Cancel notice's unscaled padding gave ×1.41 for text that is 2×.
- **After the fix, matching text that now holds a no-break space.** The guide cell finds the last kind by its name and code, and the guide's pieces are compared with no-break spaces read as spaces.

## By eye

Against the standard: anti-slop, accessible, responsive, understandable with zero prior knowledge, complete Turkish, no judging colours, never diagnoses. 25 cells were looked at, at least one from each of the 14 q011 groups:

| Group | Cells looked at |
|---|---|
| q011 320 TR | all five |
| q011 320 EN | preview |
| q011 2× TR | guide, preview, summary |
| q011 2× EN | Cancel, Timeline record |
| tablet | EN preview, TR guide |
| desktop | TR preview, EN summary |
| Matrix | TR preview, EN guide |
| Axolotl | EN guide, TR summary |
| Trans | TR preview, EN Timeline record |
| Genetics | TR with a file at 320, 2× and desktop; u046 TR Genetics at 320 |

The other 57 cells keep the script's verdict only.

PASS:

- **Guide.** In plain words, top to bottom: what the page is for, that nothing is saved before you say so, where entries go (this build: the development log, "not encrypted"), the four parts, eight rules and a three-line example. After the fix, every code and unit reads whole at 2× ("breaths/min", "glucose.capillary"); a long code is drawn slightly smaller rather than broken. TR is complete. The English names show only after "Bu ad da olur:" ("this name also works").
- **Preview.** The file name and the counts are the page's first large line. The rows show "Satır N", the parts as written, and the reason in words: what was found and what is expected, for example "Beklenen: kg. Birimler asla dönüştürülmez." ("Expected: kg. Units are never converted."). Both outcomes are one grey with outline icons; there is no red, green or amber. The value is shown as written ("72.4 kg" on a TR page); the app never converts it. The long line is cut to 120 characters with "…". The tablet uses the full width, and the desktop uses the centred reading column.
- **Cancel.** "Hiçbir şey kaydedilmedi." ("Nothing was saved.") sits in a quiet box above "Dosya seç" ("Choose a file"), in view.
- **Summary.** "4 eklendi, 9 atlandı" ("4 added, 9 skipped"), where the measurements went, and two buttons.
- **Timeline record.** The value is localised ("72,4 kg") with the text as written ("72.4"), followed by "Gözlendi · İçe aktarıldı" ("Observed · Imported") and "“q011-synthetic-measurements.csv” dosyasından" ("from the file …"). Nothing is interpreted or judged anywhere.
- **Palettes.** Matrix green and Trans pink appear only as the palette's own button colour, never on a row's outcome.
- **Genetics TR with a file.** The loaded line, counts and variant list are Turkish. The glossed outside labels sit below the first screen in all three shots: they were read by the script, **not seen by eye**.

Notes, not fixed:

- At 2× text the page's buttons and chips draw their labels visibly smaller than body text, and the 20 dp outcome icons do not grow. This is Material's own scaling, and it is the same on the other pages already in the matrix. It is noted, not judged.
- A file name breaks at its hyphens in the summary sentence ("q011-synthetic- / measurements.csv"). A hyphen is an ordinary break point.
- A skipped line whose date fails shows its kind as written in quotes ("Body weight" on a TR page), because the kind is not read after the date fails. This is honest ("as written"), but on a TR page it shows the file's English.

## Not reached

- **The rest of the matrix**: base, the palette groups, text-2x, sheets, u041, u043, q008, q009, the other u046 and q010 cells. It was not re-run. The app change touches only the import page and `wholeWordScaler`'s word split, which changes only text holding U+200B, and no other text in the app holds it.
- **The import page's other paths**: the filter chips ("Will be added", "Skipped") tapped, no file chosen, a refused file (over 2 MB, not UTF-8), a semicolon file with decimal commas, a 10,000-line file, a failing or partial save, and a duplicate of an already saved record (only the in-file duplicate was given).
- **Storage**: the encrypted vault and the memory-only web build. A development web build writes the labelled log; the vault gate is not reachable on the web.
- **Platforms**: real devices, Firefox, Safari, the native desktop apps, the system file choosers outside Chromium's, and screen readers (TalkBack, VoiceOver, NVDA). `aria-expanded` and the labels were read from the DOM, not heard.
- **Genetics' outside-site glosses**: checked by the script, not seen by eye, and not checked against the live sites.

## Screenshots

25 are kept here (the cells looked at by eye). The other 57 were deleted for disk space; their checks remain in `matrix.json`, whose `screenshot` field still names the deleted files. The development screenshots of the unfixed build (finding 1) were not kept.

## Checks on the fix

At 047b5b4 (app code as at 7190789):

- `dart format`: 321 files, 0 changed.
- `flutter analyze`: no issues.
- `TZ=UTC flutter test`: 1778 passed, 1 skipped, 0 failed (12 new).

## Commits

- 9f08c2d: Q011 tool: the import cells and their checks.
- 047b5b4: the import guide and preview never break inside a word, with its EN/TR test.
- 7190789: tool: the guide cell finds the last kind by its code; a cell's own per-line probe is kept (the matrix's source hash, this folder).
- The commit holding this report.
