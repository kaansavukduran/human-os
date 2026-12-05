# Q015: full screen matrix after U051 (word floor, hyphen breaks, file names, titles in the chosen font)

Run of `tools/flutter_screen_matrix.mjs` (unchanged in Q015) on fresh development web builds: `--release` and `--debug`, `APP_ENV=development`, `--no-web-resources-cdn`, `SOURCE_REVISION=<commit>`, **no `APP_VERSION`**, built into the scratchpad with `-o`. Chromium 153.0.8010.12 (`/opt/pw-browsers/chromium`), `LANG=C.UTF-8`, a new empty cache directory for each set of builds, working tree clean in every run (`working_tree_dirty: false`). Builds and caches were deleted after the runs; `matrix.json` and `matrix.md` name them by their scratchpad paths.

| Run | Commit | Builds (main.dart.js sha256) | Cells | Report |
|---|---|---|---|---|
| 1. Full matrix after U051 | f6196a6 (U051 closed) | release `51cf130c…`, debug `cb2800bf…` | 604: 598 PASS, 6 FAIL | `f6196a6925a9/` |
| 2. Full matrix after fixes 1–2 | 68df128 | release `7c8f7726…`, debug `13f73f36…` | 604: 598 PASS, 6 FAIL | `../68df128dd5b8/` |
| 3. EN 2× re-run after fix 3 | aa56bcc | release `79d4b9f9…`, debug `d944a41c…` | 43: 0 FAIL, 43 PASS with one check NOT TESTED (see below) | `../aa56bcce9ff1/` |

## How it ran

