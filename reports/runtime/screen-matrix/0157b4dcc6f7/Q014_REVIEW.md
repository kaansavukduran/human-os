# Q014: full screen matrix after U050 (icons grow with text, codes keep a floor)

Run of `tools/flutter_screen_matrix.mjs` at 0157b4d (the Q014 tool commit; its app code equals d5f32d8, U050 closed). Fresh development web builds of 0157b4d (`--release` and `--debug`, `APP_ENV=development`, `--no-web-resources-cdn`, `SOURCE_REVISION=0157b4d`, no `APP_VERSION`, built into the scratchpad with `-o`), Chromium 153.0.8010.12, a new empty cache directory, working tree clean (`working_tree_dirty: false`). Build hashes (main.dart.js sha256): release `769ae2dc…`, debug `1767cffe…`. Builds and caches were deleted after the run; `matrix.json` and `matrix.md` name them by their scratchpad paths.

**The whole matrix**: no `MATRIX_CELLS`. All 102 groups (33 variants · sizes · EN/TR), in both builds: base (5 sizes · EN/TR · 11 screens), the three palettes, `text-2x`, `sheets` (+2×), `u041` (+2×, desktop), `u043` (+2×, light 2×), `q008`, `q008-rail`, `q009`, `u046`, `q010-palette`, `q010-data`, every `q011` group, `q012` and, for the first time in a full run, the `q013` groups.

## How it ran

- **Parallel shards.** The tool has no parallel option of its own, so four processes ran at once, each with a `MATRIX_ONLY` regex on "variant vp locale", all sharing one `--cache` directory and one `--out` directory:
  `^(base|text-2x|palette|q010)`, `^(sheets|u041|q009|u046)`, `^(u043|q008)`, `^(q011|q012|q013)`.
  Each shard ran its groups in release, then debug. A fifth, unfiltered run on the same commit, builds and cache then took all 204 group-runs (102 release + 102 debug) from the cache and wrote the one `matrix.json`/`matrix.md`. The cache is keyed by commit, build hashes and browser, and a release group is reused only when its screenshots exist, so the assembly is the same report a single run would write.
- **Time.** 16:03–17:21 UTC, 78 minutes (Q012: about 5 hours in one process, with a resume). No shard reached the 2-hour limit, so no resume was needed. `ran_at` is the assembly run.
- **A discarded first run.** The first full run used builds made with `APP_VERSION=0.1.0+1`. Its only FAILs were the 6 `u046` cells "About: version" (the check expects "Version: unknown" from a build without a version, as Q012 ran). Its builds, cache and output were deleted, the builds were made again without `APP_VERSION` as in Q012, and the whole matrix ran again; the numbers below are that second run. The app code was the same, so about 21 of the by-eye cells below were first looked at in the discarded run, then looked at again in this run's copies (montages).

## Script results (0157b4d)

**604 cells: 604 PASS, 0 FAIL, 0 PASS with NOT TESTED.** (Q012: 574 cells, all PASS; the 30 new cells are the `q013` groups.)

| Check | Q014 | Q012 |
|---|---|---|
| heading_visible, no_stacked_headings, not_cut_at_list_end, no_page_errors, no_console_errors, no_failed_requests, no_horizontal_scroll, controls_named, no_flutter_overflow, no_flutter_exceptions | 604 each | 574 each |
| theme_applied | 538 | 508 |
| touch_targets | 416 PASS + 188 N/A | 396 + 178 |
| no_english_on_tr | 296 | 281 |
| text_scaled_2x | 182 | 172 |
| chip_checked | 72 | 72 |
| title_whole | 56 | 56 |
| palette_applied | 42 | 42 |
| rail_in_window | 40 | 40 |
| expanded_state_read | 32 | 32 |
| theme_note_shown | 24 | 24 |
| guide_whole, preview_counts, skip_reasons_read, long_line_clipped, no_judging_colour, cancel_writes_nothing, summary_shown, provenance_line_shown | 14 each | 14 each |
| reading_column, synthetic_file_loaded, loaded_line_in_view | 12 each | 12 each |
| clinvar_loaded, no_stale_clinvar, clinvar_note_whole | 6 each | 6 each |
| lab_group_chart_spoken, lock_state_clear, about_sections_clear, restore_chooser_opens, restore_cancel_reported, switch_help_read_with_switch, howto_no_numbers, date_helper_one_line, error_shown_whole, derived_plain_titles, machine_id_whole, parts_not_buttons, version_localised, derived_numbers_shown | 6 each | 6 each |
| times_rows_read, zone_note_whole, times_rows_in_window, garbled_row_whole, garbled_keeps_text_size (Q013) | 6 each | not in Q012 |
| cut_reason_whole, no_partial_counts (Q013) | 18 each | not in Q012 |
| earlier_result_kept (Q013) | 12 | not in Q012 |

Details that moved since Q012 (all PASS): the Derived "Technical details" disclosure sits lower (416 → 448 px) because the icons above it grew; TR Today at 2× reads 121 labels (110; not traced further, every label read passed); small shifts in the most-common-colour shares of `theme_applied`.

