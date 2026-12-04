# Q012: full screen matrix after U048, Genetics with a second DNA file after a ClinVar load

Run of `tools/flutter_screen_matrix.mjs` at 7671f13 (the Q012 tool commit; its app code equals 22a2feb, the first Q012 fix). Fresh development web builds of 7671f13 (`--release` and `--debug`, `APP_ENV=development`, `--no-web-resources-cdn`, `SOURCE_REVISION=7671f13`, built into the scratchpad with `-o`), Chromium 153.0.8010.12, a new empty cache directory, working tree clean (`working_tree_dirty: false`). Build hashes (main.dart.js sha256): release `5903b470…`, debug `3b8d903d…`. Builds and cache were deleted after the run; `matrix.json` and `matrix.md` name them by their scratchpad paths.

**The whole matrix**: no `MATRIX_ONLY`, no `MATRIX_CELLS`. All 96 groups: base (5 sizes · EN/TR · 11 screens), the three palettes, `text-2x`, `sheets`, `u041`, `u043`, `q008`, `q008-rail`, `q009`, `u046`, `q010-palette`, `q010-data`, every `q011` group (320, tablet, desktop, 2×, Matrix, Axolotl, Trans) and the new `q012` groups.

**How it ran**: the first invocation ran the whole release pass (96 groups, 02:43–04:32 UTC) and the first 17 debug groups, then the session's 2-hour limit for a background command stopped it. The same command was started again on the same commit (HEAD at 7671f13, tree clean) with the same builds and cache directory: the 96 release and 17 debug groups were taken from that cache (same commit, build hashes and browser), and the remaining 79 debug groups ran. `ran_at` (2026-12-04T06:10:29Z) is the second invocation.

**Disk**: about 1 GB was free. A small script (scratchpad only, not committed) emptied each screenshot about a minute after it was written (its cell's checks had read it by then), unless it was on a keep list chosen before the run. It truncated rather than deleted, because the release cache only reuses a group whose screenshots exist; the empty files were deleted after the run. Chromium held up to about 520 MB in deleted-but-open shared-memory files in /tmp while it ran; free space never fell below about 430 MB.

## New cells (Q012)

Genetics, one page per group: a SYNTHETIC DNA file, then a SYNTHETIC ClinVar summary loaded against it, then a second SYNTHETIC DNA file with other rsIDs (U048: the ClinVar results of the first file are dropped and a note asks to load ClinVar again).

| Group | Size | Languages | Cells |
|---|---|---|---|
| `q012` | 320x640, desktop 1440x900 | EN, TR | 8 |
| `q012-text-2x` | 320x640, 2× text (against `q012`) | EN, TR | 4 |

Each group has two cells, on the same page: `Genetics: ClinVar loaded`, `Genetics: second file after ClinVar`. The second cell does the first cell's steps itself if they did not run.

**The synthetic files.** The tool writes them at run time; none is committed. Each says SYNTHETIC in its first line, and every rsID, position, genotype, gene symbol, ID and condition is invented.

- First DNA file: Q010's `q010-synthetic-genome.txt` (rs9100001–rs9100010).
- Second DNA file: `q012-synthetic-genome-2.txt`, six rows rs9200001–rs9200006, no rsID shared with the first.
- ClinVar: `q012-synthetic-variant_summary.txt`, in the layout of ClinVar's `variant_summary.txt` (its header and columns; the web build reads the unpacked .txt). Five rows: three match the first file (rs9100001 SYNCLVA Pathogenic, rs9100004 SYNCLVB Uncertain significance, rs9100008 SYNCLVC Benign), one matches only the second (rs9200003 SYNCLVD), so a silent re-match against the second file would show it, and one matches neither (rs9999999).

| Check | What it reads |
|---|---|
| `clinvar_loaded` | After the first file and the ClinVar file are given to the page's choosers: "7 lines read; 3 ClinVar entries match variants in your DNA file." (TR "7 satır okundu; 3 ClinVar kaydı …"), and a card for each of the three first-file entries (rsID · gene, "ClinVar label: …"), none for the other two rows. This makes the second cell's "nothing shown" meaningful. |
| `no_stale_clinvar` | After the second file: its line "Read from q012-synthetic-genome-2.txt" is read, and no label or heading holds the ClinVar counts, a "ClinVar label:" line, any synthetic ClinVar gene, or any rsID of the first file. |
| `clinvar_note_whole` | The note "The ClinVar results were for the previous DNA file and have been cleared. Load the ClinVar summary file again to compare it with this file." / "ClinVar sonuçları önceki DNA dosyası içindi ve temizlendi. Bu dosyayla karşılaştırmak için ClinVar özet dosyasını yeniden yükle." is read as its whole text and, brought into view, its box lies inside the window and the reading column. Whether a word breaks inside is judged by eye. |

The existing checks run on the new cells as before, including `no_english_on_tr`, the debug build's overflow and exceptions, and `text_scaled_2x` per line (the counts line and the note). On TR the Q010-review Genetics exceptions (the dbSNP menu path, ClinVar's two file names, six UniProt labels) apply to the new cells too, and the files' own words (names, rows, and ClinVar's words shown verbatim: gene symbols, labels, conditions, review status) are left out as whole tokens, the Q010 pattern.