- **Shards and assembly, as in Q014.** Four processes at once, each with a `MATRIX_ONLY` regex, sharing one `--cache` and one `--out` directory: `^(base|text-2x|palette|q010)`, `^(sheets|u041|q009|u046)`, `^(u043|q008)`, `^(q011|q012|q013)`. Each ran its groups in release, then debug. Then one unfiltered run on the same commit, builds and cache wrote the one `matrix.json`/`matrix.md`. No `MATRIX_CELLS` in runs 1 and 2: every import step that creates records ran.
- **Run 1**: 23:39–00:56 UTC (`ran_at` is the assembly). **Run 2**: shards from 01:32 UTC. The container restarted while shard 2 (`sheets|u041|q009|u046`) was on its last groups: 196 of the 204 group-runs were in the cache. The unfiltered assembly on the same commit, builds and cache ran the 8 missing group-runs (the rest of `q009` debug and `u046` release/debug) and took the other 196 from the cache (keyed by commit, build hashes and browser; a release group is reused only when its screenshots exist), so the report is the one a single run writes. `ran_at` 02:50:46 UTC.
- **Run 3** is a check of fix 3 only, not a third full matrix: `MATRIX_ONLY='^(text-2x|sheets-text-2x|u041-text-2x|u043-text-2x) small-phone en-US$'`, every cell of those four EN 2× groups (the English hyphen breaks fix 3 changes). Every check PASS except `text_scaled_2x`, NOT TESTED in all 43 cells because its 1× reference groups were outside the filter (a filter artefact, as in Q014's re-run; in run 2 the same cells PASS it).

## Script results

**Run 2 (68df128), the full matrix after the fixes: 604 cells, 598 PASS, 6 FAIL, 0 PASS with NOT TESTED.** Run 1 (f6196a6) had the same counts and the same 6 FAILs.

| Check | Run 2 | Q014 |
|---|---|---|
| heading_visible, no_stacked_headings, not_cut_at_list_end, no_page_errors, no_console_errors, no_failed_requests, no_horizontal_scroll, controls_named, no_flutter_overflow, no_flutter_exceptions | 604 each | 604 each |
| theme_applied | 538 | 538 |
| touch_targets | 416 PASS + 188 N/A | 416 + 188 |
| no_english_on_tr | 296 | 296 |
| **text_scaled_2x** | **176 PASS, 6 FAIL** | 182 |
| chip_checked 72, title_whole 56, palette_applied 42, rail_in_window 40, expanded_state_read 32, theme_note_shown 24 | all PASS | all PASS |
| guide_whole, preview_counts, skip_reasons_read, long_line_clipped, **no_judging_colour**, cancel_writes_nothing, summary_shown, provenance_line_shown | 14 each PASS | 14 each |
| cut_reason_whole 18, no_partial_counts 18, earlier_result_kept 12, reading_column 12, synthetic_file_loaded 12, loaded_line_in_view 12 | all PASS | all PASS |
| the 6-cell checks (clinvar_*, lock_state_clear, about_sections_clear, …, times_rows_*, zone_note_whole, garbled_row_whole, **garbled_keeps_text_size**) | 6 each PASS | 6 each |

### The 6 FAILs: a line naming a long file drawn at U051's floor

All six are `text_scaled_2x` on the line that names a synthetic file, at 2× text on 320 dp, EN and TR:

| Cell | Measured (height per line, 1× → 2×) |
|---|---|
| q010-data-text-2x Genetics: synthetic file ("Read from q010-synthetic-genome.txt") | 25.4 → 39.1 px (×1.54) |
| q010-data-text-2x Plant chemicals: synthetic file ("q010-synthetic-plant-chemicals.csv: 3 rows") | 21.2 → 32.9 px (×1.55) |
| q011-text-2x Timeline: imported record ("From the file “q011-synthetic-measurements.csv”") | 16.9 → 26.7 px (×1.58) |

The check asks for at least 1.6×. U051 (DESIGN row 3) made a file name a code: kept whole down to 0.8 of the person's size, else drawn **at 0.8** and broken only at its own `- _ . /`. These names do not fit whole even at 0.8 on a 288 px line, so the whole line is drawn at exactly the floor (`wholeCodeLayout` never goes below it) and broken at the name's punctuation. The check measures heights per line, which are not exactly proportional to the size: the same lines at the full 2× size measured ×1.94 in Q014 (49.3, 41.1 and 32.9 px), and 0.8 × 1.94 ≈ 1.55, which is what is measured. So a line drawn at the U051 floor cannot reach the check's 1.6, by construction.

This is a conflict between a U051 design choice and a Q011/U044 check, not an app fault I could fix within the design. In Q014 the same lines were at full size but broke inside a word ("q011-synthetic-measure / ments.csv", kept screenshot `../f9e33b0f3cb0/q011-rerun/`); now no word breaks inside, the line is 20 % smaller and still on two lines. **Not changed**: changing the app would undo U051 row 3, and changing the check would loosen it. Owner decision needed, either (a) the check accepts the U051 floor on lines that name a file (≥ 0.8 × the full-2× measure), or (b) a line naming a file keeps its prose at the person's size and only the name may be smaller (two sizes in one line). Recorded as follow-up FU-1.

### Receipt for the 44 px icon cap (U051 row 5)

`ICON_END_MAX = 44` ran for the first time. Every import preview row and garbled row in run 2 was measured with it (`importRows[].ink.iconEnd`, `garbledBands.from` in `matrix.json`):

- 182 preview rows (14 `Import: preview` cells × 13 rows): icon right edge **18 px** (104 rows: q011 1× and Trans), **19 px** (52: Matrix and Axolotl), **37 px** (26: 2× text). No edge reached the cap, **0 rows** with `iconTouchesText`. `no_judging_colour` 14/14 PASS.
- 6 garbled rows: words read from 28 px (1×) and **37 px** (2×), `iconTouchesText` false in all; `garbled_keeps_text_size` 6/6 PASS (2×: garbled text 27 px, ×1.93 of 1×; EN outcome line 27 px ×1.00, TR 21 px ×1.29).

The values equal Q014's (18, 19, 37), so the cap changed no measurement and leaves 7 px of slack over the largest icon.

### What moved between run 1 and run 2 (fixes 1 and 2; all PASS)

`text_scaled_2x` details that changed: Medications heading at 2× EN 118 → 192 px (now drawn at the person's size on three lines, before shrunk to share a line), Preventive heading EN 171 → 192 px, TR "First run: look" 168 → 180, TR Derived title 135 → 94 px (no longer hyphenated: "hesaplanan- / lar" → "hesaplananlar"), Plant chemicals intro ×1.65 → ×1.79 and About ×1.65/×1.75 → ×1.94 (back to Q014's values), the Genetics cut-.gz reason ×1.79 → ×1.94.

## By eye (separate from the script counts)

**36 matrix cells** of run 2 (release screenshots), from every group family, **plus 46 app states the matrix does not keep**, taken with a separate by-eye Playwright script on release builds (scratchpad, deleted): on 68df128, each of the four fonts (device font, Atkinson Hyperlegible Next, OpenDyslexic, Lexend) × EN/TR × Today, Preventive, Conditions and the open More sheet at 2× on 320 dp (32 states), the top bar on a short 640x320 window at 2× and 3× (Derived and Summary, EN/TR; 8); on aa56bcc, the OpenDyslexic EN/TR Conditions, Preventive and More sheet pages again (4); on f6196a6, the More sheet at 2× on 320 dp EN and TR (2). Four run-1 cells (About TR, Derived TR, Medications EN, Timeline imported record TR) were also compared with run 2 side by side.

| Family | Matrix cells looked at (run 2) |
|---|---|
| base | 320 TR Today; 320 EN Labs; desktop TR Labs |
| text-2x | TR Today, TR Settings, EN Conditions, TR Documents, EN Medications |
| palettes | Trans phone EN Settings; q010-palette 2× TR note under Trans |
| sheets | 2× TR Labs field details, 2× EN Settings palettes, 2× TR Timeline record details, 2× TR Medications I took it |
| u041 | 2× TR First run welcome, 2× EN Learn how-to, 2× TR Derived, desktop TR Summary empty |
| u043 | 2× TR glucose sheet, 2× EN sleep sheet |
| q008 / q009 | 2× TR Timeline correction; rail 840 2× TR Timeline; 2× TR Labs date helper |
| u046 | 2× EN Derived technical details, 2× TR Genetics, 2× TR and EN About version |
| q010-data | 2× TR Plant chemicals synthetic file |
| q011 | 2× TR preview, 2× EN summary, 2× TR Timeline imported record; Axolotl TR Timeline imported record |
| q012 | 2× TR ClinVar loaded; desktop TR ClinVar loaded |
| q013 | 2× TR Genetics cut .txt after ClinVar; 2× EN Import zone row |

What was seen:

- **Hyphen breaks.** Turkish: "tarama- / lar", "kontrol- / ler", "Durum- / lar" (OpenDyslexic), "GELİŞ- / TİRME" (after fix 2): all between syllables. English: "Condi- / tions", "Vaccina- / tions", "measure- / ments" (2× import title), "scree- / nings" (readable; the consonant-before-vowel rule, U051 review F-5), and "sympto- / ms", which was wrong (fix 3, now "symp- / toms"). Words only break where the line is narrower than the word at 0.8: device font at 2× on 320 dp breaks almost nothing; OpenDyslexic, with its wide letter spacing, breaks titles.
- **More sheet at 2× on 320 dp**: every tile whole at the person's size in the device font, Atkinson and Lexend, EN and TR; "More areas" / "Diğer alanlar" whole; Settings last and in view; in OpenDyslexic the open area's tile breaks as "Condi- / tions", "Durum- / lar" next to its check. PASS.
- **File names**: whole when they fit; else at the floor, broken at their own `-` and `.` ("q011-synthetic- / measurements.csv", "q010-synthetic-genome. / txt"), never with an added hyphen. One break lands before the extension (".csv”" / ".txt" on the next line), which reads a little oddly but follows the rule. See the 6 FAILs above.
- **Titles in each bundled font**: area titles, sheet titles and the Today card titles take the chosen font in all four (U051 row 4). PASS.
- **Top bar**: on a 640x320 window at 3× the Derived title takes two lines, well under half the window; the Import title at 2× on 320x640 takes three or four lines (about 185 px of 640). PASS. Not traced: at 2× (32 px) on that landscape window the body text looked smaller than 2×, unlike on 320x640; not measured.
- **About (u046, sheets)**: before fix 1/2 the build type read "GELİŞTİR- / ME" and "bilinmiyor" was drawn smaller than its column needed; after, "GELİŞ- / TİRME" and every value at the person's size.

## Findings and fixes

1. **On the web, a word that needs a line of its own was taken for a broken word, so text was drawn smaller than needed.** `_Measure.onLine` (`whole_words.dart`, U051) lays out `"a <word> a"` and asks for the line at offset 2, the word's first offset. When the word starts the second line, offset 2 is also the end of the first line, and the web engine answers with the first line (`[0, 2]`; the VM engine answers `[2, …]`; probed with `flutter test --platform chrome`). So on the web every such word failed, and `fit()` shrank the text until the word shared a line with "a ". Seen in About at 2× ("bilinmiyor" 20 % smaller than its column needed), the Medications and Preventive headings, the Plant chemicals intro, and titles hyphenated only because of it (TR Derived "hesaplanan- / lar"). Pre-existing since U051 (U042's `wholeWordScaler` did not use it); the VM tests cannot see it. **Fix (68df128):** the line is looked up at the word's second character, inside the word, which both engines answer the same way; one-character parts are skipped (they cannot break).
2. **On the web, a capital "İ" was not a vowel, so a capital Turkish word broke between letters.** `_isVowel` lowercased the letter; in dart2js `"İ".toLowerCase()` is "i" plus a combining dot (two code units; one on the VM), which is not in the vowel list. "GELİŞTİRME" had no syllable break and broke as "GELİŞTİR- / ME". **Fix (68df128):** the capital vowels are listed (`_capitalVowels`), with no lowercasing.
3. **English "y": "sympto- / ms".** Seen by eye in OpenDyslexic, 2× on 320 dp, EN Conditions title. "symptoms" has no vowel before its consonants but its "y", so `_breakPoints` found no syllable break and the last resort broke between letters, two letters left alone. **Fix (aa56bcc):** a "y" after a consonant counts as the vowel before a break (never as the vowel after one). A Turkish "y" always follows a vowel, so Turkish breaks are unchanged. Checked in the browser on the aa56bcc build: "symp- / toms" (kept by-eye screenshots, before in `../68df128dd5b8/by-eye/`, after in `../aa56bcce9ff1/by-eye/`).

