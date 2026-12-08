# U058 independent review

Range 8e0305c..2ffc61e (lines on pages covered by a pushed page, stricter Q018 control check, narrower rebuild on cover). Reviewer: an independent agent in its own worktree.

## Verdict
APPROVE AFTER FIXES. Two real problems were found and fixed. Neither breaks an invariant.

## Claims checked
- `ClearsWhenCovered` on the Your data card and the measurement `_EntrySheetState`: present. Both clear only on the change from current to covered, and change fields only (no `setState` in `didChangeDependencies`).
- `_SaidHereOnly`: the "not said again" part holds. The claim that its button stays reachable was false; see finding 1.
- `ClearOnCover` and the `ValueNotifier`s: the notifiers change during `ClearOnCover`'s own build, and their only listeners are below it, so marking them dirty is legal. Both notifiers are disposed. Every value write after an `await` is guarded by `mounted` (weight `_refuse`, `_justSaved`; Medications `_refused`). Weight card behaviour is unchanged: the same save, refusal, S003 and `SAVE_FAILED` branches, the same `_refusals` attempt count, and `_value`/`_meta` (units, missing ≠ zero) untouched. An identical repeated refusal still rebuilds, because `_save` sets `null` first. The new zero-size `SizedBox.shrink` children sit in Columns without `spacing`, so nothing drawn moves.
- Stricter Q018 check: reviewed. The control must carry its own action, a node of another control around it earns no credit, and dialogs use `exactControls`. The accent swatch and number pad keys now carry `onTap` on their `excludeSemantics` node.
- New tests fail on old code: with `lib` put back to 8e0305c (tests kept), all 36 of u058_covered_by_page (22), u058_pressed_by_screen_reader (4), u058_cover_rebuild (6) and the new review test (4) fail.
- One `Scaffold` for the shell: switching destination does not rebuild the snack bar, so there is no repeat there.

## Findings
1. **Medium, fixed (a3927be).** `_SaidHereOnly` wrapped the whole snack bar content, "Show on the Timeline" button included. With a screen reader on, the snack bar stays until it is used or closed (`persist`, R015). But after any sheet or page over Today, its button was left out of semantics while still drawn, so a screen reader reached only the close button. The wrapper now covers the words only. New `test/widget/u058_review_snack_button_test.dart` (EN/TR, sheet and page) presses the button by its semantics tap; all 4 cases fail on the U058 code.
2. **Medium, fixed (88d49e3).** The Your data card dropped every answer on cover, including a restore's. That answer is the only place that says where the previous data file was kept, or that a failed restore put the previous file back, and the card can do nothing else until a restart. Opening Settings and going Back lost it. After a restore the answer now stays, drawn and readable, but is no longer a live region (it is not said again). New `test/widget/u058_review_restore_kept_test.dart` (restore, and restore whose last move fails) fails on the U058 code.
3. **Low, open (accepted trade-off).** "Save a copy" goes with the answer on cover. The file stays in the app's private folder, but there is no other way to copy an existing backup out, so the person must make another backup or export to get the offer back. Suggestion: a "Save a copy" per listed backup.
4. **Low, open.** The Q018 check only walks `InkResponse` (with a tap or long press), `Checkbox`, `Switch`, `Radio` and `EditableText`. A bare `GestureDetector` control is never checked. Checkbox, switch and radio are exempt from the "control around it" rule, so a checkbox excluded inside a pressable tile still passes. This was already the case before U058; it is not new.
5. **Low, open (documented in DESIGN U058).** On cover, the Your data card itself is still rebuilt by the mixin.

## Tests
- `dart format` clean, `flutter analyze` clean.
- Targeted: u058 (all), u056 Your data, f005, u057 gate/data walks, u031: pass.
- Full `TZ=UTC flutter test` at 88d49e3: 2729 passed, 1 skipped (2723 + 6 new review cases).

## Not verified
- The two mutation proofs of the stricter check (Save of the food sheet and Cancel of a dialog under `ExcludeSemantics`) were not repeated.
- Real screen readers, devices and fonts: not run. The `Ear` model only.
- On Android, whether TalkBack reads the snack bar's outer live-region container (no label of its own) when it reappears is not modelled by the `Ear`.