## Result

Script counts and by-eye counts are kept apart.

| | Cells | PASS | FAIL |
|---|---|---|---|
| Script, whole matrix (`matrix.md`, 7671f13) | 574 | 574 | 0 |
| of which q012 | 12 | 12 | 0 |
| By eye (only the cells looked at, below; 36 screenshots of 35 cells) | 35 | 34 | 1 (finding 2) |
| Script, affected cells re-run on the fix (`../d8028f9bd576/`) | 60 | 60 | 0 |
| By eye, re-run | 2 | 2 | 0 |

Before the tool was committed, a trial of the q012 groups on builds of baea656 (output in the scratchpad, not kept) gave 12 cells with every release check PASS but `no_flutter_overflow` and `no_flutter_exceptions` NOT TESTED in all 12: the debug build never reached the ClinVar counts. That was finding 1, fixed before the full run.

Per check (script, 574 cells), all PASS:

| Check | PASS | Not applicable |
|---|---|---|
| heading_visible, no_stacked_headings, not_cut_at_list_end, no_page_errors, no_console_errors, no_failed_requests, no_horizontal_scroll, controls_named, no_flutter_overflow, no_flutter_exceptions | 574 each | |
| theme_applied | 508 | |
| touch_targets | 396 | 178 (desktop and rail windows) |
| no_english_on_tr | 281 | |
| text_scaled_2x | 172 | |
| chip_checked | 72 | |
| title_whole | 56 | |
| palette_applied | 42 | |
| rail_in_window | 40 | |
| expanded_state_read | 32 | |
| theme_note_shown | 24 | |
| guide_whole, preview_counts, skip_reasons_read, long_line_clipped, no_judging_colour, cancel_writes_nothing, summary_shown, provenance_line_shown | 14 each | |
| reading_column, synthetic_file_loaded, loaded_line_in_view | 12 each | |
| clinvar_loaded, no_stale_clinvar, clinvar_note_whole | 6 each | |
| lab_group_chart_spoken, lock_state_clear, about_sections_clear, restore_chooser_opens, restore_cancel_reported, switch_help_read_with_switch, howto_no_numbers, date_helper_one_line, error_shown_whole, derived_plain_titles, machine_id_whole, parts_not_buttons, version_localised, derived_numbers_shown | 6 each | |

What the new cells measured:

- **The note.** At 320 dp 1×: EN 4 lines (box 288x85), TR 3 lines (box 288x64). At 2×: 7 lines in both languages (box 288x288, ending at 578 EN and 598 TR in a 640 window), height per line ×1.94. On the desktop: 2 lines in the 808 dp column (box 808x42).
- **No stale result.** In all six second-file cells, no ClinVar count, card, label, synthetic gene or first-file rsID was read anywhere on the page, and the second file's own ClinVar row (rs9200003) was not shown.
- **ClinVar loaded.** "7 lines read" counts the file's comment line, its header and its five rows; three cards in every cell.
- **Q011 review follow-up.** The TR preview cells pass `no_english_on_tr` without the removed `"Body weight"` exception, as the Q011 independent review asked the next run to show.

## Findings

