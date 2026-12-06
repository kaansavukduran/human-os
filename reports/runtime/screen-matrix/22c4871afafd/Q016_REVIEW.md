# Q016: full screen matrix after I003, S003 and U052 (saves that tell the truth)

Runs of `tools/flutter_screen_matrix.mjs` on fresh development web builds. Each build was made with `--release` and with `--debug`, using `APP_ENV=development`, `--no-web-resources-cdn` and `SOURCE_REVISION=<commit>`, and **without `APP_VERSION`**. They were built into the scratchpad with `-o`. The browser was Chromium 153.0.8010.12 (`/opt/pw-browsers/chromium`) with `LANG=C.UTF-8`. Each set of builds got a new, empty cache directory. The working tree was clean in both full runs (`working_tree_dirty: false`). The builds and caches were deleted after the runs, so `matrix.json` and `matrix.md` name them by their scratchpad paths. All data is synthetic.

| Run | Commit | Builds (main.dart.js sha256) | Cells | Report |
|---|---|---|---|---|
| 1. Baseline: full matrix, tool as of U052 | 922dd3c (U052 closed) | release `961895a2…`, debug `b86c475d…` | 604: 604 PASS, 0 FAIL | not kept (counts below) |
| 2. Full matrix with the Q016 cells, after the fixes | 22c4871 | release `c16d208a…`, debug `5dbd7bc4…` | **640: 640 PASS, 0 FAIL** | `22c4871afafd/` |

Between the two runs there were development runs on a scratch build, filtered to `^q016(-text-2x)? small-phone (tr-TR|en-US)$`, release only. Those runs found the faults below and tested the tool changes. They were checks, not matrix results, and no report from them was kept.

## How it ran

- **Shards and assembly, as in Q014/Q015.** Processes ran in parallel with one `MATRIX_ONLY` regex each, sharing one `--cache` and one `--out` directory. Each ran its groups in release, then in debug. Then one unfiltered run on the same commit, builds and cache wrote the single `matrix.json`/`matrix.md`, with every group-run taken from the cache.
  - Run 1 used four shards: `^(base|text-2x|palette|q010)`, `^(sheets|u041|q009|u046)`, `^(u043|q008)` and `^(q011|q012|q013)`. Its assembly finished at 22:21 UTC on 5 December.
  - Run 2 used the same four plus a fifth shard, `^q016`. Its assembly finished at 01:57 UTC on 6 December (`ran_at`).
- **No `MATRIX_CELLS`.** Every import step that creates records ran. Every 1× group that a 2× group is compared against ran in the same run, so `text_scaled_2x` was measured in all 200 cells that have it.

## Script results

**Run 2 (22c4871): 640 cells, 640 PASS, 0 FAIL, 0 PASS with NOT TESTED.** Run 1 (922dd3c) had 604 cells, 604 PASS. The 36 new cells are the Q016 cells. Every other cell passes as it did in run 1.

| Check | Run 2 | Run 1 |
|---|---|---|
| heading_visible, no_stacked_headings, not_cut_at_list_end, no_page_errors, no_console_errors, no_failed_requests, no_horizontal_scroll, controls_named, no_flutter_overflow, no_flutter_exceptions | 640 each | 604 each |
| theme_applied | 574 | 538 |
| touch_targets | 452 PASS + 188 N/A | 416 + 188 |
| no_english_on_tr | 314 | 296 |
| text_scaled_2x | 200 | 182 |
| **refused_save_said, refused_save_writes_nothing, refused_save_in_view** (new) | **36 each** | — |
| All other checks (chip_checked 72, title_whole 56, palette_applied 42, rail_in_window 40, …, garbled_keeps_text_size 6) | all PASS, same counts | all PASS |

## The new cells: a save the browser's store refuses

Groups `q016` (320x640, 1×) and `q016-text-2x` (320x640, browser font 32 px, compared against `q016`), each in EN and TR. That is 4 groups of 9 cells, run in release and in debug:

- the import (`Import: nothing saved`, after the synthetic `q011-synthetic-measurements.csv`);
- the Activity, Conditions and Nutrition sheets;
- the feeling check-in on Today;
- the Medications item, plan and dose sheets;
- a plan's "Pause the plan" (its message is a snack bar).

**How the state is reached, without injecting anything.** The development web build stores its log in localStorage. Right before the save, the tool fills the page's localStorage with synthetic filler keys (`q016-fill-*`) until the browser itself refuses 64 more characters (its own `QuotaExceededError`). Then it saves as a person does. Nothing in the app is changed, and the release build carries no fault hook. After the save, the filler keys are removed.

