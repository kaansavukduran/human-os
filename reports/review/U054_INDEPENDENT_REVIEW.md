# U054 independent review

Scope: commit `e1b1f5e`. The U053 behaviour for repeated refusals now covers nine more screens: Sleep, Preventive, Documents, the measurement sheet, the weight card, Labs, a Timeline correction, the Timeline "Entered in error"/"Delete" line, and the summary's Save. On each of them, a refused Save brings its line into view, the same refusal pressed again is said exactly once more, and a save that works says no refusal. Data is SYNTHETIC.

## Verdict

**APPROVE AFTER FIXES.** I re-ran the U054 tests with real 16 ms frames instead of two 300 ms steps. Eight of the nine screens still pass. The Timeline correction does not.

- **Old code:** 52 of the 56 new tests fail on the old library code, as the agent reported.
- **Wording:** no strings changed (`S.saveError`, "Nothing was written", the unknown-outcome wording).
- **Layout:** the weight card and the correction are visually identical before and after, in TR at 1× and 2×.
- **`Ear` model:** a faithful rename of U053's `Listener`. All 39 U053 tests still pass.

## Findings

| # | Severity | Finding | Status |
|---|---|---|---|
| F-1 | High | The correction field has helper text. During the fade-in, Flutter's error widget rebuilds from helper-plus-error to error alone, which recreates the refusal's live region. Two effects:<br>• The first refusal is heard twice on both platform paths.<br>• A later typing error on another field makes the old refusal heard again. | Fixed `a9812d0`: the refusal is its own line under the field, as on the other screens. An empty error widget keeps the red outline. The weight card got the same change. |
| F-2 | Medium | The test pumped two 300 ms steps, so it never sampled the half-faded frames where F-1 happens. | Fixed: it now pumps 38 × 16 ms. Added a case for a typing error after a refusal. |
| F-3 | Low–Medium | Moving the refusal out of `errorText` dropped it from the field's semantics hint, so focus on the field no longer said the save failed. | Fixed: a `Semantics(hint:)` wrapper while a store refusal is shown. Tests check the hint appears and disappears, with no double announcement. |
| F-4 | Low | `sayAgain: false` on the Entered-in-error line is valid but fragile. | Fixed: `assert(clear \|\| _correcting != null)` in `_run`. |
| F-5 | Low | The summary's success messages also scroll into view, which DESIGN did not mention. | Documented |
| F-6 | Low | Delete, the unknown outcome and the layout check had no tests. | Added: Delete (synchronous and over several frames), STORAGE_NOT_RESPONDING then STORAGE_STOPPED, and a committed layout test (8 cases). |
| F-7 | Low | DESIGN said "heard once" for the correction, which was false at a real frame rate. | Corrected |

After the fixes: 72 + 8 U054 cases. On the e1b1f5e library code, 24 of the 72 fail: all 16 correction cases and all 8 weight-hint cases. Full suite: 2389 passed, 1 skipped (implementer's run). Real screen readers were not run.
