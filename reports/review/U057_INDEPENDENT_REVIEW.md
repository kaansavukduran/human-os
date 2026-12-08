# U057 independent review

Range 86c1153..517a743 (bottom sheets and dialogs). Reviewer: independent Opus agent in its own worktree.

## Verdict
APPROVE AFTER FIXES.

## Claims checked
- `ClearsWhenCovered` relies on `ModalRoute.isCurrentOf`, an InheritedModel aspect on Flutter 3.47.6, so `didChangeDependencies` fires when a route is pushed over. It clears only on current → covered, never on uncover, and never calls setState during build.
- `u057_covered_line_test.dart`: 24/24 pass on U057 lib, 24/24 fail with lib at 86c1153.
- Reordered Q017 lazy-list test still fails with keep-alive off (EN and TR), so it still pins Q017.
- `_confirmAmend` ending an open correction behaves as Cancel. No invariant breaks.

## Findings
1. Medium, fixed (301fd1a, 40ea7a4): the weight card's and the Labs page's "Saved" line was read again after a cover closed, so a person heard a save that did not happen. Both now clear when covered; the Labs line clears in its own small widget so result rows are not rebuilt (the first attempt rebuilt every row and the full suite caught it). New test `u057_review_saved_covered_test.dart`, 4 cases EN/TR, all fail on the unfixed code.
2. Low, open: the mixin rebuilds the whole Medications page state and the weight card on every cover and uncover. No rebuild-count test pins these.
3. Low, open: the Q018 control check accepts a semantics node from a parent, so a sheet's Save/Cancel hidden from semantics still passes; 85% floors give a two-button dialog a floor of 1.
4. Trade-off, documented: a field error goes when anything covers its page or sheet; pressing Save again shows it.

## Tests
flutter analyze clean; full TZ=UTC flutter test 2691 passed, 1 skipped.

## Not verified
The 18- and 6-case walk tests and the new-vault test were not run against reverted code; real screen readers not used (Ear model only).
