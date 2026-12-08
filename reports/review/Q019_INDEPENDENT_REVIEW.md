# Q019 independent review

Scope: commits `a3fae4a..242b9a6` (0344c7e floors per page, da71350 new walks, 242b9a6 design record). Test and docs only; no `lib` change. Review fix: 4ffe767. Data is SYNTHETIC.

## Verdict

**APPROVE AFTER FIXES** (fixes in 4ffe767, test and docs only).

## Findings

### Medium

- **M-1: the stale semantics box was described wrongly (docs fixed; the gap stays open).** I checked it with a probe that compares each text's semantics box with the part drawn in view, on the glossary at 2× on 320x640. The fault is real, but it is not "the clip shifted by the last 40 dp step". Once a node is cut by both edges of the view, its rect stays the cut taken one step earlier and then only moves with the page. The error grows 40, 80, 120 … dp as you keep scrolling (184 dp after five steps). It is also not only a text-node problem: on the glossary and Learn the node is a `ToolRow`, which is a tappable row. The walk's control check skips such rows because they are never drawn whole in a view shorter than they are. The same fault shows up with framework widgets alone (Flutter 3.47.6): a `Semantics(container: true)` around an `InkWell` taller than the view, in a `ListView` under an app bar. An `InkWell` without the outer container keeps its box right. So the fault is in the framework. A fix in the app is neither cheap nor clearly correct, so I made none. DESIGN.md now records it accurately as a known gap: touch exploration and the focus outline are wrong for rows taller than the view, which happens only at 2× text on a phone.

### Low

- **L-1: the passphrase "with errors" walk did not check that an error was showing (fixed).** The test name and DESIGN.md said "field errors", but the page shows one field error at a time (the empty current passphrase). The test now asserts that error, with its words, on `cp-current` before the walk. With the tap on Change removed, the test fails in both EN and TR. The wording is corrected in the test and in DESIGN.md.
- **L-2: the R-2 record was slightly imprecise (docs fixed).** Putting `sheet_parts.dart` back to f4dddf4 "with the rest of lib as now" does not compile, because `timeline_screen.dart` and `weight_card.dart` pass `field:`. A stub parameter is needed, and DESIGN.md now says so. With that stub, I reproduced the base claim: both "Entered in error" cases fail and both "Stop this plan?" cases pass, in EN and TR (q017_refusal_in_view_test: 6 passed, 10 failed). I did not re-run the 96 variants. The explanation (the page under the dialog barrier leaves the semantics tree and rejoins with fresh geometry) is plausible and honestly hedged ("not traced further"). Nothing is overclaimed.
- **L-3: a count floor catches pages that lose everything, not pages that lose a part (not changed).** With the two UniProt cards wrapped in `ExcludeSemantics`, the genetics walk still passed: 90 labels against a floor of 78. A 15 % margin cannot catch a small loss by design. The fault check still catches any control drawn without its node. Headings floors of 0 (phyto, glossary, import preview and summary, passphrase) and phyto's 1/1 label floor check little, but those pages really have no headings and only 2 labels. The floors are not brittle: they count distinct labels and are lower bounds only, so changing a word or adding a row cannot fail them.

### Checked, no fault

- **The floors are meaningful.** I broke a page three ways and the walk failed each time:
  - About wrapped in `ExcludeSemantics`: "0 labelled nodes, at least 22 expected; 0 headings, at least 1" (EN and TR).
  - The vault gate's list wrapped in `ExcludeSemantics`: every gate step failed its labels and headings floors, including "wrong passphrase".
  - Phyto's only button disabled: "0 tappable controls checked, at least 1 expected".
- **The recorded counts are right.** I printed the counts for all 39 walk calls and they match the "Seen" comments. Each floor is floor(0.85 × the lower of EN and TR).
- **The new walks reach the states they claim.** `walk()` asserts the page key of each gate step (create, recoveryKey, confirmKey, unlock, recover, keyLost, unreadable, inUse). The wrong passphrase asserts `gate-error`. Creating the vault asserts that Today is shown. Genetics asserts the loaded-from, dbSNP, ClinVar and UniProt cards before the walk. The import test asserts the counts, the summary and the way on to the Timeline. The passphrase page error is now asserted too (L-1).

## What I ran

- Walk files, run twice, all passing both times. Run separately: q018_semantics_walk 22 tests in 44 s, q019_semantics_walk_more 10 tests in 29 s, q018_review_walk_with_records 4 tests in 10 s. Run together: 36 tests in 52 s.
- Mutations (lib restored after each): About `ExcludeSemantics` (fails), gate `ExcludeSemantics` (fails), Phyto button disabled (fails), UniProt cards `ExcludeSemantics` (passes, L-3), sheet_parts at f4dddf4 with a stub (L-2).
- Stale-rect probes (scratch only, not committed): the app's glossary, and a framework-only repro in three variants (plain, `InkWell`, `Semantics` container plus `InkWell` or `ToolRow`).
- `dart format`: 411 files, 0 changed. `flutter analyze`: no issues.
- Full `TZ=UTC flutter test` on 4ffe767: 2637 passed, 1 skipped, 0 failed (15 min 45 s).

## Not tested

- The 96 R-2 variants (only the base EN and TR cases were re-run).
- Real screen readers, real devices and fonts, and platforms other than the widget test host.
- Whether the framework fault is already reported upstream.
