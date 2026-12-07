# Q017 independent review

Scope: `f4dddf4..b9a4554` (`54de7d4`, `188713d`, `54c4a93`, `b9a4554`). These are the Q017 screen-matrix fixes:
1. A refusal line is kept in view for 600 ms.
2. A line's semantics place is fixed after a dialog.
3. The Medications lazy list keeps a card alive and finds entries by identity.
4. A correction's field error brings its field into view and focuses it.
5. Dialog text wraps between words through `TextIntrinsics`.
6. The "Stop this plan?" text is corrected.

The scope also includes the matrix tool's Q017 cells, the report in `reports/runtime/screen-matrix/54c4a937036f/` and the `docs/DESIGN.md` Q017 section. All data used in this review is SYNTHETIC.

## Verdict

**APPROVE AFTER FIXES.** The six fixes are correct. Each one is pinned by a test that fails without it. No invariant is touched.

One finding was fixed in this review (`17ab815`): the "Ayarları aç" FAIL that Q017 left open. It has an app-side cause and a one-line fix. It is not a web-engine-only effect.

## Findings

| # | Severity | Finding | Status |
|---|---|---|---|
| R-1 | Medium | **The discovery card's rows were missing from the semantics tree at 2× text.** This is the cause of the 3 "Ayarları aç" `touch_targets` FAILs. In the widget tree at 320x640 and 2× (EN and TR, with or without a refusal on the page), three rows have no attached semantics node even when they sit in the middle of the view: "Ayarları aç", the glossary row and the how-to row. `tester.getSemantics` returns a detached node with a stale, negative-height rect (`0,0,248,-842`). The rows were dropped while the tall card was only partly scrolled in, and they were never added back. The card was its own semantics container (the default for `Card`). A screen reader could not reach these three rows at 2×. This is pre-existing: it fails on `f4dddf4`'s lib as well. Q017 said the cause was "a stale semantics geometry inside Flutter's web engine" left for a follow-up; that is not right. The fault shows in the framework's semantics tree, and it has a cheap app-side fix. | **Fixed `17ab815`:** `Card(semanticContainer: false)` in `discovery_card.dart`, so each row is a node of the page's list, like the tool rows above it. Regression test `q017_review_discovery_semantics_test.dart` has 4 cases (EN/TR, 1×/2×). For each row it checks that the node is attached to the root, that its semantics rect matches the drawn rect within the view (±1), and that the rect is at least 48 tall. The 2× EN and 2× TR cases fail without the fix. **Not re-run in the web matrix** (NOT TESTED in Chromium). Other tall `Card`s (weight, measurements, Your data) keep the default container. The matrix found no fault in them, but the same mechanism could apply. |
| R-2 | Low | The two "Stop this plan?" semantics cases in `q017_refusal_in_view_test.dart` (EN and TR) pass on the code before Q017. Only the "Entered in error" semantics cases pin fix 2. The report says every case fails on the old code, which is not true for these two. | Noted. The fix itself is shared code (`_keep` → `_refreshSemantics`) and is pinned by the "Entered in error" cases. |
| R-3 | Low | `refused_save_in_view` in the matrix tool counts a field as seen when its locator found no box (`!f` → `fieldSeen` true). A wrong field locator would therefore pass silently. Every other change to the tool keeps or tightens the checks: "pause failed" is now judged as a line, not a snack bar; lines are looked up inside the semantics host; taps land inside the field box. | Noted for the next tool change: a `field` that was asked for and not found should FAIL. |
| R-4 | Low | Interactions not covered by tests: (a) `_reveal` uses `jumpTo`, which ends a running drag if the page moves under a finger that is held still within the 600 ms; (b) on a phone, the keyboard opened by `FieldFocus` resizes the view, `_keep` reads that as someone else's scroll and stops, so the line can end up under the keyboard. In both cases the 600 ms window is short, and a person's scroll does end the watch as designed. | NOT TESTED (needs a device). |
| R-5 | Low | `TextIntrinsics.updateRenderObject` creates a new `TextPainter` and calls `markNeedsLayout` on every rebuild of every `WholeWordText`, even when nothing changed. Its intrinsics also ignore `maxLines`, `textAlign` and the reduced code scale, so they report the plain full-size text. This is harmless (a dialog can be a little wider than needed), and the `LayoutBuilder` already relaid out on every rebuild. | Noted, no change. |
| R-6 | Info | One comment in `medications_screen.dart` (above `showDialog`) still says "undone by Resume". | Cosmetic. |

