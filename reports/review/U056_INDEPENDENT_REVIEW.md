# U056 independent review

Scope: commit `e7cc85f`, with these changes:
- The Medications refusal line now behaves like the other refusal lines.
- `InViewWhenShown` refreshes semantics after it scrolls, which clears a stale clip.
- `InViewWhenShown` skips the repeat announcement for a line that is outside the viewport's semantics cache.
- The vault gate and measurement helpers can grow to 20 lines.
- The Your data card and the passphrase change use answer counts.

All data in this review is SYNTHETIC.

## Verdict

**APPROVE AFTER FIXES.**
- **New tests:** all 68 pass. On the old library code, 56 of them fail.
- **Regression set:** 455 passed, 0 failed (Q016, U053, U054, U055, F005–F008, Q009, S001, U052).
- **Each library change is pinned:** removing any one of them makes its own tests fail:
  - removing the refresh fails 28 tests;
  - removing the far-away skip fails 2;
  - setting `sayAgain` to true on stop fails 2;
  - setting it to true on restore fails 2.
- **The far-away check** reads `scrollCacheExtent` and copies Flutter's own cache offset, so it is not a magic number.

## Findings

| # | Severity | Finding | Status |
|---|---|---|---|
| F-1 | Medium | A dialog removes the page from the semantics tree. When the dialog closes, a refusal still on the page comes back as a new node and is read again. This happened after a cancelled "Stop this plan?", a cancelled restore or backup-key dialog, and a restore whose read is slower than the dialog's exit. | Fixed `227b6b4`. Every dialog-confirmed action now clears its line before the dialog opens: Medications stop, Your data restore, backup key and export warning, Timeline Entered in error and Delete, and Start a new vault. 20 new cases, each failing on the old code at "nothing stale". |
| F-2 | Low | The far-away check is a geometric stand-in for "has a semantics node". | Added a test for an identical repeat while the Saving stopped banner shows. The hardcoded 250 in the test is replaced by the viewport value. |
| F-3 | Low | `_refreshSemantics` stopped at the nearest Scrollable. | It now walks every ancestor Scrollable. The comment names Flutter 3.47.6, and the tests act as a canary. |
| F-4 | Nit | DESIGN row 4 needed a caveat about timing. | Corrected |

After the fixes, the implementer's full run gave 2573 passed and 1 skipped. Not tested: the Start-a-new-vault clear, bottom-sheet flows, real screen readers, and real fonts.
