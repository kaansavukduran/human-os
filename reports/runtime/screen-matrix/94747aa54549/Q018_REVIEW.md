# Q018: screen matrix after the Q017 review fix; tall cards at 2× text

Runs of `tools/flutter_screen_matrix.mjs` on fresh development web builds, made as in Q017: `--release` and `--debug`, `APP_ENV=development`, `--no-web-resources-cdn`, `SOURCE_REVISION=<commit>`, no `APP_VERSION`, built into the scratchpad with `--output`. Chromium 158.0.8127.88 (`/opt/pw-browsers/chromium`), `LANG=C.UTF-8`, a new empty cache directory for each set of builds. Builds and caches were deleted after the runs, so `matrix.json` and `matrix.md` name them by their scratchpad paths. All data is synthetic.

| Run | Commit | Builds (main.dart.js sha256) | Cells | Report |
|---|---|---|---|---|
| Q017 final (for comparison) | 54c4a93 | release `a3682fe8…`, debug `e379f43b…` | 692: 689 PASS, 3 FAIL | `54c4a937036f/` |
| 1. The Q017 cells after the review fix (`17ab815`) | 0436253 (Q017 closed) | release `2c2cc995…` | the release half of `^q017`: 52 cells, every check PASS | not kept (counts below) |
| 2. Full matrix on the final code | 94747aa | release `9b78fa62…`, debug `5985da7a…` | **692: 692 PASS, 0 FAIL** | `94747aa54549/` |

Run 1 ran `MATRIX_ONLY='^q017'` beside the work. Its release groups finished (every Q017 check except the debug-only overflow check is judged there); the debug half was stopped by the session's time limit for a background job, so run 1 is not a full result. Run 2 ran as in Q017: six processes with one `MATRIX_ONLY` regex each (`^(base|text-2x|palette|q010)`, `^(sheets|u041|q009|u046)`, `^(u043|q008)`, `^(q011|q012|q013)`, `^q016`, `^q017`) sharing one `--cache` and `--out`, release then debug, then one unfiltered run on the same commit, builds and cache that wrote `matrix.json`/`matrix.md` from the cache (`ran_at` 2026-12-07T14:53:13Z, working tree clean). No `MATRIX_CELLS`.

## 1. The three "Ayarları aç" cells

| Cell | Q017 (54c4a93) | Run 1 (0436253) | Run 2 (94747aa) |
|---|---|---|---|
| `q017-text-2x\|small-phone\|tr-TR\|Today: weight refused` | FAIL ("Ayarları aç" 248x17) | PASS (28 targets >= 48x48) | PASS (28 targets >= 48x48) |
| `…\|Today: restore damaged file` | FAIL (248x27) | PASS (33 targets) | PASS (33 targets) |
| `…\|Today: restore damaged file again` | FAIL (248x27) | PASS (33 targets) | PASS (33 targets) |

The Q017 review's app-side cause holds: with the discovery card no longer its own semantics container, its rows are in the tree at their full size in Chromium too.

## Script results (run 2)

**692 cells, 692 PASS, 0 FAIL, 0 PASS with NOT TESTED.** Same cells and groups as Q017; no group was added.

| Check | Run 2 | Q017 final |
|---|---|---|
| no_stacked_headings, not_cut_at_list_end, no_page_errors, no_console_errors, no_failed_requests, no_horizontal_scroll, controls_named, no_flutter_overflow, no_flutter_exceptions, heading_visible | 692 each | 692 each |
| theme_applied | 626 | 626 |
| **touch_targets** | **504 PASS + 188 N/A** | 501 PASS + 188 N/A + 3 FAIL |
| no_english_on_tr | 340 | 340 |
| text_scaled_2x | 226 | 226 |
| refused_save_said, refused_save_writes_nothing, refused_save_in_view | 80 each | 80 each |
| dialog_whole | 8 | 8 |
| All other checks (chip_checked 72, title_whole 56, palette_applied 42, rail_in_window 40, …) | all PASS, same counts | all PASS |

In the 24 cells that name the field their line is about, the field was found (`fieldAsked` true and a box) and in view above the line.

## 2. Other tall cards: a widget-tree walk at 2×

