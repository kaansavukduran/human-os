# Q016 independent review

Scope: commits `922dd3c..a976782` (`22c4871` fixes and tool changes, `a976782` the matrix report). Code read with `git diff 922dd3c a976782 -- . ':!reports'`, plus `reports/runtime/screen-matrix/22c4871afafd/Q016_REVIEW.md` and the `## Q016` section of `docs/DESIGN.md`.

## Verdict

**APPROVE AFTER FIXES.** The storage change is correct and keeps CLAUDE.md rule 2. VAULT_WRITE_FAILED is honest on the web and on the desktop. No tool change loosens a check. I found two Low defects in `InViewWhenShown` and fixed them. I also found one untested guard and one assumption that only a real browser can check, and added tests for both.

## Findings

| # | Severity | Finding | Status |
|---|---|---|---|
| F-1 | Low | `InViewWhenShown` scrolled only when the words changed. If a person scrolled up and pressed Save again, the same refusal came back with the same words, and the line stayed out of view. Save is pinned, so this is easy to do. That is the "Save seemed to do nothing" fault Q016 set out to fix, and it was still there on all five sheets at 1× on 320 dp (for example, feeling: the line sat at 580..720 under a view that ends at 567). | Fixed `d87caea` |
| F-2 | Low | Nutrition passed `active: _errorField == null`. `FOOD_LABEL_BASIS_REQUIRED` names the field `per`, which is a row of chips with no focus node. So neither the field nor the line came into view: the line was at y 1576 (1×) and 3988 (2×) in a 640 px window. That line is the only place this error is shown. This was there before Q016, but Q016's new guard kept it. | Fixed `d87caea` |
| F-3 | Info (test gap) | The `active` guard, which stops a scroll fight between the field and the line, had no test. Removing it passed the whole widget suite. | Test added `6e957a6` |
| F-4 | Info (test gap) | Q016 relies on two things that the VM stand-in cannot show: a real `QuotaExceededError` from `setItem` is caught by `catch (_)`, and the old value is kept whole. | Chromium test added `6e957a6` |
| F-5 | Info | A refusal that repeats the same words is not announced again, because the live region's text did not change. This was the case before Q016 (U052) and affects every sheet. | Left (see below) |
| F-6 | Info | `SlotLogSink.appendLines` calls `slots.get` outside the `_set` try. If localStorage starts refusing reads during a session (rare, development only), the browser's raw error still escapes as SAVE_FAILED ("may not be saved"). The repository then marks the tail open, so the next write adds an empty line, which the parser skips. The import page still falls back to `e.runtimeType` for an error without a code. | Left |
| F-7 | Info | When the key is missing (storage cleared while the app is open), `appendLines` writes the new lines with no header. The next open then works in memory as "unreadable". This has been there since I002 and affects development web only. | Left |

## The six points

1. **Storage rules.** `SlotLogSink` is built only in `storage_web.dart` after `profileGate(config)`. `profileGate` returns a memory repository unless `mayPersistUnencrypted` (development), so non-development web is still memory only. Q016 adds no new write path and no plaintext. The empty-line corruption is fixed at its source:
   - A refused `set` is now `StorageWriteRefused`. `LogRepository._append` rethrows that without setting `_tailOpen`.
   - The batch path only clears `_tailOpen` after the write has landed.
   - A slot that does not end in `\n` (`_tailOpen` at open) is still closed by the next write that lands. A refused attempt to close it leaves the flag set (the I002 review test checks this after a refused batch).
   - `setItem` replaces a value whole or not at all, so a slot cannot be partly written. Empty lines already left by the old code are skipped by `parseVaultLog` (`trim().isNotEmpty`).
   - Checked in real Chromium: three refused writes in a row leave the value byte-identical.
2. **Honesty.**
   - On the web, the only code in `_set`'s try is one `setItem`. It throws before it changes anything, so VAULT_WRITE_FAILED there always means nothing was written. A quota error cannot happen after a partial write.
   - On the desktop, VAULT_WRITE_FAILED comes only from the temp-file-and-rename batch. The case where a rename fails but actually moved the file is detected and reported as stored.
   - Errors whose outcome is unknown stay `STORAGE_NOT_RESPONDING`.
   - The EN/TR wording only promises what is true: nothing was written, and earlier entries are unchanged.
