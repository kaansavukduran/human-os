# Q014 independent review

Reviewed: `d5f32d8..61fc494` (0157b4d tool, c29596d discovery steps and status chip, f9e33b0 About capability rows and chip label, 61fc494 report). Report reviewed: `reports/runtime/screen-matrix/0157b4dcc6f7/Q014_REVIEW.md`. The implementer's claims were checked against the code and by running the tests, not taken as given.

**Verdict: APPROVE WITH FOLLOW-UPS.** No High or Medium defect in the app code. One test gap (Low) was fixed here (commit `a39ad54`). Two Low items and four Info items are left open, with reasons below.

## What was run (Linux test host, TZ=UTC)

- `dart format --set-exit-if-changed lib test`: 367 files, 0 changed (at 61fc494 and after the fix).
- `flutter analyze`: no issues (at 61fc494 and after the fix).
- Full `TZ=UTC flutter test` at 61fc494: **2028 passed, 1 skipped**, which matches the report.
- Full `TZ=UTC flutter test` after the review fix: see "Final run" at the end.
- `node --check tools/flutter_screen_matrix.mjs`: syntax OK. The screen matrix itself was **not run** (no Chromium web build was made in this review).
- No build. `human_health_os/build` and `.dart_tool/flutter_build` were deleted afterwards.

### Do the new tests fail on the old code? (code restored afterwards)

| Code under test | Result of `q014_discovery_and_chip_test.dart` |
|---|---|
| `lib/` from d5f32d8 | 6 of 12 fail: Today EN and TR at 2× (chip outline), About EN and TR at 320 dp 1× and 2×. The 1× Today tests, the desktop About tests and the two "one-line chip is a pill" tests pass, as they should (they are regression guards). |
| d5f32d8's `lib/` with only `status_chip.dart` from 61fc494 | Discovery tests EN and TR at 2× fail ("Open Settings" and "Ayarları aç" break inside a word). The discovery fix is needed on its own. |
| 61fc494 | 12 of 12 pass. |

This confirms the report's "failing on the old code" claim.

### Temporary probes (deleted, not committed)

- **About's chip width formula compared with the drawn chip.** `labelSmall` w600 width plus `14 × iconGrowth` plus 4 plus 18 equals the rendered `StatusChip` width exactly for `""`, `OK`, `Not implemented` and `Kullanılabilir` at 1× and 2× (test font).
- **StatusChip edge cases**: LTR and RTL; 1× and 2×; box widths of 10, 60, 120 and 200 dp; labels `""`, `Kullanılabilir`, `a b c d e f g h` and a 34-letter single word. Results:
  - No exception in any case.
  - A label laid out on more than one line was never drawn in a pill outline.
  - An empty label is a pill with no text.
  - RTL gives the same sizes and radii as LTR.
  - A word wider than the room is drawn smaller and stays on one line. See R-2 for how small.