1. **ClinVar could not be read from the system chooser in any build that checks types** (fixed, 22a2feb). The debug cells of the q012 trial never reached the counts. A debug build with a temporary log (not committed) showed `TypeError: Instance of 'Utf8Decoder': type 'Utf8Decoder' is not a subtype of type 'StreamTransformer<Uint8List, String>'`, and the page said "The file could not be read." The cause:
   - file_picker's `PlatformFile.readAsByteStream()` is declared `Stream<Uint8List>` on every platform, and cross_file builds it as a real `Stream<Uint8List>` (each chunk mapped to a `Uint8List`).
   - `Stream.transform` checks its transformer against the stream's own type. `Utf8Decoder` (and gzip's decoder) is a transformer of `List<int>`, so the check fails.
   - The Dart VM always makes this check, so the desktop and phone apps (release included) could not load a ClinVar summary, .gz or .txt. dart2js makes it in a debug web build and leaves it out of a release one, which is why the release web cells passed.
   - The earlier tests used a picker that gave bytes only, so the page made its own `Stream<List<int>>`.

   The page now re-types the stream as `Stream<List<int>>` before decoding it. Test `test/widget/q012_clinvar_byte_stream_test.dart` (EN/TR, `variant_summary.txt` and `.txt.gz`, a picker whose stream is a real `Stream<Uint8List>`, SYNTHETIC files) fails 4 of 4 on the old code and passes 4 of 4. In the full run, every debug q012 cell reached the counts and the note, with no overflow and no exception.

2. **The interface-scale note pointed the wrong way** (fixed, d8028f9). In TR Settings on the tablet (`base_tablet-portrait_tr-TR_Settings.png`) the note under "Arayüz ölçeği" ends "Aşağıdaki yazı boyutu ayarı bağımsızdır." ("the text size setting below is independent"); EN "Text size below is independent." Since U038 the text size section is drawn above the interface scale, so a person new to the page looks below and finds fonts and units. Now "Yukarıdaki" / "above". Test `test/widget/q012_scale_note_direction_test.dart` (EN/TR: the text size title is drawn above the note, and the note says above, not below) fails 2 of 2 on the old strings and passes 2 of 2. No script check reads what a sentence points to.

**Tool changes**: only the Q012 cells and their checks (7671f13). No check was loosened, and no false FAIL needed a change.

## By eye

Against the standard: anti-slop, accessible, responsive, understandable with zero prior knowledge, complete Turkish, no judging colours, never diagnoses. 36 screenshots of 35 cells were looked at, at least one from every group family in the table (not from each of the 96 groups):

