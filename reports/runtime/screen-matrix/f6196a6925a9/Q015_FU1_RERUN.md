# Q015 FU-1: re-run after "words at the person's size, only the file name smaller"

Addendum to `Q015_REVIEW.md` (same folder). FU-1 was decided by the orchestrator (recorded in `docs/DESIGN.md`, "Q015"): on a line that names a file, the words keep the person's text size; only the file name, a code, may drop to its 0.8 floor and break at its own `_ - .` and spaces. Neither `text_scaled_2x` nor U051's file-name rule was loosened. `tools/flutter_screen_matrix.mjs` was not changed.

## Method

As in `Q015_REVIEW.md`: fresh development web builds of each commit (`--release` and `--debug`, `APP_ENV=development`, `--no-web-resources-cdn`, `SOURCE_REVISION=<commit>`, no `APP_VERSION`, built into the scratchpad with `-o`), Chromium 153.0.8010.12 (`CHROME_EXECUTABLE=/opt/pw-browsers/chromium`), `LANG=C.UTF-8`, a new empty cache directory per set of builds, working tree clean (`working_tree_dirty: false`). Groups re-run: every group of `q010-data`, `q011`, `q012` and `q013` (all their viewports, their 2× groups, the 1× groups `text_scaled_2x` compares with, and the q011 palettes): 32 groups, 130 cells, each in release then debug. Four `MATRIX_ONLY` shards (`^q010-data[ -]`, `^q011[ -]`, `^q012[ -]`, `^q013[ -]`) sharing one cache and one output folder, then one assembly run with `^(q010-data|q011|q012|q013)[ -]` on the same builds and cache. No `MATRIX_CELLS`: every import step that creates records ran. Builds and caches were deleted afterwards.

## Runs

| Run | Commit | Builds (main.dart.js sha256) | Cells | Report |
|---|---|---|---|---|
| A. FU-1 implemented | 1313486 | release `8e37f558…`, debug `9b3f761c…` | 130: 129 PASS, 1 FAIL | `../131348634e73/` |
| B. after fix 1 | 3b66299 | release `4267b850…`, debug `6451c6d9…` | stopped part way: q013 1× preview 2 FAIL (EN, TR) | not kept |
| C. after fix 2 | 6b9616e | release `176b5a4d…`, debug `625c7fc1…` | 130: 128 PASS, 2 FAIL | `../6b9616ea5003/groups/` |
| **D. after fix 3** | **786fc8b** | release `e1ac5ad0…`, debug `52a8e867…` | **130: 130 PASS, 0 FAIL, 0 NOT TESTED** | `../786fc8b7fead/groups/` |
| E. full matrix | 786fc8b | the same builds and cache | **604: 604 PASS, 0 FAIL, 0 PASS with NOT TESTED** | `../786fc8b7fead/` |

Run A's first shard regex left out the two 2× groups `q010-data-text-2x` and `q012-text-2x`; they were run as two more shards on the same builds and cache before the assembly, so its report holds all 130 cells.

## The six FAILs of FU-1: all PASS

`text_scaled_2x` (at least 1.6× the 1× height per line), run D:

| Cell | Q015 run 2 (68df128) | Run D (786fc8b) |
|---|---|---|
| q010-data-text-2x EN Genetics: synthetic file | ×1.54 FAIL | 25.4 → 44.2 px, **×1.74** |
| q010-data-text-2x TR Genetics: synthetic file | ×1.54 FAIL | 25.4 → 45.9 px, **×1.81** |
| q010-data-text-2x EN Plant chemicals: synthetic file | ×1.55 FAIL | 21.2 → 37.0 px, **×1.75** |
| q010-data-text-2x TR Plant chemicals: synthetic file | ×1.55 FAIL | 21.2 → 37.0 px, **×1.75** |
| q011-text-2x EN Timeline: imported record | ×1.58 FAIL | 16.9 → 32.9 px, **×1.95** |
| q011-text-2x TR Timeline: imported record | ×1.58 FAIL | 16.9 → 32.9 px, **×1.95** |

All 30 `text_scaled_2x` cells of these groups PASS (the import summary EN/TR ×1.94). The ratio stays under the full-size ×1.94 on the Genetics and Plant chemicals lines because their lines that hold only the name are drawn at the name's 0.8 (kept screenshots: `../131348634e73/q010-data-text-2x_small-phone_tr-TR_Genetics-synthetic-file.png`, "q010-synthetic-genome." and "txt" smaller, "dosyasından okundu" at the person's size).

## What the re-runs found, and the fixes (import page)