## The one tool change (0157b4d), and why it is exact

`inkStats` and `rowBands` read the import preview's outcome row from its pixels: the words were taken to start at a fixed x = 28 px, right of the outcome icon. U050 grows that icon with the text, so at 2× it is 40 dp wide, and the fixed start put the right half of the icon into "the outcome's first line" (the reference height of Q013's `garbled_keeps_text_size`) and into the words' colour. The words now start at `max(28, iconEnd)`, where `iconEnd` is the icon's right edge (the first run of 4 empty columns in the icon's rows). At 1× the icon ends before 28, so nothing changes there. Measured on the d5f32d8 builds, 2× outcome line: before the change 30 px (EN) / 28 px (TR); after it 27 / 21, the same as Q013's own run (27 / 21, iconEnd 37). The check's threshold and logic are unchanged; only where the words begin follows the icon U050 made larger.

## By eye (separate from the script counts)

**33 cells looked at** (release screenshots; 7 of them also as sweeps, one screenshot per scroll step, from a separate release-only run on the same builds, scratchpad, deleted), from every group family:

| Family | Cells |
|---|---|
| base | 320 TR Today; desktop TR Labs |
| text-2x | EN Today, EN Labs, EN Timeline; TR Settings (sweep) |
| palettes | Trans phone EN Settings; q010-palette 2× EN note under Matrix |
| sheets | 2× TR Labs field details; 2× TR Medications I took it; 2× EN Settings palettes; 2× EN Today restore from file; 2× EN Settings about; 2× TR Timeline record details (sweep) |
| u041 | 2× TR first run welcome; desktop TR Summary empty |
| u043 | 2× EN Today sleep sheet; 2× TR Today glucose sheet (sweep) |
| q008 / q009 | 2× TR Timeline correction; rail 840 2× TR Timeline; 2× TR Labs date helper |
| u046 | 2× EN Derived technical details; 2× EN Genetics |
| q010-data | 2× TR Genetics with the synthetic file (sweep) |
| q011 | 2× TR guide, preview, Timeline imported record (sweeps); Axolotl TR Timeline imported record |
| q012 | 2× TR ClinVar loaded (sweep); desktop TR ClinVar loaded |
| q013 | 2× EN Import zone row; 2× TR Genetics cut .txt after ClinVar; desktop TR Import garbled row |

What was seen:

- **Icons beside text at 2×** grow and sit in proportion: chip ticks, button icons (Kaydet, Zaman içinde gör), the "?" term links, section icons, the import outcome icon (40 dp). **Icon buttons stay 24 dp**: the order arrows, the glucose sheet's trend and info buttons, the top bar's buttons, the field "+" buttons. Rail and navigation-bar icons stay fixed. PASS.
- **Codes** stay whole: rsIDs, mg/dL, mmol/L, dates and times (2026-12-04 16:25, YYYY-AA-GG SS:DD), DERIVED-BMI-1, MP-CORE-DERIVED-1, glucose.capillary, 128/82 mmHg, f9e33b0/0157b4d. Only codes wider than the line break: URLs at their slashes, the long file name "q010-synthetic-/genome.txt" at 2×, the long SYNTHETIC test line in the preview. PASS.
- **Changed from Q012**: the grown icons (above), and three real problems, listed next.

Notes, not changed (by design or minor):
- About's "GELİŞTİRME"/"DEVELOPMENT" value is drawn small at 2× (a whole word shrunk to its column, U042/U046 as designed).
- The ISO time row in the import preview is drawn at the 0.8 code floor (U050 as designed).
- The Material checkbox ("Bunu ölçmedim") stays a fixed 18 dp box beside 2× text; it is a control, not an icon beside text.
- The glucose sheet's bottom bar text ("Ölçümü kaydet") looked a little smaller than 2×; not measured.
- "SYNTHETIC condition…" is ellipsized in the ClinVar card (one-line card subtitle, as in Q012).

## Findings and fixes

