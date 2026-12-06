# W001 independent review

Scope: commit `8d2f3b8` (tests, a test helper and the `## W001` section of `docs/DESIGN.md`; no app code). Data is SYNTHETIC.

## Verdict

**APPROVE.** Both root causes reproduce and every original guarantee is kept. No handle of the app stays open in real use.

- **s002, errno 33.** The open vault holds an exclusive lock on the whole `.open-lock` file (`vault_lock_io.dart`). Windows locks are mandatory, so the test's `readAsBytesSync` was refused. On POSIX the old read had a worse side effect. Closing that second handle dropped the process's own fcntl lock: a probe in another process was REFUSED while the lock was held and GOT the lock after `readAsBytesSync()`. The new `lengthSync() == 0` reads the size from metadata without opening the file, so it still proves no byte was written and keeps the lock. The read of the contents after release is kept.
- **u049, errno 32.** With the new wait removed, the test failed 3 times out of 3 on Linux, in EN and TR, with `vault.log.prefs` still open. In real use `readAsString` and `writeAsBytes` close the file before their future completes, and `FileLogSink`, the preferences file and the lock all close in `finally`.
- **`test/data/open_handles.dart`.** It is deterministic on Linux, since each test file runs in its own process. On Windows and macOS it returns null and the check is skipped. On Windows the delete in teardown still checks, but nothing checks on macOS.

## Findings

| # | Severity | Finding | Status |
|---|---|---|---|
| F-1 | Low | The note said all three tests failed "since S002". The u049 tests were only added in U049. | Fixed |
| F-2 | Low | The note did not say that on POSIX the old read silently dropped the process's own lock. | Fixed |
| F-3 | Low | The u049 wait gave up silently, so `identical(c.store, second)` was never asserted. | Fixed: assert added |
| F-4 | Low | "Cannot check" (null) passes without leaving a trace. Possible fixes: print a note, or use `lsof` on macOS. | Left; recorded as not verified in the note |
| F-5 | Low | The whole-suite audit run has no saved receipt. | Fixed: the note now marks it NOT VERIFIED |
| F-6 | Low | Outside this commit: `AppearanceController.adopt` does not wait for pending saves. On Windows, a rename of a save could fail while the adopt read still holds `vault.log.prefs`, which would show "may not be saved". The window is a few ms right after unlock. | Left for a later FORGE (Windows prefs adopt/save race) |

Checks: both changed test files passed 5 runs out of 5 on Linux. A real Windows run is CI only.