**Tests** (EN and TR):

- `human_health_os/test/widget/q015_web_words_test.dart` (fixes 1–2, 4 tests): "Version unknown" / "Sürüm bilinmiyor" at 2× in a line that holds the value alone keeps the person's size; "DEVELOPMENT" / "GELİŞTİRME" below the floor breaks as "DEVELOP- / MENT" and "GELİŞ- / TİRME", read as written. Run in a browser (`flutter test --platform chrome test/widget/q015_web_words_test.dart`) against the old code: **all 4 fail** (f6196a6's `whole_words.dart`); with fix 1 only, the TR syllable test fails (fix 2 isolated); with fix 2 only, all 4 fail. On the VM both pass with the old code too: the faults are in the web engine and in dart2js's `toLowerCase`, so the browser run is the one that fails on the old code. The EN syllable test is a control for fix 2 (no "İ" in English); it fails on the old code through fix 1.
- `human_health_os/test/widget/q015_y_syllable_test.dart` (fix 3, 2 tests): the last word of the Conditions title at 0.8 of 2× in a line two letters too short: EN "symp- / toms" (**fails on the old code**: "sympto- / ms"), TR "belirti- / ler" (control, passes before and after).
- `human_health_os/test/widget/u042_headings_titles_test.dart`: the first-run title test failed at f6196a6 too, on 5 December only. The title is under Aion and its line of the day, chosen by the day of the year; on days whose line is the longest (day of the year % 6 == 2) the title starts past the built part of the list at 2× on 320 dp. The test now scrolls to the title before reading it; the checks themselves are unchanged.