| Check | What it requires |
|---|---|
| refused_save_said | The store was full. The page says so in its own words, read whole. On the import page this is I003's "Nothing was saved (CODE). …" with a stable code. Elsewhere it is the VAULT_WRITE_FAILED text "Not saved: the storage could not take this entry; it may be full. Nothing was written, …" / "Kaydedilmedi: …". The unknown-outcome SAVE_FAILED text ("may not be saved … if it later shows up twice") is not accepted for a write known not to have happened. |
| refused_save_writes_nothing | The stored log is identical before and after. The page still offers to save: the sheet is open with its Save, the import still shows "Add 4 measurements" and no summary, and the plan still offers "Pause the plan". |
| refused_save_in_view | 1 s after the press, before the tool scrolls, the line lies wholly in view. That means below the window top (a sheet) or the bottom of the page's top bar, and above the sheet's pinned Save bar, the bottom bar (the snack bar ends at its top), or the window bottom (the import page). Its box must be as tall as the whole line. A screenshot of that moment is kept (`…_at-save.png`). |

All 36 cells pass all three checks in run 2.

## Not reached in a web build (not faked, not in the matrix)

- **"Still saving", "Saving stopped", "Not confirmed" and `STORAGE_STOPPED`.** These need a write that hangs or whose outcome is unknown. localStorage writes synchronously and either succeeds or throws, so the 2 s / 20 s storage bounds never trip on the web.
- **The "Waiting for the disk" gate, the app lock and "Preparing the new passphrase…".** The web build keeps no vault: development web uses the labelled plaintext log, and non-development web is memory only.
- **The SAVE_FAILED wording (outcome unknown) on the five screens.** A refused localStorage write is known not to have happened, so after fix 1 it says VAULT_WRITE_FAILED. No web path leaves the outcome unknown.

These states remain covered by the widget and unit tests of S003/U052 (fake slow and failing sinks). They were not runtime-tested here.

## Findings and fixes (commit 22c4871)

The first development runs of the new cells, on the code at 922dd3c, failed every cell. Three real faults:

| # | Fault (seen at 922dd3c) | Fix | Test that fails on the old code |
|---|---|---|---|
| 1 | The browser's refusal went through uncoded. The import said **"Nothing was saved (JSObject)"**. The five screens said SAVE_FAILED ("this entry may not be saved … if it later shows up twice"), though nothing was written. The repository took the refused line for one cut short, so the next save first wrote an **empty line** into the store. | `SlotLogSink` turns a refused `set` into `StorageWriteRefused('VAULT_WRITE_FAILED')`. A key-value store keeps its old value when a write fails, as the desktop file's batch write does (I003). New EN/TR words for VAULT_WRITE_FAILED (`strings.dart`). | `test/data/q016_slot_refused_test.dart`: three refused saves leave the store unchanged, then exactly one line once there is room. `test/widget/q016_full_store_test.dart`: the exact text on every sheet and on the import. |
| 2 | The line about the failed save appeared **below the view**, so pressing Save seemed to do nothing. At 1× on 320 dp this happened on Conditions, Nutrition and the Medications item sheet; at 2× it happened on every sheet and on the import page. | `InViewWhenShown` (`sheet_parts.dart`) wraps the save line on Activity, Conditions, Nutrition, the feeling check-in, the Medications sheets and the import notice. After the frame it appears in, it calls `Scrollable.ensureVisible` (keep visible at end, then at start), with no animation and no change of focus. An error on a field still brings its field into view (G-73). | `q016_full_store_test.dart`: in view within the sheet's or page's viewport at 320x640, 1× and 2×, EN/TR. |
| 3 | By eye at 2× TR, the import notice's code broke **inside a word**: "(VAULT_WRITE_FAIL / ED)". | The notice's code is laid out as a file name (`WholeWordText(fileName:)`, Q015 FU-1). The words keep the person's size, the code may shrink to 0.8 and breaks only after its own `_`, and the notice is read out without break marks. | `q016_full_store_test.dart` (`expectCodeBrokenOnlyAtItsMarks`): no line ends between two capitals or digits of the code. The semantics label is the plain text. |

Each fix was shown to be needed on its own. With only fix 1, 27 of the 34 widget tests fail (on view). With only fix 2, all 34 fail (on text). With fix 3 reverted, the 4 import tests at 2× fail. On the full old code, all 34 fail and so does the data test. The two I002 data tests (`i002_import_save_test`, `i002_review_save_test`) expected "any `StateError`" from a refused batch. They now expect `StorageWriteRefused` with code `VAULT_WRITE_FAILED`, which is stricter. The rest of each test, including that the store is unchanged, the open tail is closed by the next batch and the records are read back, is unchanged and passes. The design record is the new `## Q016` section of `docs/DESIGN.md`.

## Tool changes (all in `tools/flutter_screen_matrix.mjs`, commit 22c4871), and why

No existing check was made looser. The new code:

