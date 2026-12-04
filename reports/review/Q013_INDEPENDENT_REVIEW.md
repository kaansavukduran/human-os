# Q013 independent review

Range: f8c84c9..2c047eb (f60f8da, 5b7e389, f5d6d28, 2c047eb). Reviewed from the code, the tests and `matrix.json`, not from the implementer's report.

**Verdict: APPROVE WITH FOLLOW-UPS.** Both app fixes are correct, and their tests really fail on the old code. The matrix tool loosens no existing check, and its allow-list additions are limited to the three new Genetics cell ids. Every count in the report matches `matrix.json` and `matrix.md`. One Low defect was found and fixed: the 24:00 reason could point the person to a line that would be skipped again for another reason. Review tests were also added for the earlier-result line's whole life. No open item blocks closing.

## Checks run (this worktree, at 2c047eb and again after the fixes in 5a8737b)

- `dart format --set-exit-if-changed lib test`: 358 files, 0 changed.
- `flutter analyze`: no issues.
- `TZ=UTC flutter test`:
  - At 2c047eb, the Q013, I001, I002 and Genetics/ClinVar tests (`q013*`, `i001*`, `i002*`, `*genetic*`, `*clinvar*`, `g00[145]*`, `u04[789]*`, `q010_genetics*`, `q012*`): 207 passed, 0 failed.
  - After the fixes, the same set plus the two review tests and the I002 data tests: 232 passed, 0 failed.
  - Full suite after the fixes: 1951 passed, 1 skipped, 0 failed.
- Old code put back:
  - `genetics_screen.dart` from f60f8da: `q013_clinvar_earlier_kept_test.dart` fails 4 of 6, as the implementer reported. The 2 "no line with no earlier result" tests pass there too. The new review test fails 7 of 7.
  - `q013_end_of_day*_test.dart` does not compile on f8c84c9 (`ImportSkip.endOfDay` does not exist there). That is a real failure, not a vacuous one.
  - `q013_review_end_of_day_test.dart` on 2c047eb: 3 of 4 fail (finding 1).
- No web build was made. `build/` and `.dart_tool/flutter_build` were deleted afterwards.

## Findings

| # | Severity | Where | Finding | Status |
|---|---|---|---|---|
| 1 | Low | `human_health_os/lib/src/application/heartbeat_import.dart:518` (at 2c047eb `:514`) | The 24:00 branch ran before the zone, future, too-old and clock-change checks. Its reason ends "To add it, write X", but X could itself be skipped. `2026-11-22T24:00+15:00` said "write 2026-11-23T00:00+15:00", and that line is refused because +15:00 is not a real zone. Today's `24:00` (still ahead) said to write tomorrow 00:00, which is in the future. A 24:00 before a midnight the clock skipped pointed to a time that did not happen. `9999-12-31 24:00` gave `10000-01-01 00:00`. So 24:00 hid the reason the person would actually meet, and the advice did not work. No time was ever saved wrongly. | **Fixed** in 5a8737b. Before giving the 24:00 reason, the next-day line is checked with the same rules (`_momentOf`, `:623`, now shared with the normal path). If that line would be skipped, its reason is given instead: offsetImpossible (with `offsetText` set, so the zone is named), future, timeDoesNotExist, timeAmbiguous or dateTooOld. A next day past 9999 is "in the future". The order is unchanged for every line that is not 24:00. Test: `test/application/q013_review_end_of_day_test.dart`. It also checks that each suggested next-day line is then read. |
| 2 | Low (test gap) | `human_health_os/test/widget/q013_clinvar_earlier_kept_test.dart` | The Q013 test covered a refusal after a complete file and a refusal with none before. It did not cover a successful load after the refusal, a new DNA file, Clear, a language change, or the fonts at 2×. The code handles all of these: `_chooseClinVar` clears `_clinvarRefusal` at its start, and `_use` and `_clear` drop both the refusal and the result. | **Fixed** in 5a8737b: `test/widget/q013_review_earlier_kept_test.dart`, EN/TR, 7 tests. It covers a complete file after the refusal (line gone), a new DNA file (line gone), Clear (line gone), EN→TR while shown (the line follows), and 320x640 at 2× in every `FontChoice` (whole text, no line limit, no word split across lines, inside 320). |
| 3 | Info | `tools/flutter_screen_matrix.mjs:3322` | `garbled_keeps_text_size` at 1× allows the garbled ink to be 0.85 of the outcome line's ink. A row shrunk by about 10 % would pass at 1×. Measured ratios were ×0.93 to ×1.29. The I002 M-1 bug shrank rows to ×0.18, so this floor catches it by a wide margin. At 2× the separate "at least 1.6× the 1× row" rule is strict, and the cell FAILs when the 1× row was not measured. Acceptable as is. | No change. |
| 4 | Info | `tools/flutter_screen_matrix.mjs:413` | The cell "Genetics: cut .gz after ClinVar" does not exercise a cut `.gz` on the web: every `.gz` is refused before reading (GZ_HERE). The report says this plainly under "Not reached", and the INCOMPLETE `.gz` path is covered by `u049_clinvar_cut_file_test.dart`. The cell name could mislead a quick reader. | No change; noted. |
| 5 | Info | `tools/flutter_screen_matrix.mjs:3354` | The absence of the earlier-result line is checked only in the "none before" cell. The Q012 cells with a plain successful ClinVar load do not check that it is absent. The widget tests now cover that case (finding 2). | No change. |
| 6 | Info | `human_health_os/lib/src/l10n/strings.dart:3054` | Wording. EN: "24:00 is the end of the day. Human OS reads that moment only as 00:00 of the next day, so this line is skipped. To add it, write …" is plain and natural. TR: "24:00 günün sonudur. Human OS bu anı yalnız ertesi günün 00:00'ı olarak okur; …" is natural and complete. "00:00'ı" follows "sıfır sıfır" and is acceptable. Neither text judges anything or moves a time. | No change. |