No existing check was loosened. The screen matrix tool was not changed.

## Checks on the fixes

- Before each code commit, in `human_health_os`: `dart format --set-exit-if-changed .` 0 changed (382 files at 68df128, 383 at aa56bcc); `flutter analyze` no issues; full `TZ=UTC flutter test`: **2069 passed, 1 skipped** at 68df128, **2071 passed, 1 skipped** at aa56bcc (U051 review: 2065 / 1).
- Invariants unchanged: only how text is measured and broken changed; no record, storage, provenance, wording or dependency changed. Synthetic data only.

## Not reached

- **FU-1** (above): the 6 `text_scaled_2x` FAILs need an owner decision between the U051 file-name floor and the check.
  - Decided and re-run: see `Q015_FU1_RERUN.md` (same folder). Words keep the person's size and only the file name may drop to its 0.8 floor; at 786fc8b the full matrix is 604 cells, 604 PASS, 0 FAIL.
- Run 3 covers the four EN 2× small-phone groups at aa56bcc, not a third full matrix; fix 3 changes only where an English word with a "y" breaks below the floor.
- Real Android and iOS devices, the native desktop apps, Firefox and Safari, screen readers (TalkBack, VoiceOver, NVDA): not available in this container (`not_tested` in `matrix.json`). The hyphenated text's screen-reader label was read in widget tests only.
- The encrypted vault: development web builds only.
- By eye: 36 of 604 matrix cells plus 46 extra states; the rest by script only. Fonts other than the device font are not in the matrix; they were looked at only on Today, Preventive, Conditions and the More sheet. About in a bundled font was not reached by the by-eye script.
- The rule "y after a consonant" is still a rule of thumb: English breaks such as "scree- / nings" and "Rea- / ding" stay as U051 review F-5 describes.

## Commits

- 68df128: words keep their size on the web (line looked up inside the word); capital İ is a vowel on the web; `q015_web_words_test.dart`; u042 first-run test scrolls to its title.
- aa56bcc: an English "y" after a consonant counts as the vowel before a break; `q015_y_syllable_test.dart`.
- This report, `matrix.json`/`matrix.md` of the three runs and the kept screenshots: the commit that adds this file.

## Kept screenshots

- `f6196a6925a9/` (before the fixes): 2× TR About version ("GELİŞTİR- / ME"), 2× TR Derived (title hyphenated), 2× EN Medications (heading shrunk), 2× TR Timeline imported record (file name at the floor).
- `../68df128dd5b8/` (after fixes 1–2): the same four cells, plus 2× TR Genetics synthetic file and 2× EN Import summary (file names); `by-eye/`: the More sheet at 2× TR, OpenDyslexic EN Conditions ("sympto- / ms", before fix 3), the 3× TR top bar on a 640x320 window.
- `../aa56bcce9ff1/by-eye/`: OpenDyslexic EN Conditions after fix 3 ("symp- / toms").
