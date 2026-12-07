# Q017: full screen matrix after S004 and U053–U056 (refusal lines, field errors, dialogs)

Runs of `tools/flutter_screen_matrix.mjs` on fresh development web builds. Each build was made with `--release` and with `--debug`, using `APP_ENV=development`, `--no-web-resources-cdn` and `SOURCE_REVISION=<commit>`, and **without `APP_VERSION`**. They were built into the scratchpad with `--output`. The browser was Chromium 158.0.8127.88 (`/opt/pw-browsers/chromium`) with `LANG=C.UTF-8`. Each set of builds got a new, empty cache directory. The builds and caches were deleted after the runs, so `matrix.json` and `matrix.md` name them by their scratchpad paths. All data is synthetic.

| Run | Commit | Builds (main.dart.js sha256) | Cells | Report |
|---|---|---|---|---|
| 1. Baseline: full matrix, tool as of U056 plus the Q017 groups in progress | f4dddf4 (U056 closed) | release `c6a119b3…`, debug `00679b59…` | 640 (Q016 tool): 638 PASS, 2 FAIL | not kept (counts below) |
| 2. Full matrix with the Q017 cells, after the fixes | 54c4a93 | release `a3682fe8…`, debug `e379f43b…` | **692: 689 PASS, 3 FAIL** | `54c4a937036f/` |

Run 1's `working_tree_dirty` is true: the Q017 tool was being written beside it (its new groups were not yet in the file that ran). Run 2's working tree was clean. Between the two runs there were development runs on scratch builds, filtered to `^q017(-text-2x)? small-phone (tr-TR|en-US)$` (and the Q016 dose cell), release and debug. They found the faults below and tested the tool changes; they were checks, not matrix results, and no report from them was kept.

## How it ran

- **Shards and assembly, as in Q014–Q016.** Six processes ran in parallel with one `MATRIX_ONLY` regex each, sharing one `--cache` and one `--out` directory: `^(base|text-2x|palette|q010)`, `^(sheets|u041|q009|u046)`, `^(u043|q008)`, `^(q011|q012|q013)`, `^q016` and `^q017`. Each ran its groups in release, then in debug. Then one unfiltered run on the same commit, builds and cache wrote the single `matrix.json`/`matrix.md`, with every group-run taken from the cache (`ran_at` 2026-12-07T11:43:44Z).
- **No `MATRIX_CELLS`.** Every 1× group that a 2× group is compared against ran in the same run, so `text_scaled_2x` was measured in every cell that has it.

## Script results

**Run 2 (54c4a93): 692 cells, 689 PASS, 3 FAIL, 0 PASS with NOT TESTED.** The 52 new cells are the Q017 cells; 49 pass, and the 3 FAILs are the "Ayarları aç" touch target below (found, not fixed). Every one of the other 640 cells passes, including the 2 Q016 cells that failed in run 1.

| Check | Run 2 | Run 1 |
|---|---|---|
| no_stacked_headings, not_cut_at_list_end, no_page_errors, no_console_errors, no_failed_requests, no_horizontal_scroll, controls_named, no_flutter_overflow, no_flutter_exceptions | 692 each | 640 or 638 (the 2 cells that did not reach their save: NOT TESTED or not reported) |
| heading_visible | 692 | 638 + 2 FAIL |
| theme_applied | 626 | 574 |
| **touch_targets** | **501 PASS + 188 N/A + 3 FAIL** | 450 + 188 N/A + 2 NOT TESTED |
| no_english_on_tr | 340 | 313 |
| text_scaled_2x | 226 | 198 + 2 NOT TESTED |
| refused_save_said, refused_save_writes_nothing, refused_save_in_view | 80 each (36 Q016 + 44 Q017) | 34 + 2 FAIL each |
| **dialog_whole** (new) | **8** | — |
| All other checks (chip_checked 72, title_whole 56, palette_applied 42, rail_in_window 40, …, garbled_keeps_text_size 6) | all PASS, same counts | all PASS |

The FAIL cells: `q017-text-2x|small-phone|tr-TR|Today: weight refused` ("Ayarları aç" button 248x17), `…|Today: restore damaged file` and `…|Today: restore damaged file again` (248x27).

## Run 1 (baseline, f4dddf4)

640 cells, 638 PASS, 2 FAIL. Both are `q016-text-2x` "Medications: dose save failed" (EN and TR): the cell could not press "I took it" (`locator.click: Timeout 10000ms exceeded`), so `heading_visible` and the three `refused_save_*` checks failed. Its cause is fault 4 below (a refusal line rebuilt by the lazy list pulled the page 2,200 px away from the button). In Q016's run 2 at 22c4871 the same cell passed; the U053–U056 changes made the Medications page a lazy list with keyed refusal lines, which is where the fault came from.

## The new cells

Groups `q017` (320x640, 1×) and `q017-text-2x` (320x640, browser font 32 px, compared against `q017`), each in EN and TR: 4 groups of 13 cells, run in release and in debug. The cells run in order, each from the state the one before left:

