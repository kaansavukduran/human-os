# U052 independent review

Scope: commit `2797552` against `6f64e1c` (`git diff 6f64e1c 2797552`), with `docs/DESIGN.md` § U052. Linux test host only. Synthetic data only. The review commits come after `2797552` on the worktree branch, and none of them is pushed.

## Verdict

**APPROVE AFTER FIXES.** No High or Medium defect. Running Argon2id outside the disk timers leaves the S003 H-1 protection intact: no write lands after the sink closes, the key is still zeroed at once, the app lock still closes within `storageCloseWait` (5 s), and the single-instance lock is given up while a derivation runs. The five screens no longer say "saved" or "nothing written" when that is not known.

The review fixed one Low defect (the restore and import switch's drain wait still counted Argon2id) and one Low test gap (the Medications plan and dose sheets, the plan's state change and one-Save-at-a-time were untested). Each fix has a test that fails on `2797552`.

## Findings

| # | Severity | Area | Finding | Status |
|---|---|---|---|---|
| L-1 | Low | Bounds, honesty | `LogRepository.lockAndDrain` (the restore and import switch, `bootstrap.dart` `lockStorage`) waited for the writes in flight with `inFlight.timeout(giveUpAfter)`. That is 20 s of wall time, Argon2id included. The change page has no `PopScope`, so the user can leave a running passphrase change and start an import. If the derivation then took longer than 20 s, the switch stopped the session and the banner said the disk stopped answering while the disk was fine. That contradicts U052 point 1. Nothing false was said about data, and nothing moved the file | **Fixed, `3417a01`.** The drain wait uses the same `_DiskBound` as the save waits: stopped while a key is derived, started afresh after it. A real hang after the derivation is still given up after 20 s of disk work. New `test/data/u052_review_drain_test.dart` (2 tests). Both fail on `2797552`. The mutation "always arm the drain bound" is caught |
| L-2 | Low | Tests | Only the Medications item sheet was tested. The plan sheet, the dose sheet, the pause/stop/resume snack bar and the new one-Save-at-a-time guard had no test. Removing the `busy` guard, or narrowing the state change's catch back to `InputError`, broke nothing | **Fixed, `aa651af`.** New `test/widget/u052_review_medications_test.dart` (13 tests): the plan and dose sheets under a hang ("may or may not be saved", no record) and after a lock ("nothing was written"), EN 1× and TR 2× at 320x640; pause after a lock (snack bar text, plan stays active); two presses of Save before the first write lands store one record, for the item, plan and dose sheets. All 13 fail on the screens of `6f64e1c`. Mutations MA, MB and MC (below) are caught |
| L-3 | Low | Honesty | After a hang the sheet stays open and Save stays enabled. A second press is refused at once, and the sheet line changes from "may or may not be saved" to `STORAGE_STOPPED` "Not saved: … Nothing was written". The text is true for the second attempt, and the stopped banner above the page keeps saying the outcome is unknown. A hurried reader could still take it to mean the first entry was not saved. `u052_screen_save_states_test.dart` asserts this sequence, and the S003 screens behave the same | Left. Changing it needs a decision across every S003 screen (keep the first message, or disable Save after `STORAGE_NOT_RESPONDING`). Proposed for the next storage Forge |
| L-4 | Low | UI | The Medications sheets' `busy` flag is not state: Save is not disabled and shows no progress while a write runs, unlike Activity, Conditions, Nutrition and the feeling sheet. A second press does nothing, so there is no double write (L-2 test) | Left. Cosmetic. No false claim |
| I-1 | Info | Security | H-1 rechecked with the derivation outside the bounds. `KeySlot.wrap` still holds a reference to `_dataKey`. If the app lock zeroes it during the derivation, the slot wraps zeros, and `_writeHeader` → `_rawWrite` refuses with `VAULT_LOCKED`, so nothing reaches the file. `_header` is not updated. `s003_review_test.dart` exercises exactly this and passes. Mutation MH (drop the closed check) is caught. `unwrap`'s `kek` and `opened` and `wrap`'s `kek` are still zeroed in `finally`. The single-instance lock is released after `_rawSettled()`, which counts raw writes only, so a derivation never holds it. The repository's queue is held while a key is derived, but the app lock's `close()` waits at most 5 s whatever runs, then refuses queued callers | No change |
| I-2 | Info | Bound | "2 × 20 s": the change's bound is armed while it waits for earlier writes and reads line 1, stopped during each derivation, and re-armed in full after each. Between the two derivations it is re-armed and stopped again within a microtask, so the disk work before the first and after the second derivation is each bounded by `giveUpAfter`. That gives at most about 2 × 20 s of disk work, plus the derivations. It is documented in `docs/DESIGN.md` U052 #1 and on `outsideDiskBounds`. Acceptable: the app lock stays bounded at 5 s, and the derivations are bounded by `KdfParams` limits (Argon2id ≤ 1 GiB, ≤ 64 passes; a header replaced mid-change with the limits could take minutes, then fails with `VAULT_CHANGED`) | Accepted |
| I-3 | Info | Words | `changePassPreparing` "Preparing the new passphrase…" / "Yeni parola hazırlanıyor…" is also shown during the first derivation, which checks the current passphrase. Close enough for the user, and nothing about the disk or the data is claimed. The `VAULT_LOCKED` text ("locked before this could be written. Nothing was written") is true for every path that throws it: the sink's checks and the queue's refusals all come before any byte is written. EN and TR are complete, plain and say nothing about keys. The 2× layout at 320x640 is covered by the tests | No change |
| I-4 | Info | Honesty | `S.saveError` maps `StorageWriteRefused` codes without their own text (`CHECKPOINT_FAILED`, `VAULT_WRITE_FAILED`) to "This value could not be saved." Both are thrown only after the storage layer has established that nothing landed, so the text is true. Every other failure maps to `SAVE_FAILED` ("may not be saved"), which promises nothing. All Medications service calls make exactly one `appendRecord`, so a refusal really means nothing of that action was written. Invariants: no screen shows an entry before its write lands (planned ≠ completed), and no failure becomes an empty or zero value (missing ≠ zero) | No change |