## Per commit

**f60f8da (24:00).** Detection is exact: hour 24, minute 0, second 0 (or no seconds), and a fraction of zeros only. Space or `T`/`t`, with or without a zone. A day not on the calendar is caught first. `24:01`, `24:00:01`, `24:00:00.5` and `25:00` stay "not on the calendar". The next-day text keeps the line's own form (separator, seconds, fraction, zone, including `24:00 Z` with a space). It is shown through `unbrokenId`, so the date is never broken inside. On the screen, `at` stays null and nothing is moved for the person. Apart from finding 1 (fixed), the reason could not hide another one: it is the first date reason checked after the calendar, as `dateImpossible` was before.

**5b7e389 (earlier-result line).** The line shows exactly when `_clinvarRefusal != null && _clinvar != null`.
- A first refusal with no result: not shown.
- A successful load: the refusal is cleared at the start of `_chooseClinVar`, so the line goes.
- A cancelled chooser: the refusal is cleared too, and the earlier result stays without the line, which is correct.
- A new DNA file and Clear: both the result and the refusal are cleared.
- A language change: the line follows, because it is built from `S.of(context)`.

It is a `WholeWordText` in a live region, as the refusal above it and the U048 note are. It is whole at 2× in every font (new test).

Wording: "The results below are from the ClinVar file you loaded before." / "Aşağıdaki sonuçlar daha önce yüklediğin ClinVar dosyasından." A reader with no background can follow it. It fits "missing is not zero": it says whose counts these are and never implies that the refused file found nothing.

Opinion on labelling versus hiding: labelling is the better design. The earlier result was read in full from a complete file (D-058). Hiding it would throw away valid information because of an unrelated bad download. It would also make the page look as if ClinVar had no entries, which is the exact misreading "missing is not zero" forbids. With the label, the cut file contributes nothing and the complete result stays truthfully attributed. No change to the design.

**f5d6d28 (matrix tool).** The only removed lines are the `EN_ON_TR_EXCEPTIONS` mapping and two check descriptions. The mapping is extended with `...Q013_GEN_IDS`, which is exactly the three new Genetics cell ids (`:413`, `:891`). `SYNTHETIC_FILE_TEXT` gets the Q012 file tokens for those same three ids only. The import cells get no exception. No threshold, selector or rule of an existing check changed. The new checks:
- They compare exact page strings: the counts, every row's text and outcome, both zone notes and their mutual exclusion, the reason, and the earlier-result line.
- `no_partial_counts` reads every counts sentence by pattern and requires the complete one.
- `earlier_result_kept` requires the counts, all 3 cards and the new line.
- The 2× garbled check FAILs when the 1× row is missing.

The synthetic data is invented and written at run time: the times CSV, the cut `.txt`, and the cut `.gz` gzipped in memory. Nothing is committed except the screenshots.

**2c047eb (report).** Checked against `matrix.json`:
- 124 cells, all PASS. `git_head` is f5d6d28; `working_tree_dirty` is false.
- 30 q013 cells (q013 20, q013-text-2x 10). The other 94 are q011 70, plus q012, q010-data and u046 24.
- Every per-check count in both tables matches. For q013: no_english_on_tr 15, touch_targets 20 + 10 not applicable, cut_reason_whole and no_partial_counts 18, earlier_result_kept 12, text_scaled_2x 10, the five import checks 6 each. For the other 94: theme_applied 64, palette_applied 30, title_whole 20, text_scaled_2x 18, touch_targets 76 + 18, no_english_on_tr 47.
- By-eye counts (19 on the final build, 5 during development) are kept apart from the script counts. They agree with the 19 kept screenshots.
- The cut `.gz` web limitation is stated, not passed off. No fabricated PASS was found.

## Commits

- 5a8737b: review fixes (finding 1) and the review tests (findings 1 and 2).
- The commit holding this report.

## Open

- Findings 3 to 5 (Info) are left as notes.
- Not verified: real devices, screen readers, native `.gz` refusal in a running app, and browser zones other than UTC. The I002 L-1 and L-3 items remain open as before.