1. **Run A: after "Add" the summary was under the top bar** (q011-text-2x EN Import: summary, `text_scaled_2x` ×0.73 on the clipped summary, 24.7 px of 131.6 visible; screenshot `../131348634e73/q011-text-2x_small-phone_en-US_Import-summary.png`). The page jumped to the top once, in the frame after the summary was built; the lazy list then laid out its first rows with their real heights and corrected the offset by 128 px (traced with a debug build in the browser). The longer "from the file" line of FU-1 made the correction visible; the widget test shows the same fault on the code before Q015 (c600a5f) in the test font. **Fix 1 (3b66299):** look again in the next frames.
2. **Run B: fix 1 took the person's first scroll back to the top.** With no frame pending, the second look waited for the next frame, which was the first scroll of the preview (q013 1× preview: `times_rows_read` and `zone_note_whole` FAIL, EN and TR). **Fix 2 (6b9616e):** each look asks for the next frame. Run B was stopped once this was seen.
3. **Run C: with the page truly at its top after Cancel, "Nothing was saved." was below the window at 2×** (q011-text-2x Import: cancel, EN and TR, `cancel_writes_nothing`: notice at 836 px, "Choose a file" not offered; screenshot `../6b9616ea5003/groups/q011-text-2x_small-phone_en-US_Import-cancel.png`, taken after the tool's sweep). In every earlier run it had passed only because the faulty jump left the page part way down, by chance. **Fix 3 (786fc8b):** no jumping at all: each step the person moves to gets a new scroll view, laid out from its first row (counted, because "No file chosen" brings the guide back within one frame); back on the guide with a notice, the notice comes first with "Choose a file" right under it, then the introduction. Run D: notice at 220–286 px (EN) and 208–315 px (TR), in view, "Choose a file" offered.

## Tests (EN and TR, 320 dp, 1× and 2× text, every bundled font)

- `human_health_os/test/widget/q015_file_name_sizes_test.dart` (16 tests): Genetics "Read from …", the Plant chemicals line, the Timeline's "From the file …", the import page's "File:" line and summary, with the matrix's synthetic names and longer ones. Each character of prose at the person's size wherever its words fit the line (150 of 152 lines checked so; the other two hold a word of prose wider than the line at the person's size), each character of the name at 0.8 or more and never larger than the words, the name broken only at its own points, the screen reader given the plain text. **On the code before (c600a5f): all 16 fail.**
- `human_health_os/test/widget/q015_import_summary_top_test.dart` (10 tests): the summary below the top bar after "Add" (2× tests **fail at c600a5f and at 1313486**), the person's first scroll of the preview stays (**fails at 3b66299**), "Nothing was saved." and "Choose a file" in view after Cancel (2× tests **fail at 6b9616e**).
- Changed helpers, no check loosened: `expectCodeShown` reads the code's own size (the paragraph may hold two sizes); `findWritten` ignores invisible word joiners.
- Before each commit, in `human_health_os`: `dart format --set-exit-if-changed .` 0 changed; `flutter analyze` no issues; full `TZ=UTC flutter test`: 2087 passed, 1 skipped (1313486); 2091 / 1 (3b66299); 2093 / 1 (6b9616e); 2097 / 1 (786fc8b).

## Not reached

- Real devices, other browsers, screen readers: as in `Q015_REVIEW.md`. The two sizes in one line were read by the screen reader only in widget tests.
- By eye: only the kept screenshots above and the probe screenshots of the import page; no new by-eye pass over fonts other than the matrix's device font.
- Run E is the third full matrix (four `MATRIX_ONLY` shards, then one assembly run with `.` on the same builds and cache, `ran_at` 09:22:36 UTC): every check of every cell PASS, against 598 PASS / 6 FAIL in Q015 runs 1 and 2. Its `not_tested` list (devices, native desktop apps, Firefox, Safari, TalkBack, VoiceOver, NVDA) is unchanged.
- The encrypted vault: development web builds only, as in `Q015_REVIEW.md`.

## Kept screenshots

- `../131348634e73/` (run A): 2× TR Genetics, 2× EN Plant chemicals, 2× EN Import summary (under the top bar), 2× TR Timeline imported record.
- `../6b9616ea5003/groups/` (run C): 2× EN Import cancel (notice below the window), 2× EN Import summary.
- `../786fc8b7fead/groups/` (run D): 2× TR Genetics, 2× EN Plant chemicals, 2× TR Timeline imported record, 2× EN Import summary, 2× EN and TR Import cancel. The other screenshots of runs A, C, D and E were deleted; `matrix.json` and `matrix.md` of each are kept.