| Group | Cells looked at |
|---|---|
| base | 320 TR Today, desktop TR Labs, tablet landscape EN Medications, 390 TR Learn, tablet portrait TR Settings |
| palettes | Trans phone EN Settings, Matrix desktop EN Today |
| text-2x | TR Conditions |
| sheets | 2× TR field details, 320 TR "I took it", desktop EN About |
| u041 | 2× TR first run, desktop TR Summary empty |
| u043 | light 2× TR feeling sheet, desktop EN weight trend |
| q008, q008-rail | 2× TR Timeline correction, rail 840 2× TR Timeline |
| q009 | 2× TR correction error |
| u046 | 2× TR Derived technical details, desktop TR Genetics |
| q010-palette | 2× TR Axolotl note, desktop EN Trans note |
| q010-data | 2× TR Genetics with a file, 320 TR Derived with numbers |
| q011 | 2× TR preview, tablet TR summary, Axolotl TR Timeline record, desktop EN guide |
| q012 | the note at 320 1× EN and TR, 2× EN and TR, desktop EN and TR; desktop TR with ClinVar loaded; 2× TR right after the second file (the tool's `_after-load` shot) |

The other 539 cells keep the script's verdict only.

PASS:

- **q012, the note.** It sits directly under "Load the ClinVar summary file", in body text (not the outline grey of the help), and reads whole: at 320 1× in 4 lines (TR 3), at 2× in 7 lines broken only between words ("karşılaştırmak" and "dosyasını" whole), on the desktop in the reading column. Nothing of the first file's ClinVar read is left: no count, no card, no filter chips. The variant list shows only rs9200001–rs9200006.
- **q012, ClinVar loaded.** The counts line, ClinVar's own note (what a label means and what it does not; "talk to a clinician or genetic counsellor"), the filter chips and the cards. The card seen ("Benign") uses the page's ordinary surface and text colours; in the code (`_clinvarCard`) every card uses the same colours whatever its label, so "Pathogenic" is never red and "Benign" never green (the Pathogenic cards were read by the script, not seen by eye). The app never says what a variant means for the person.
- **Right after the second file (2× TR).** The page lands on the line naming the new file, under the buttons (U047/U048), drawn whole at the window's bottom.
- **Everything else looked at.** Dark and Light themes and the palettes applied; 2× pages wrap between words; rail labels whole; the Summary, Derived and import pages state that nothing is judged; TR complete apart from the quoted outside-site labels, which are glossed; no status colour other than the error red on an input error (Timeline correction).

Notes, not fixed:

- **ClinVar's words in English on a TR page.** The card's label ("Benign", "Pathogenic", "Uncertain significance"), its review status ("criteria provided, single submitter") and the label chips are ClinVar's own words, shown verbatim by design (D-024). The TR note above the cards explains what a label is, but not the English words themselves. A Turkish gloss beside each would help someone with no prior knowledge; that is a design decision.
- **Saved bar over Derived** (`q010-data_small-phone_tr-TR_Derived-with-numbers.png`): the "Kaydedildi: 80 cm · Zaman çizelgesinde göster" bar covers the bottom of the pushed Derived page until dismissed, as Q010 open item 2 noted. It persists by design while navigation is accessible.
- **A long file name at 2×** breaks inside the name when it is wider than the line ("q011-synthetic / -measurements.csv"; "q012-synthetic- / genome-2.txt" on Genetics, which does not use `unbrokenFileName`). U047 accepts this for a name wider than the whole line.
- **The `_after-load` screenshot** of the 2× TR second-file cell was written because the line's semantics box ends a little past the window's 4 px allowance, as in Q010. The line is drawn whole. The q012 cells have no `loaded_line_in_view` check, so no FAIL came of it.

## Re-run on the fixes

Finding 1 (22a2feb) was fixed before the tool commit, so the whole matrix above already runs on it.

Finding 2 (d8028f9) touches one Settings string. Re-run in `reports/runtime/screen-matrix/d8028f9bd576/`:

- Builds: fresh development builds of d8028f9 (release `929b40dc…`, debug `4bd3b89c…`), a new cache, tree clean.
- Filter: `MATRIX_CELLS='^Settings'`, so every Settings cell in every group: Settings, palettes, app lock, about, theme under palette, and the notes under Matrix, Axolotl and Trans.
- Script: 36 groups, 60 cells, 60 PASS, 0 FAIL, release and debug.
- By eye: `base_tablet-portrait_tr-TR_Settings.png` reads "Yukarıdaki yazı boyutu ayarı bağımsızdır." under "Arayüz ölçeği", with "Yazı boyutu" above it; the EN shot reads "Text size above is independent."
- Not re-run: the rest of the matrix. The string appears only on Settings.

## Not reached

- **The vault gate**: a web build keeps no vault.
- **ClinVar on the native apps** (where finding 1 bit hardest), its .gz path in a browser (the web build cannot unpack .gz and says so), a real 400 MB summary, "Load ClinVar again" after the second file, Clear after ClinVar, the label and "only listed" filters tapped, the dbSNP, pack and UniProt loads.
- **Other paths**: the rest of the import page's paths, Derived with other inputs, backups and export beyond the restore chooser's cancel.
- **Platforms**: real devices, Firefox, Safari, the native desktop apps and screen readers (TalkBack, VoiceOver, NVDA) are not available in this container. The note is a live region, but no screen reader heard it; labels were read from the DOM.
- **By eye**: the 539 cells not looked at keep only the script's verdict.

## Screenshots

36 are kept here (the 35 cells looked at by eye, one of them also with its `_after-load` shot), plus 2 in `../d8028f9bd576/` (the tablet Settings shots after finding 2's fix; 38 in all). The other 58 re-run shots were deleted. The screenshots of the other 539 cells here were emptied after their cells and then deleted for disk space. Their checks remain in `matrix.json`, whose `screenshot` field still names the deleted files.

## Checks on the fixes

- At 22a2feb (before the tool commit): `dart format` 341 files, 0 changed; `flutter analyze` no issues; `TZ=UTC flutter test` 1846 passed, 1 skipped, 0 failed (4 new).
- At d8028f9: `dart format` 342 files, 0 changed; `flutter analyze` no issues; `TZ=UTC flutter test` 1848 passed, 1 skipped, 0 failed (2 new). The suite ran with the new test before an unused import was removed from it; that test passes again after the removal.

## Commits

- 22a2feb: ClinVar read from the system chooser's byte stream, with its EN/TR test.
- 7671f13: Q012 tool: the q012 cells and their checks (the matrix's source hash, this folder).
- d8028f9: the interface-scale note points up to the text size setting, with its EN/TR test.
- The commit holding this report.
