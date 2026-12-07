# Q018@v0.32 independent review

Range reviewed: `0436253..a51d046` (82171c9 cards, 94747aa matrix tool, a51d046 report and design record). Review fix: 6881e20. Reviewer did not write these commits. Data used is SYNTHETIC only.

## Verdict

**APPROVE AFTER FIXES.** The three card changes are correct, the walk test is real (it fails on each reverted card line and on the Q017 discovery fix reverted), the matrix tool change only tightens one check and the numbers match `matrix.json`. One more card with the same fault was found and fixed (Feeling), because the walk test never saw Today's cards with records.

## Findings

### Medium

- **M-1 (fixed): the Feeling card dropped its rows from the semantics tree at 2× text.** With check-ins on Today (320x640, 2×), the walk reports `feel-correct-…` ("Correct" / "Düzelt") and `feel-open` ("Record how you feel") *not in the semantics tree* (EN and TR). Same cause as the Sleep and discovery cards: a `Card` that is its own semantics container. Fix: `semanticContainer: false` on `feel-card` (`human_health_os/lib/src/features/today/feeling_card.dart`).
- **M-2 (fixed): the Q018 walk saw Today's cards empty.** Today's cards read their records once, in `initState`; `q018_semantics_walk_test.dart` seeds after `launch()` has built the app, so Today was walked with "No weight recorded yet", "Not recorded yet" measurement tiles, "No nights recorded yet." and no check-ins. Its seed also writes no night, check-in, plan or dose, so the Medications walk saw only "No plan written" items. The design record's "SYNTHETIC records of every kind" did not hold for Today. New test `human_health_os/test/widget/q018_review_walk_with_records_test.dart` (4 cases) writes those records too, builds the app again on them, asserts the weight and Sleep cards are not in their empty state, and walks Today and Medications (plans active, paused and stopped, a taken and a skipped dose each) in EN and TR. It failed on the code before M-1's fix (EN 2 faults, TR 1) and passes after.

### Low

- **L-1: the walk is vacuous on some pages.** Counted by instrumenting `faults()` (not kept): Summary, How to and About have 0 tappable controls checked (they have none in the walk's sense); Phyto 1, Derived 2, Genetics 2. Every other page has 4–97 distinct controls (Settings 97, 1,200+ checks). Today 17–18 distinct controls (empty state only, see M-2). The test does not assert a minimum per page; a page that lost all its controls would still pass.
- **L-2: what a screen reader hears changes, as intended, and nothing is lost.** Semantics trees dumped at 1× (throw-away test, not kept) before and after: Medications item: before, the card was one node labelled "Today: no dose recorded | No dose recorded yet… | No plan written" with the heading and buttons as children; after, each line is its own node in drawn order between the buttons, still grouped under one per-item container. Sleep card: before, the heading node absorbed the card's text ("Sleep | When you went to bed… | No nights recorded yet."); after, the heading is "Sleep" alone and the lines are separate nodes. Record area entry: before, the card node carried the line with "Correct" as child; after, line and "Correct" are sibling nodes. None of these cards was tappable as a whole, no label is lost, and focus order follows the drawn order. The Feeling card (M-1) gets the same change: its heading no longer reads "How you feel | Nothing recorded yet." as one heading.
- **L-3: the Medications card's explicit `semanticContainer: true`** first appears in 7e7f273, the repository's squashed import, without a reason in code or history; no test refers to it, and no semantics test on Medications reads the card node (the r024/u037 tests read the toggles by key). Nothing it protected was found.
- **L-4: other `Semantics(container: true)` wrappers** around tall content (Today's sections, Measurements) were not changed; the new walk with values passes on them. Genetics result cards, import pages, the vault gate and the passphrase page remain unwalked (as the design record says).

### Checked, no finding

- Each card line reverted alone, walk run: Sleep → `sleep-add` not in the tree (TR Today); Medications → "I took it" not where drawn, "Write the plan"/"Planı yaz" not in the tree, "Atladım" under 48 (TR); record area → Conditions "Correct" and Preventive "Düzelt" not where drawn. Discovery (Q017 review) reverted → four discovery rows not in the tree. All as claimed.
- Matrix tool (`tools/flutter_screen_matrix.mjs`): only `refused_save_in_view` changed; a field asked for and not found now FAILs (and the "line alone fills the space" exemption no longer rescues it). No other check loosened. `matrix.json` (git_head 94747aa, tree clean): counts 692 cells, 692 PASS, 0 FAIL, 0 PASS_WITH_NOT_TESTED; per check 9,458 PASS + 188 NOT_APPLICABLE; 24 cells record `fieldAsked`, 0 of them without a field box. Matches `matrix.md` and `Q018_REVIEW.md`.
- Walk speed and flakiness: `q018_semantics_walk_test.dart` 22 cases in 33 s of test time (43 s wall with compile); Settings walks dominate (about 17,700 px, about 7 s each). It steps with `jumpTo` + `pump`; `pumpAndSettle` only at the start and end of a page, and it never timed out. Passed on three runs here (plain, instrumented, in the full suite). The new review test: 4 cases, about 8 s.

## What was run

- `flutter pub get`; `dart format lib test`: 410 files, 0 changed; `flutter analyze`: no issues.
- `TZ=UTC flutter test test/widget/q018_semantics_walk_test.dart`: 22/22 PASS (and 5 revert runs, each failing as listed above).
- `TZ=UTC flutter test test/widget/q018_review_walk_with_records_test.dart`: 4 FAIL before the Feeling fix (2 Today cases; Medications passed), 4/4 PASS after.
- `TZ=UTC flutter test` u044, u030 (Feeling semantics), q018 walk, q017 review discovery: 59/59 PASS.
- Full `TZ=UTC flutter test` on 6881e20: 2627 PASS, 1 skipped, 0 FAIL (2623 of Q018 + the 4 new review cases), about 16 min.

## Not tested

- The screen matrix was not re-run after the Feeling fix (web build not rebuilt); the matrix's Today cells have no check-ins, so they would not have shown M-1.
- Real screen readers (TalkBack, VoiceOver, NVDA, Orca), real devices and fonts, platforms other than the Flutter test binding.
- R-2 ("Stop this plan?" semantics pin) remains unwritten, as Q018 says.
- `tools/evidence/run_gate.py` not run; `project_state/` not touched.