## Mutation probes

Each mutation was applied to the code, the named tests were run, and the code was restored.

| Id | Mutation | Result |
|---|---|---|
| MA | Medications `saving`: no `if (busy) return` | Caught (new double-press tests) |
| MB | Plan state change catches `InputError` only | Caught (new pause test) |
| MC | Medications sheets catch `StateError` instead of `Object` | Caught |
| MD | `outsideDiskBounds` does not stop the waits | Caught |
| ME | `outsideDiskBounds` does not restart the waits | Caught |
| MF | `saveError` says `STORAGE_STOPPED` for a hang | Caught |
| MG | Change page never shows "Preparing…" | Caught |
| MH | `_rawWrite` writes after close (H-1) | Caught |
| MI | Vault does not pass `keyWork` | Caught |
| MJ | `VAULT_LOCKED` text removed | Caught |
| M20 | App lock waits for preferences without a bound | Caught (`u052_lock_prefs_wait_test.dart`, 4 of 4 fail) |
| — | Drain bound always armed (review fix undone) | Caught |
| Old screens | The five screen files of `6f64e1c` with U052's strings | All 40 `u052_screen_save_states_test.dart` tests fail, and all 13 new Medications tests fail. The uncaught refusal or hang left the sheet saying nothing |

## Commits

- `aa651af` U052 review: tests for the Medications plan and dose sheets, plan state and one Save at a time (L-2)
- `3417a01` U052 review: the switch's drain wait counts disk work only (L-1). Includes a note in `docs/DESIGN.md` § U052
- this report

## Checks

In `human_health_os/`: `dart format --set-exit-if-changed .` 0 changed (400 files), `flutter analyze` no issues.

`TZ=UTC flutter test`:
- On `2797552`: 2208 passed, 1 skipped, 0 failed.
- After the fixes: 2223 passed, 1 skipped, 0 failed (15 new tests: 13 widget, 2 unit).

Not verified: real slow phones, a real hung disk, Windows, macOS and the web build (as U052).