3. **InViewWhenShown.**
   - No layout cycle: the scroll runs in a post-frame callback and calls no `setState`.
   - It does not move focus. The `Semantics(liveRegion)` child is passed through unchanged.
   - It jumps rather than animates, which suits reduced motion. (FieldFocus's 200 ms animation was already there and ignores reduced motion; that was not in scope.)
   - Doing `keepVisibleAtEnd` then `keepVisibleAtStart` is right for a line taller than the view (mutation below).
   - Scroll fights: Activity, Conditions and Feeling hide the line when the error is on a text field. Medications passes only `looseError`. Nutrition's guard is now based on whether a field has a focus node (F-2), and a test pins it (F-3).
   - Repeated refusals: F-1.
4. **Tool changes.** I worked out each one again from the code:
   - **Semantics node instead of span.** The node that owns the label has the text's laid-out rect, or for the import notice the padded live-region box, which is larger. So this is the same check or stricter. It never resolves to a large container, because `ancestor-or-self::flt-semantics[1]` of the label is the label's own node.
   - **Top bar's bottom as the top.** Only ever raised above 56 px: stricter.
   - **Whole height as the tallest box during a sweep.** A clipped box is never taller than the real one: stricter.
   - **Snack bar judged while shown.** It cannot be scrolled back to. `refused_save_in_view` still checks it, with 0.5 px slack, which is tighter than the 2 px elsewhere. The pitch measure is used at 1× and at 2×. If 1× were a single line, it would fall back to the padded box height, which can only make the ratio fail, not pass falsely.
   - **`theme_applied`.** `#223234`/`#e8eded` match `human_os_theme.dart:165`. They are a surface of the same theme, so the dark/light rule still tells the themes apart. Counting each pixel once is stricter.
   - **The new checks are strict.** They require the exact text and an identical stored log, and a store that was not full fails the cell.
   - No real defect is hidden.
5. **Tests and mutation probes** (each run, then reverted):
   - `SlotLogSink` without the try/catch: `q016_slot_refused_test`, both tightened I002 tests and the I002 review test fail (4 tests).
   - The pre-Q016 `slot_log_sink.dart` under `--platform chrome`: the new browser test fails.
   - `keepVisibleAtStart` removed: 13 of the 2× tests in `q016_full_store_test` fail.
   - `active` guard removed: before, 0 tests failed; now the new Nutrition field test fails.
   - My fixes reverted (lib only): all 7 new in-view tests fail.

   The two tightened I002 tests are a legitimate change. They expected "any `StateError`" from the stand-in's raw error, and they now expect `StorageWriteRefused` `VAULT_WRITE_FAILED`. Their checks that the store is unchanged, that the open tail is closed and that the records read back are unchanged.
6. **CLAUDE.md invariants.**
   - No plaintext outside development.
   - No new dependency. `dart:js_interop` is in the SDK and only the test uses it.
   - The only data is synthetic.
   - No secrets.
   - A refused write is never shown as saved (missing ≠ zero, planned ≠ completed: not affected).

## Fixes

- `d87caea`:
  - `InViewWhenShown.attempt`: a count of answers to the sheet's save, kept by Activity, Conditions, Nutrition, Feeling and the Medications sheet mixin. A new count brings the line into view again.
  - `FieldFocus.brings(field)`: Nutrition's guard now depends on whether the field has a focus node.
  - Tests in `test/widget/q016_review_in_view_test.dart`.
- `6e957a6`:
  - `test/data/q016_browser_full_store_test.dart` (`@TestOn('browser')`).
  - The Nutrition scroll-fight test.

## Left, and why

- **F-5.** Announcing the same message again needs a policy decision for every sheet (clear the line and set it again, or use `SemanticsService.announce`). It is not specific to Q016 and has to be checked with real screen readers, which are NOT TESTED here.
- **F-6, F-7.** These affect development web only and need storage to fail in a way the browser seldom does. Neither writes plaintext outside development or loses data that was saved. They are good candidates for a later FORGE.
- **The import page with the same notice twice.** It is not brought into view again, because "Add" sits right under the notice, so pressing it already shows the notice's end.
- **The matrix was not re-run.** The fixes only add a scroll in cases the matrix does not exercise (a second refusal, the basis error). The widget tests cover them.

## Test counts

In `human_health_os` at `6e957a6`:
- `dart format --set-exit-if-changed .`: 0 changed.
- `flutter analyze`: no issues.
- `TZ=UTC flutter test`: **2266 passed, 1 skipped, 0 failed** (Q016: 2258 + 8 new). The 8 new VM tests are 7 in-view tests and 1 scroll-fight test.
- `flutter test --platform chrome test/data/q016_browser_full_store_test.dart` (Chromium at `/opt/pw-browsers/chromium`): 1 passed.

A widget or browser unit test is not a runtime test of the app. Real phones, iOS, Windows, macOS, Firefox, Safari and screen readers remain NOT TESTED.