Checked with no defect found:
- **Timers and dispose.** `_keep` is a post-frame chain that stops itself when the state is unmounted, a newer showing starts, the line becomes inactive or 600 ms pass. No `setState` happens after dispose. `FieldFocus` is disposed.
- **Keep-alive.** `InViewWhenShown` is only in the tree while a line is shown. Clearing the line (also from outside the card: `_refusal = null`) removes the state and releases the keep-alive, so there is no permanent leak.
- **Identity lookup.** `entryKey: rootId` is stable across versions of an item, and the map is rebuilt on every build. Duplicate root ids would throw, but the model has none.
- **l10n.** EN and TR both changed. "“Plana yeniden başla” ile geri gelir." is natural Turkish and names the real button (`medsResume`).
- **Invariants.** No change touches records, planned/completed, missing/zero or wording about health values.

## Fixes pinned (each lib change reverted in this worktree, tests run, then restored)

- **All of `lib` back to `f4dddf4`:** 22 of the 24 new Q017 tests fail. The two that pass are the "Stop this plan?" semantics cases (R-2). The new R-1 test fails at 2× EN and TR.
- **Fix 1** (`_keep` made a no-op, field reveal kept): 4 fail. These are the glucose correction refused at 2× (EN, TR) and "Entered in error" semantics (EN, TR).
- **Fix 3, keep-alive off** (`wantKeepAlive => false`): the lazy-list case fails in EN (step 69) and TR (step 62).
- **Fix 3, identity off** (`entryKey` removed): the same 2 cases fail. Both parts are needed.
- **Fix 5** (`TextIntrinsics` removed, dialogs still `WholeWordText`): the Q017 dialog tests **still pass**. At 320 dp the dialog's width is tight (`minWidth` 280 is more than the 240 available), so `IntrinsicWidth` never asks for intrinsics. `TextIntrinsics` is pinned instead by existing tests at the default 800x600: 4 fail without it, because the `LayoutBuilder` throws on the intrinsics request. They are `f008` add/plan/dose, two `f003` "entered in error"/"delete" cases, and `f006` KEY_LOST. The Q017 matrix cells are 320 dp only, so a wider dialog was never run in Chromium.
- **Fix 4 and fix 6** fail with the full revert ("field error brought into view" ×4 and "names the button" ×2).

## What I ran

All runs used Flutter 3.47.6 in `human_health_os`, on `b9a4554` (+ `17ab815`):

| Run | Result |
|---|---|
| `q017_refusal_in_view_test.dart` + `q017_dialog_whole_words_test.dart` | 24 passed |
| Directly affected existing tests (f003, f006, f007s7, f008, q005, q008 correction helpers, q009, u006, u051 word floor, u052 review medications, u053, u054 ×2, u055, u056 ×3, weight heartbeat) | 373 passed, 0 failed |
| Discovery/Today set after the R-1 fix (u051 tiles, u022, u034, q008 switch titles, u032, q014, u035, u006, u054 layout, u056 your data, both Q017 files, the new test) | 131 passed, 0 failed |
| `dart format` (changed files: 0 changed), `flutter analyze` | no issues |
| Full `TZ=UTC flutter test` after `17ab815` | **2601 passed, 1 skipped, 0 failed** (16 min 17 s; Q017's 2597 plus the 4 new) |

I re-read `matrix.json` and every count in `Q017_REVIEW.md` matches it:
- 692 cells: 689 PASS, 3 FAIL;
- `touch_targets`: 501 PASS / 188 N/A / 3 FAIL;
- `refused_save_*`: 80 each (36 Q016 + 44 Q017);
- `dialog_whole`: 8;
- `theme_applied` 626, `no_english_on_tr` 340, `text_scaled_2x` 226;
- `git_head` `54c4a93`, working tree clean.

The 3 FAIL cells and their sizes (248x17, 248x27, 248x27) are as reported.

## Not tested

- The R-1 fix in the Chromium screen matrix: not re-run. The 3 cells should pass, but this is not verified.
- Real phones, the keyboard interplay (R-4), iOS, desktop platforms and real screen readers.
- `tools/evidence/run_gate.py` was not run, as instructed.