- **Mutation of `_CapabilityRow`** (always beside, and beside at half the longest word's room). See R-1.

## Findings

| # | Severity | Where | Finding | Status |
|---|---|---|---|---|
| R-1 | Low (tests) | `human_health_os/test/widget/q014_discovery_and_chip_test.dart` | The About sweep checked only that every word is whole. `WholeWordText` keeps words whole by drawing them smaller, so the check also passes when the chip wrongly stays beside the words at 2× and the name and detail shrink into the narrow column, which is finding 3 in a different form. I mutated the row decision to `chipWidth + 8 + longest * 0.5 <= maxWidth`. Before the fix, the test caught this in only 1 of the 6 About cases (TR 320 dp 1×). | **Fixed (`a39ad54`).** The sweep now also expects each capability's name and detail at the person's size whenever their longest word fits the whole row. The same mutation now fails 3 of 6 cases (EN 1×, TR 1×, TR 2×). The full mutation (always beside) failed 4 of 6 before and after. The test passes on 61fc494. |
| R-2 | Low | `human_health_os/lib/src/presentation/widgets/status_chip.dart:44-52`, `whole_words.dart` `wholeWordScaler` | The chip label has no lower limit on how much it shrinks. One word wider than the chip's room is drawn just small enough to fit. In the probe that was 0.5× for `Kullanılabilir` at 1× in a 120 dp box, and 0.03× or less in a 60 dp box, which nobody can read. This is the U042 rule (`WholeWordText` behaves the same), and the probe widths are below any chip in the app: real chips get the card's column, about 250 dp on a 320 dp phone. Codes already have a floor (U050 `codeFloor`); prose words do not. | **Left.** This is a design question across every `WholeWordText`, not something Q014 introduced. Suggest the next layout Forge decide whether prose words need a floor too, below which they break, as codes do. |
| R-3 | Low | `tools/flutter_screen_matrix.mjs` `inkStats` and `rowBands` (`iconEnd`) | **The tool change is justified and does not hide the defect it was meant to find.** At 2× the icon grew to 40 dp by design (U050), so a fixed x = 28 counted the icon's right half as part of the outcome's first line. Starting at the icon's right edge measures the words alone, which is what `garbled_keeps_text_size` means to measure. The ratio threshold (0.85) and the 1× path are unchanged. The change does make that check easier to pass: the reference height drops from 30 to 27 px in EN and from 28 to 21 px in TR, so `whatMedian / status` goes up. That is a correction, not a loosening, because the old reference included pixels that were not text. A weakness remains: the edge is found as "the first 4 empty columns" with no upper bound. If the gap between the icon and the words were ever under 4 px, or the icon touched the words, `from` would run into the first word, and a real overlap would go unreported. Capping `iconEnd` at the largest icon, about 44 px (40 dp at `maxIconGrowth` plus slack), would close this. | **Left.** The matrix cannot be run here, and an untested change to a measuring tool carries more risk than the gap does: Flutter's `Row` keeps an 8 dp gap at both 1× and 2×, and the report measured `iconEnd` 37 against words starting at 48. Recommended for the next Forge that runs the matrix, with a receipt. |
| R-4 | Info | `status_chip.dart:54-59` | The `TextPainter` that decides whether the label wraps gets no `locale`, while the drawn `Text` uses the context's locale. Line breaking in EN and TR does not depend on locale, so the decision and the drawing agreed in every probe. Separately, at extreme widths (60 dp box) a label shrunk to one line can get the 8 dp rounded rectangle instead of a pill. That is cosmetic: the text stays inside the outline. | Left: no visible effect at real widths. |
| R-5 | Info | `about_screen.dart:229-238` | `_CapabilityRow` repeats `StatusChip`'s inner sizes (padding 8, border 1, gap 4, icon `iconSize × iconGrowth`). It is correct today (probe above), but it will drift if the chip's padding changes. A static `StatusChip.oneLineWidth(context, label)` would keep the numbers in one place. | Left: a refactor with no behaviour change. Suggested. |
| R-6 | Info | `status_chip.dart:33` | `StatusChip` is now a `LayoutBuilder`, which cannot report intrinsic sizes or a dry layout. I checked every use (Timeline, Labs, Lab group, Today weight card, Today data card, About): each sits in a `Wrap`, a `Column`, an unbounded `Row` slot or a `RecordRow` `Wrap`, and none is under `IntrinsicHeight`/`IntrinsicWidth`, a table or a dropdown. The whole suite passes. In an unbounded `Row` slot (About's beside layout) `room` is infinite: no shrink, no wrap, a pill. | Correct. Note for anyone who puts a chip in a `ListTile` trailing or under an intrinsic widget. |
| R-7 | Info | `discovery_card.dart`, `about_screen.dart` | Semantics: switching between the beside and under layouts does not change the reading order (name, detail, chip). `WholeWordText` without codes adds no semantics label, so screen readers read the same text as before. A different `textScaler` does not change semantics. The section header keeps `Semantics(header: true)`. The More sheet's list tiles share the discovery card's `ListTile` layout but were not changed or looked at (the report names this under "Not reached"). | No accessibility regression found. The More sheet is a follow-up for the next matrix. |

## Other points checked

- **1× vs 2×.** At 1× the discovery steps and the About rows are drawn at the person's size (the tests assert it), and the chip stays a pill. At 2× the About chip moves under the words on 320 dp and stays beside them on 1440 dp.
- **Very narrow widths.** When the chip's room is 0 or less, `wholeWordScaler` returns the person's own size, and the label breaks inside words in a box narrower than the chip's own padding and icon. No exception. This is unreachable in the app.
- **RTL.** Not shipped (EN and TR only). The code uses `Directionality` throughout, and the RTL probe matched LTR.
- **Empty label.** A pill with only the icon. In About, `widestWord('')` is 0, so there is no crash.
- **A single very long word.** It shrinks to fit, never breaks. See R-2.
- **Regressions for other chip users.** The full suite passes. Outlines changed only for labels that wrap. A one-line chip is still a pill, and a dedicated test covers it.
- **CLAUDE.md invariants.** Only layout changed. No record, provenance, storage, vault, wording or dependency changed. `planned ≠ completed`, `missing ≠ zero` and `model output ≠ observed fact` are untouched: Timeline's "Worked out, modelled …" state chip is still shown, with the same label and tone. No secrets and no real health data in the diff or the screenshots (synthetic files only). No new dependency.
- **Report.** Accurate where checked: test counts, which tests fail before each fix, the tool change's effect and its rationale. It honestly lists NOT_RUN items (devices, browsers other than Chromium, screen readers, vault flows).

## Commits

- `a39ad54`: the About test also checks that capability words keep the person's size (R-1).
- The commit that adds this report.

## Final run

- After `a39ad54`: `dart format` 367 files, 0 changed; `flutter analyze` no issues; `q014_discovery_and_chip_test.dart` 12/12 passed; full `TZ=UTC flutter test`: **2028 passed, 1 skipped**. The count is unchanged because the fix strengthens an existing test rather than adding one.