- **Today, weight card:** refused (store full, as Q016) and the unknown outcome (`SAVE_FAILED`).
- **Activity, time error** ("25:99") and the **measurement sheet's "greater than 0"** error: the long field errors at 2× on 320 dp.
- **Timeline correction:** refused and the unknown outcome; then **"Entered in error"**: its dialog (2×) and its refusal.
- **Medications:** the pause refusal line; **"Stop this plan?"**: its dialog (2×) and its refusal.
- **Your data:** restoring a SYNTHETIC damaged backup file, then again (the card's refusal, twice).

**How the unknown outcome is reached.** A localStorage write either succeeds or throws (refused, Q016), so no web path leaves the outcome of a write unknown. The tool makes the browser's next read of the app's key (`hhos.vault.v1`) during the save throw once: a SYNTHETIC `DOMException` from `Storage.prototype.getItem` in the page, set from the test tool, not from the app. The save then cannot tell whether its line landed and answers `SAVE_FAILED` ("Storage failed: this entry may not be saved. Try again; if it later shows up twice, mark one copy entered in error."). The release build carries no fault hook. This is a synthetic fault, not a real browser fault.

| Check | What it requires |
|---|---|
| refused_save_said, refused_save_writes_nothing, refused_save_in_view | As in Q016, with the words each state must say: `VAULT_WRITE_FAILED` for a refusal, `SAVE_FAILED` for the unknown outcome, the field's own error for a field error, the damaged-file words on Your data. A line under a field also needs its field in view above it, where both fit. |
| dialog_whole (new) | A confirming dialog ("Entered in error", "Stop this plan?"), opened as a person opens it: its title, explanation, Cancel and confirming button are each one semantics node with the whole words, and the confirming button can be scrolled into the window. Where the lines break is judged by eye and by the widget tests (the web build draws text on a canvas). |

Not reached in a web build, as in Q016: "Start a new vault?" (the web build keeps no vault; its wrap at 2× is covered by `q017_dialog_whole_words_test.dart` only), "Still saving", "Saving stopped" and `STORAGE_STOPPED` (localStorage never hangs).

## Findings and fixes

| # | Fault (seen at f4dddf4) | Fix | Test that fails on the old code |
|---|---|---|---|
| 1 | A Timeline correction's refusal was brought into view a frame after it appeared; then the value field above it shrank when its helper text finished fading (167 ms) and the line moved back out of view (36 dp left at 1×). | `InViewWhenShown` keeps the line in view for 600 ms after it is shown, unless the person scrolls; a `FieldRefusal` names its field so the field and its line are shown together where both fit. | `q017_refusal_in_view_test.dart`: glucose correction refused, 1× and 2×, EN and TR. |
| 2 | The line under "Entered in error" and after "Stop this plan?" joined the semantics tree with a stale place once the dialog closed (84 dp below the drawn line, cut to 16 dp). | U056's semantics refresh runs on every kept frame. | `q017_refusal_in_view_test.dart`: the "Entered in error" and "Stop this plan?" semantics cases. |
| 3 | Medications is a lazy list: items added above a plan whose pause was refused dropped its card; rebuilt, its line was "shown" again and pulled the page 2,200 px (run 1's 2 FAILs). | The line keeps its card alive (`AutomaticKeepAliveClientMixin`); `EntryList.itemKey` / `RecordAreaScreen.entryKey` find an entry by identity when entries are added above it. | "a refusal line built again by a lazy list does not move the page" (fails on the old code: step 69 moved 4200→6426 px). |
| 4 | Save correction with nothing changed answered "Nothing to change." under the value field, 400 px (1×) to 2,000 px (2×) above Save; Save seemed to do nothing. | The correction brings a field error into view with focus (`FieldFocus`, G-73), as the entry sheets do. | "a correction's field error is brought into view with its field", 1× and 2×. |
| 5 | Dialog titles, explanations and buttons ("Entered in error", "Delete", "Stop this plan?", "Start a new vault?") were plain `Text` because `AlertDialog` asks for intrinsic widths; at 2× they broke inside words ("Stop this plan\|?", "stop\|ped"). | `WholeWordText` answers intrinsic sizes as a plain text would (`TextIntrinsics`); the dialogs use it. | `q017_dialog_whole_words_test.dart`: the six wrap cases (EiE, Stop, Start-new; EN and TR at 2×). |
| 6 | "Stop this plan?" named a "Resume" ("Sürdür") button the plan does not have (found by eye). | It names "Follow the plan again" / "Plana yeniden başla". | `q017_dialog_whole_words_test.dart`: "Stop this plan? names the button that brings the plan back". |

The design record is the new `## Q017` section of `docs/DESIGN.md`. The existing test `u055_status_wraps_test.dart` compared dialog text with `find.text`; with `WholeWordText` the text carries break marks, so it now compares the text as written (`asWritten`/`findWritten`, as U051's tests do). It is no looser: the same words must be there whole.

## Found and NOT fixed

- **"Ayarları aç" at 2× in Turkish (3 `touch_targets` FAILs in run 2).** After a refusal on the Today page (weight refused, restore damaged file, and again), the discovery card's "Ayarları aç" row is drawn whole (80 px, see the screenshots), but its semantics node is only ever seen 17–27 px tall, at the bottom bar's edge. It reproduces on f4dddf4's build, so it is not caused by Q017. Marking the whole page for a semantics update once the line settled did not change it (tried and reverted). It looks like a stale semantics geometry inside Flutter's web engine or framework, like U056's stale clip. The check was not loosened; the cells stay FAIL. Left for a follow-up.

## Tool changes (all in `tools/flutter_screen_matrix.mjs`, commit 54c4a93), and why

No existing check was made looser.

1. **Adds the Q017 groups, cells and the `dialog_whole` check**, and the synthetic `getItem` fault for the unknown outcome (above).
2. **Finds lines inside the semantics host.** Flutter web copies a live region's words into its announcement host, outside any semantics node; a page-wide text locator could match that copy, whose box is not the line's. Lines are now looked for under `flt-semantics-host` only.
3. **Taps a field inside its box.** At 2× a text field's semantics node includes its helper or error text below the box; a tap in the node's centre landed on the helper and did not focus the field. The tool taps 28 px below the node's top (or its middle when shorter).
4. **The Q016 "pause failed" cell is judged as a line**, as U055 made it (no longer a snack bar).
5. **A dialog's confirm button is not revealed against the page's bottom bar** (`inDialog`): the bar lies under the dialog's scrim, and the cell has already brought the button into the window.
6. **Restoring twice looks for the card's line down, then up**, since at 2× the restore button lies below the line it answers with.
7. **The persistent snack bar is closed** as a person would, before the next cell.

## By eye (separate from the script counts)

More than 70 screenshots of run 2 and of the development runs, looked at by eye, focused on the changed screens:

- every Q017 at-save and dialog screenshot at 2× in TR and the 1× EN ones (correction refused and unknown outcome, "Entered in error" dialog and refusal, "Stop this plan?" dialog and refusal, pause refusal line, weight refused and unknown outcome, Activity time error, the measurement error, the damaged backup twice);
- the Q016 2× Medications dose and pause cells (fault 3);
- Today, Timeline, Medications and Settings at 2× TR, and a sample from `sheets`, `sheets-text-2x`, `q009-text-2x`, `q010-data-text-2x` and the palettes.

Each refusal or error line is whole, readable and in view with its field above it, in the theme's error colour (about the save, never about a health value). The dialogs wrap between words; dark is the default; no new colours. Fault 6 (the "Resume" wording) was found this way. The only defect still seen is the "Ayarları aç" semantics box above, which is not visible on screen.

## Tests

In `human_health_os`, before the report commit: `dart format --set-exit-if-changed .` (0 changed), `flutter analyze` (no issues) and the full `TZ=UTC flutter test`: **2597 passed, 1 skipped, 0 failed (16 min 9 s)**. 24 of these are new: 16 in `q017_refusal_in_view_test.dart` and 8 in `q017_dialog_whole_words_test.dart`.

A matrix PASS is a runtime result for the development web build in Chromium only. Real phones, iOS, Windows, macOS, Firefox, Safari and screen readers remain NOT TESTED, as listed in `matrix.md`.

## Commits

- `54de7d4`: faults 1, 2, 3, 5 and 6, their tests, and the u055 test change.
- `188713d`: fault 4 and its tests.
- `54c4a93`: the tool's Q017 cells and changes.
- The commit that adds this report, `matrix.json`, `matrix.md`, the kept screenshots and the `docs/DESIGN.md` Q017 section.

## Kept screenshots

- `q017-text-2x_small-phone_tr-TR_Timeline-correction-refused_at-save.png`: a correction's refusal at 2× TR, in view under its field (fault 1).
- `q017-text-2x_small-phone_tr-TR_Medications-stop-dialog.png`: "Stop this plan?" at 2× TR, wrapped between words, naming "Plana yeniden başla" (faults 5 and 6).
- `q017-text-2x_small-phone_tr-TR_Timeline-entered-in-error-dialog.png`: "Entered in error" at 2× TR (fault 5).
- `q017_small-phone_en-US_Timeline-correction-unknown-outcome_at-save.png`: the unknown outcome (SAVE_FAILED) on a correction, 1× EN.
- `q017-text-2x_small-phone_tr-TR_Today-weight-refused.png`: a cell with the "Ayarları aç" FAIL: the weight refusal in view under its field; the discovery row lies further down and is drawn whole when scrolled to (not fixed).
- `q016-text-2x_small-phone_en-US_Medications-dose-save-failed_at-save.png`: the Q016 dose cell that failed in run 1, now reached (fault 3).