The matrix cannot find this fault reliably: its `touch_targets` keeps the largest size a node shows while the page is scrolled, and most of the screens it opens hold no records. So the check is a widget test, `test/widget/q018_semantics_walk_test.dart` (22 cases). At 320x640 and 2× text, in EN and TR, with three SYNTHETIC records of every kind, it walks each screen from the top down in 40 dp steps (as the Q017 review's test does) and at every step checks every tappable control (an ink response with a tap, a switch, checkbox, radio or text field) drawn whole inside the page's view, above the bottom bar: its semantics node (or the node it is merged into) hangs from the root, its rect covers the drawn control within 1 dp, and it is at least 48 tall where the node is not cut by the view's edge. Screens: Today and its Summary, Derived, Phyto and Genetics pages; Timeline; Labs and a lab group; Medications; Nutrition; Activity; Conditions; Preventive; Documents; Learn, the glossary, the body guide and How to; Settings and About.

On 0436253 it found three cards with the discovery card's fault, each the default for `Card`, its own semantics container:

| Card | What the walk saw (2×) | Fix | Cases that fail on the old code |
|---|---|---|---|
| Today's Sleep card | "Add a night" (`sleep-add`) drawn whole in the view, its node not in the semantics tree (EN at 3,960 dp, TR at 3,640 dp scrolled) | `semanticContainer: false` | Today and its tools (EN, TR) |
| A Medications item | "I took it" read 16 dp shorter than drawn (456–520 vs 456–536) mid-view over many steps; "I skipped it" ("Atladım") 47 tall; "Write the plan" not in the semantics tree | `semanticContainer: false` (it was set `true` explicitly; the title keeps its own heading node) | medications (EN, TR) |
| A record area's entry card (Conditions, Preventive, …) | "Correct" read 24 dp tall, drawn 48 (496–520 vs 496–544) | `semanticContainer: false` | conditions (EN), preventive (TR) |

Each fix was checked by putting the old line back alone and running the walk: the cases in the last column fail, the rest pass. With the Q017 review's discovery fix undone, the Today cases fail too ("discovery-settings" not in the tree from 9,400 dp on). Cards already not a container: weight, Your data, discovery, Derived rows, About. Cards still a container that the walk passed: Feeling (Today), the genetics result cards (not reached: no genetics file is loaded in the walk).

Two things the walk first reported were not faults and are handled in the test, not the app: a `Switch` inside a `SwitchListTile` is read as the tile (its node is merged into the tile's, which is 48+ tall), and a 48 dp target around a 40 dp icon button at the window's bottom edge is cut by the edge (it is measured where it is whole).

## 3. Tool change (commit 94747aa)

`refused_save_in_view` now FAILs when a cell names the field its line is about and the field's locator finds no box (Q017 review R-3; before, `!f` counted as seen). The cell's record carries `fieldAsked`, and the detail says "its field NOT found (the locator matched no box)". No other check changed. Checked by a throw-away run (not kept) of `^q017 small-phone en-US$` on run 2's builds with the correction cell's field locator pointed at a name that does not exist: `Timeline: correction refused` → `refused_save_in_view` FAIL, "its field NOT found"; the other cells as before. The tool was restored before run 2's assembly run (working tree clean).

## 4. Low items from the Q017 review

- **R-6:** the stale "undone by Resume" comment in `medications_screen.dart` now names "Follow the plan again".
- **R-2, NOT pinned.** I tried to write a "Stop this plan?" semantics case that fails on the code before Q017 (`f4dddf4`'s lib with today's tests): at 2× in EN and TR, with and without a refused pause first, with a slow store, and with the Stop button put at the view's bottom so the line has to be brought into view. Every variant passed on the old code as well as the new, so none pins the fix, and none was kept. The shared fix stays pinned by the "Entered in error" cases, as the review says. The widget tree does not reproduce the stale place the matrix saw after "Stop this plan?" in Q017.

## By eye (separate from the script counts)

Screenshots of run 2 looked at: the three formerly failing `q017-text-2x` TR Today cells (weight refused, the damaged backup twice), the TR Medications pause and stop refusal lines at 2× (at save), the EN Q016 2× dose refusal sheet, and Today and Medications at 2× (EN, TR). The changed cards draw as before (`semanticContainer` changes only the semantics tree): the refusal lines are whole, in the theme's error colour, under their field or action; dark is the default; no new colours or words. Nothing was found by eye.

## Tests

In `human_health_os` on the final code: `dart format --set-exit-if-changed .` (0 changed), `flutter analyze` (no issues), full `TZ=UTC flutter test`: **2623 passed, 1 skipped, 0 failed (16 min 26 s)**: Q017's 2601 plus the 22 new cases of `q018_semantics_walk_test.dart`.

A matrix PASS is a runtime result for the development web build in Chromium only. Real phones, iOS, Windows, macOS, Firefox, Safari and real screen readers remain NOT TESTED, as listed in `matrix.md`.

## Commits

- `82171c9`: the Sleep, Medications item and record entry cards no longer one semantics node; the walk test; the R-6 comment.
- `94747aa`: the tool's R-3 change.
- The commit that adds this report, `matrix.json`, `matrix.md`, the kept screenshots and the `docs/DESIGN.md` Q018 section. It also corrects two comments (the Medications card's and the walk test's header: "Write the plan" was dropped from the tree, not read short); comments only, so the code the matrix ran is unchanged.

## Kept screenshots

- `q017-text-2x_small-phone_tr-TR_Today-weight-refused.png`: a cell that failed in Q017 ("Ayarları aç" 248x17), now PASS.
- `q017-text-2x_small-phone_tr-TR_Today-restore-damaged-file-again.png`: the second formerly failing restore cell, now PASS.
- `q017-text-2x_small-phone_tr-TR_Medications-stop-refused_at-save.png`: "Stop this plan?" refused at 2× TR, in a Medications card that is no longer one semantics node.
