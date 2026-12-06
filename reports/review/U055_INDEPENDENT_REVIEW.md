# U055 independent review

Scope: commit `217b203`. Three changes:
- `FieldRefusal` no longer has a line limit or an ellipsis.
- The weight card, the measurement sheet and corrections take whole-text field errors (`wholeErrorLines`).
- The "Entered in error" dialog scrolls.

All data in this review is SYNTHETIC.

## Verdict

**APPROVE AFTER FIXES.** The three changes are correct, and every parent of the longer lines scrolls. On the old library code, 24 of the 72 new cases fail, and all 8 updated U054 cases fail. The U054 update is justified: its old expected values recorded the bug itself. The goal ("no honest line is cut at 320 dp and 2×") was not yet met, though: other sheets still cut lines.

## Findings

| # | Severity | Finding | Status |
|---|---|---|---|
| F-1 | High | The field errors on seven sheets (Sleep, Activity, Nutrition, Conditions, Medications, Preventive, Documents) still had `errorMaxLines: 4`. Measured at 2× and 320 dp: EMPTY needs 5 lines, TIME_FORMAT 10–11, TIME_AMBIGUOUS 15–17, and Turkish PLANNED_NOT_DONE 14. | Fixed `151d226`. The theme now sets `errorMaxLines: wholeErrorLines`, which covers the vault gate and the passphrase change too, and every per-field limit is removed. Helpers on Activity, Nutrition and Sleep were raised from 3 lines to 20. 24 new cases. |
| F-2 | Medium | DESIGN said the 4-line sheets fit. | Corrected |
| F-3 | Medium | The "Start a new vault?" dialog overflowed at 2× (EN 168 px, TR 336 px). | Fixed: now `scrollable`, with a test. The Medications "Stop this plan?" dialog also overflowed and got the same fix. |
| F-4 | Low–Medium | The Medications pause/stop/resume refusal used a snack bar that ran past the bottom edge of the screen at 2×. | Fixed: it is now a line under the item's plan actions. The line wraps in full, is scrolled into view, is a live region, and is cleared on the next change. |
| F-5 | Low | "Inside the screen" in the test only checked width. | Fixed: the first and last lines are each scrolled into view and checked against the viewport. |
| F-6 | Nit | `FieldRefusal`'s doc comment was badly wrapped. | Reflowed |

After the fixes, the implementer's full-suite run gave 2485 passed and 1 skipped. Not checked: TIME_AMBIGUOUS cannot be triggered on a UTC host, so it is tested under a themed field instead; real fonts; real devices; real screen readers.