1. **Adds the Q016 groups, cells and checks.** Q016 names this and the method above. A 2× group without its 1× group still fails the file's own guard.
2. **Measures the Q016 lines on their semantics node, not on the text span inside it.** Flutter's web engine draws a leaf's label as a `<span>` that it scales by CSS to roughly fit the node (`label_and_value.dart`, `SizedSpanRepresentation`: it measures the unwrapped text, rounded). On the dev runs, a refused-save line whose glyphs ended 3 px above the sheet's divider (read from the screenshot's pixels) had a span box 4 px (1×) to 7 px (2×) below it. The import notice at 2× had a span 436 px tall before the reveal and 45 px after. The node's box is the line's laid-out rect. This only applies to the Q016 cells.
3. **Takes a page's top as the bottom of its top bar, not a fixed 56 px.** At 2× the import page's title wraps to about 190 px, so 56 px would have counted a line hidden under the bar as in view. This is stricter.
4. **Takes the line's whole height as the tallest box seen while the list is moved through it in 40 px steps.** The reveal's own top is 64 px, so on that page a notice clipped by the tall bar "passed" as revealed (the dev run read 44 px for a 384 px notice). A clipped box is never taller than the line, so this is stricter. The tool then scrolls back to the position at the save, so the cell's screenshot and theme check see what the person saw.
5. **Judges the snack bar while it is shown.** "Pause the plan" answers in a snack bar, which leaves after its 4 s (SnackBar's default) and cannot be scrolled back to. Its `heading_visible` uses the box seen 1 s after the press, and its `text_scaled_2x` uses the lines measured then, by line pitch: the top of the first line to the top of the last, divided by the lines between them. The pitch is used because the snack bar's 14 px padding above and below would otherwise weigh as much as a line in a three-line box. Its in-view limit is the bottom bar's top with no slack, which is stricter than the 2 px the other targets get.
6. **`theme_applied` knows the theme's `surfaceContainerHighest`** (`#223234` dark, `#e8eded` light, from `human_os_theme.dart`), the import notice's box. At 2× on 320 dp the "Nothing was saved" notice fills about half the window, so it is the most common colour there. The rule itself is unchanged: the most common colour must be a surface of the wanted theme, and that theme's surfaces must cover at least 25 %. **Each pixel now counts once for its theme's share**, however many tokens it is near. Before, a pixel near two tokens counted twice; `#223234` under the scrim is within 3 of the surface itself. This is stricter. Every cell that passed in run 1 passes again (538 → 538 + 36).

## By eye (separate from the script counts)

69 screenshots, looked at by eye. No new finding beyond fault 3, which was found this way on a dev run, fixed, and checked again here.

- **36: every Q016 at-save screenshot** (`q016*_at-save.png`), the moment 1 s after the press, EN and TR, 1× and 2×.
  - Each failure line is whole and readable, below the last field and above Save and Cancel (or the bottom bar for the snack bar), with nothing cut by the divider.
  - The 2× notice keeps `VAULT_WRITE_FAILED` on one line, slightly smaller, as the file-name rule allows.
  - The snack bar ends right above the bottom bar.
  - One observation, not a fault: on the Medications sheets the line is drawn in `FieldError`'s smaller body style (U037), so at 2× it is smaller than on the other sheets. `text_scaled_2x` shows it still scales 2.00×.
- **33: one random 320 dp screenshot (desktop or rail where a family has no phone size) from each of the other group families.** The families are base, text-2x, the three palettes, sheets, sheets-text-2x, u041, u041-text-2x, u043, u043-light-2x, u043-text-2x, q008, q008-rail, q008-rail-text-2x, q008-text-2x, q009, q009-text-2x, u046, u046-text-2x, q010-data, q010-data-text-2x, q010-palette, q010-palette-text-2x, q011, q011-text-2x, the three q011 palettes, q012, q012-text-2x, q013 and q013-text-2x.
  - Nothing cut, overlapped or in the wrong language.
  - About shows "Version unknown" (no `APP_VERSION`, as built) and source revision `22c4871afafd`.

## Tests

In `human_health_os`, before the commit: `dart format --set-exit-if-changed .` (0 changed), `flutter analyze` (no issues) and the full `TZ=UTC flutter test`: **2258 passed, 1 skipped, 0 failed**. 35 of these are new: 34 widget tests in `q016_full_store_test.dart` and 1 in `q016_slot_refused_test.dart`.

A matrix PASS is a runtime result for the development web build in Chromium only. Real phones, iOS, Windows, macOS, Firefox, Safari and screen readers remain NOT TESTED, as listed in `matrix.md`.

## Commits

- `22c4871`: the three fixes, their tests, the `docs/DESIGN.md` Q016 section, and the tool's Q016 cells and changes.
- The commit that adds this report, `matrix.json`, `matrix.md` and the kept screenshots.

## Kept screenshots

- `q016-text-2x_small-phone_tr-TR_Import-nothing-saved_at-save.png`: the import notice at 2× TR, in view, with its code whole (fixes 1–3).
- `q016-text-2x_small-phone_en-US_Conditions-save-failed_at-save.png`: a long sheet at 2× EN, with the line brought above Save (fix 2).
- `q016-text-2x_small-phone_tr-TR_Medications-pause-failed_at-save.png`: the snack bar at 2× TR, above the bottom bar.
- `q016_small-phone_en-US_Nutrition-save-failed_at-save.png`: 1× EN, a sheet that was below the view before fix 2.
