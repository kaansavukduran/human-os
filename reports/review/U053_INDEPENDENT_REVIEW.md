# U053 independent review

Scope: commit `3f9466d`. When the same save refusal repeats, it is now said again, once per press. On iOS and the web this uses `SemanticsService.sendAnnouncement`. On Android the line is rebuilt as a new live region. The line now has its own semantics container, and the import page counts its notices. Data is SYNTHETIC.

## Verdict

**APPROVE AFTER FIXES.** I found no double announcement. That covers the first refusal, new words, a rebuild without a press, hiding and showing the line again, and two presses at once.

- **Text direction** comes from `Directionality`, and the tests check it in both languages.
- **Semantics and screens.** On all five sheets, the semantics traversal is the same before and after the change, apart from node ids. The Q016, U052, I001, I003 and U053 tests pass (135), and the visible UI is unchanged.
- **Old code.** With the two lib files reverted, all 24 tests fail at the "same refusal again" step.

## Findings

| # | Severity | Finding | Status |
|---|---|---|---|
| F-1 | Medium | On iOS the announcement went out in the same frame as the double-tap and the scroll. Flutter's `Form` waits 1 s on iOS so VoiceOver does not cut it off. | Fixed `05caa46`: a 1 s timer on iOS. It is cancelled on dispose and on a newer attempt or new words, and checks mounted, active, attempt and words. Covered by a fake-time test. |
| F-2 | Medium | The test diffed two snapshots, so it never saw the frames in between. With a real asynchronous save, the old import page already re-read the refusal (refusal, then Saving…, then refusal). DESIGN overstated the import fault. | Fixed `05caa46`: the test now records every frame. Added an asynchronous import case. DESIGN is corrected, and the synchronous-store case with a fresh live region is removed, because no real save takes that path. |
| F-3 | Low | `_sayAgain` ignored `active`, so Nutrition's field-error line was said again, which contradicted DESIGN. | Fixed `05caa46`: only an active line is said again. |
| F-4 | Low | Missing cases: new words A→B, the Nutrition field error, and the plan and dose sheets. | Added in `05caa46` (39 cases) |
| F-5 | Info | On Android, the rebuild drops TalkBack focus if it was on the line. This is rare, because focus is normally on Save. | Noted in DESIGN as not verified |

After the fixes, the implementer's full-suite run gave 2309 passed and 1 skipped. Real TalkBack, VoiceOver and NVDA were not run.