1. **Today, "Explore Human OS" (discovery card): step titles broke inside words at 2× on 320 dp** — "Bir sözlük maddes / ini aç", "Kullanı / m rehbe / rini aç". New since U050: the circle before each step and the arrow after it now grow with the text, so the title's line is narrower. **Fix (c29596d):** the step title and its "visited" line use `WholeWordText` (as Settings' tiles do): words stay whole, at the person's size whenever the longest word fits, else just small enough.
2. **Status chips: a label that wraps got a pill outline**, at 2× a near-circle whose arcs cut across the first and last lines (Today's storage chip "Bu tarayıcıda saklanıyor (silinebilir) · şifresiz (geliştirme)"). Present before U050 at 2×; U050's larger icon made the label wrap sooner. **Fix (c29596d, refined in f9e33b0):** the chip lays its label out for the room it has; on one line it stays a pill, when it wraps the outline is a rounded rectangle (8 dp). The label is drawn with `wholeWordScaler`, so a label word wider than its room is drawn just small enough rather than broken.
3. **About Human OS, "What works on this device": at 2× on 320 dp** the chip beside each capability left a half-width column, and the name, the detail and the chip's label broke inside words ("Anahtar koruma / sı", "Kullanı / labilir", "(geli / ştirme"). Present before U050; the chip's grown icon narrowed the column further. **Fix (f9e33b0):** the chip sits beside the words only when its one-line width and the longest word of the name and detail both fit; otherwise it goes under them. Names, details and section titles use `WholeWordText`.

**Tests** (`human_health_os/test/widget/q014_discovery_and_chip_test.dart`, EN and TR, every font the app offers):
- 1× and 2× at 320x640: the storage chip (one line is a pill; when wrapped, every drawn character lies inside the outline) and the three discovery steps (whole words; the person's size whenever the longest word fits).
- About at 320 dp 1×, 320 dp 2× and a 1440x900 window: the capability section is swept in steps; every text whole, every chip checked as above, and on the wide window each chip still sits beside its capability.
- 1× and 2×: a one-line chip "OK" is a pill.

Failing on the old code (checked before each fix was applied): the chip check at EN and TR 2× (parent of c29596d); the discovery steps at EN and TR 2× (with the chip already fixed); About at EN and TR 320 dp 1× and 2× (c29596d). With the fixes: 12/12 pass.

No existing check was loosened. The shared test helpers were not changed.

## Re-run of the affected cells (f9e33b0)

Fresh development builds of f9e33b0 (same flags; release `fa1645e4…`, debug `b8bdeda6…`), the same four shards plus assembly, `MATRIX_CELLS='^(Today|Timeline|Labs|Settings: about|About)'` (every cell whose page holds a discovery card, a status chip or About), with sweep shots for text-2x 320 EN/TR Today and sheets-text-2x 320 EN/TR Settings: about. Report: `../f9e33b0f3cb0/`.

**182 cells: 168 PASS, 14 FAIL.** The 14 FAILs are all "Timeline: imported record" in the `q011` groups and are an artefact of the cell filter, not of the app: that cell opens the record the earlier "Import: …" cells imported, and the filter left those cells out, so there was no imported record to open ("From the file …" not shown; the disclosure not reached). The `q011` groups were therefore run again on the same f9e33b0 builds with their import cells: two shards (`MATRIX_ONLY` `^q011.* en-US$` and `^q011.* tr-TR$`) and an assembly, all with `MATRIX_CELLS='^(Import|Timeline: imported record)'`. The unfiltered assembly also picked up the `q013` cells whose ids start with "Import". Report: `../f9e33b0f3cb0/q011-rerun/`. **82 cells: 82 PASS, 0 FAIL** (70 `q011` cells, among them all 14 "Timeline: imported record" with `provenance_line_shown` and `expanded_state_read` PASS, plus 12 `q013` import cells). So, after the fixes: every affected cell PASS.

By eye on the sweeps (4 cells): Today 2× EN/TR, the discovery steps are whole ("Bir sözlük / maddesini / aç", "Kullanım / rehberini / aç", "Open / the / usage / guide"; "maddesini" a little smaller, as it is wider than its line at 2×), and the storage chip is a rounded rectangle with every line inside it. About 2× EN/TR: every capability's chip is under its words, each chip one line and a pill, every word whole.

## Checks on the fixes

- Before each code commit: `dart format` (367 files, 0 changed), `flutter analyze` clean, full `TZ=UTC flutter test`: 2016 passed / 1 skipped at the tool commit, 2022 / 1 at c29596d, 2028 / 1 at f9e33b0.
- Invariants unchanged: only layout of text and chips changed; no record, storage, provenance or wording changed.

## Not reached

- Real Android and iOS devices, the native desktop apps (Windows, macOS, Linux), Firefox and Safari, screen readers (TalkBack, VoiceOver, NVDA): not available in this container (`not_tested` in `matrix.json`).
- The encrypted vault: development web builds use the labelled unencrypted development log; vault unlock flows are not in the matrix.
- By eye: 33 of 604 cells; the other 571 were checked by script only. The More sheet's list tiles (same ListTile layout as the discovery card) were not looked at at 2×; the discovery fix's widget (`WholeWordText`) is not applied there.
- The fix re-run covers the cells named above, not a second full matrix.

## Commits

- 0157b4d: tool, import row words start at the grown icon's right edge.
- c29596d: discovery steps whole; a wrapped status chip is a rounded rectangle; test.
- f9e33b0: About capability rows whole, chip under the words when both do not fit; chip label never breaks inside a word; test.
- This report, `matrix.json`/`matrix.md` of both runs and the kept screenshots: the commit that adds this file.

## Kept screenshots

`0157b4dcc6f7/`: 29 release screenshots, one or more per group family (the list above, top of each page). They show the state before the fixes; findings 1–3 lie further down their pages and were seen in sweeps. `f9e33b0f3cb0/`: 5 sweep steps after the fixes (Today 2× TR storage chip and discovery steps, Today 2× EN discovery steps, About 2× TR capabilities). `f9e33b0f3cb0/q011-rerun/`: the 2× TR imported record.
