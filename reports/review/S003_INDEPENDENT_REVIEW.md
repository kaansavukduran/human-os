# S003 independent review

Scope: commit `062dd82` against `7e7f273` (`git diff 7e7f273 062dd82`), with `docs/DESIGN.md` § S003, D-061 and G-78. Linux test host only. Synthetic data only. The review commits come after `062dd82` on the worktree branch, and none of them is pushed.

## Verdict

**APPROVE AFTER FIXES.** The hang bounds, the per-write temporary files and the D-061 typed-entry rule are sound. One **High** defect was introduced by the bounded close and is now fixed:

- When the app lock fired during a passphrase change, the vault key was zeroed while Argon2id was still deriving the new wrapping key.
- The change then stored a passphrase slot that wrapped the zeroed key. That write landed after the vault's single-instance lock had already been given up.
- Afterwards neither the old nor the new passphrase opened the vault. Only the recovery key did.

Three Low gaps were also fixed, each with a test. The remaining points are Low or Info and are listed below. After the fixes, CLAUDE.md rule 2 holds: no plaintext fallback, nothing is written before unlock, and nothing is written after the key is gone.

## Findings

| # | Severity | Area | Finding | Status |
|---|---|---|---|---|
| H-1 | **High** | Key, storage (rule 2) | `close()` now waits at most `storageCloseWait` (5 s). A passphrase change runs in the write queue: `exclusive` calls `replacePassphrase`, which runs `KeySlot.wrap(..., _key, ...)`. `wrap` keeps a reference to `_dataKey` across `await derive(...)`. If the app lock fires during that derive (Argon2id, 19 MiB × 2 by default, and the cost stored in the file when it unwraps), `EncryptedLogSink.close()` zeroes `_dataKey` in place. `seal` then wraps 32 zero bytes, and `_writeHeader` had no closed check, so it wrote the slot. Because `_rawWrites` was 0 during the derive, the vault lock had already been released, so a second window could open the vault while this write was in flight. A probe on `062dd82` confirmed the result: the caller is told "changed", `unlock(old)` fails with `NOT_AUTHENTIC`, and `unlock(new)` fails with `VAULT_HEADER_UNREADABLE`. Before S003, `close` waited for the whole queue, so this could not happen | **Fixed, `57e6811`.** `_rawWrite` refuses with `VAULT_LOCKED` once the sink is closed. A write that started before `close` still goes on: its lines were sealed before it began. New test `s003_review_test.dart` (the derive is held, the app lock runs, then the derive is released): nothing reaches the file, the caller gets `VAULT_LOCKED`, and the old passphrase opens the vault whole. It failed on `062dd82`. Mutation M12 is caught |
| L-1 | Low | Consistency | Saves queued behind the hanging write never run once the session stops writing, because each write closure checks `_lockedCode` first. But each caller still waited its own 20 s and was then told `STORAGE_NOT_RESPONDING` ("may or may not be saved"). The same happened after the app lock's close timed out. Nothing was ever shown as saved, but "may be saved" was false for these saves | **Fixed, `57e6811`.** `_bounded` registers each caller whose write has not started. `_stall()` and a timed-out `close()` refuse those callers at once with the session's code (`STORAGE_STOPPED`, `VAULT_LOCKED`), whose texts say "Nothing was written". That is true here. Two new tests failed before the fix. Mutation M13 is caught |
| L-2 | Low | Tests loosened | The I003, S001 and S003 tests changed their exact `<log>.tmp` checks into `tempsOf()`, which asked the code under test (`FileLogSink.isTempName`). A broken name check would therefore make "no temporary file left" pass vacuously | **Fixed, `2d28fa5`.** `tempsOf()` now matches any `<log>…tmp` file on its own. A new test pins exactly which files cleanup removes (see L-6). Mutation M19 (a looser name pattern) is caught |
| L-3 | Low | D-061 tests | Mutation M14 survived: dropping `l.second == 0` in `_instantsFor` broke no test. The check matters only when the offset changes by less than a minute, for example Amsterdam 1937 (+01:19:32 → +01:20, so the clock went from 24:00:00 to 00:00:28). Without the check, a typed `00:00` became 22:40:28 UTC, a moment when the clock read 00:00:28 | **Fixed, `3f49862`.** New test with an Amsterdam 1937 rule zone: `00:00` is refused (`TIME_DOES_NOT_EXIST`), `23:59` is 22:39:28 UTC and `00:01` is 22:41:00 UTC. M14 is caught |
| L-4 | Low | Words, bounds | `_bounded` times the whole queued task, including the CPU-bound Argon2id of a passphrase change, not only the disk. On a slow device the "Still saving: the disk is slow to answer" banner can appear after 2 s although the disk is fine. Past 20 s, the session stops saving (`STORAGE_NOT_RESPONDING`, then `STORAGE_STOPPED`). Nothing false is said about the data, and the change itself still completes or fails | Left. A proportionate fix would time only the line-1 write (derive outside the bound). This touches the S001 flow, so it is left for a later Forge |
| L-5 | Low | Tests | Mutation M20 survived: the app lock's bounded wait for a pending preferences save (`_appearance.pendingSaves.timeout(storageCloseWait)` in `human_os_app.dart`) is untested | Left. It needs a widget test with a hanging appearance store. Recorded here |
| L-6 | Low | Temp cleanup | Cleanup at open, encrypted vault: it runs under the vault lock, after `holdLock`. A session the app lock closed keeps the lock until its raw writes end, so no cleanup in this process can overlap a late write. The other files beside the vault are never matched: `<vault>.prefs`, `.prefs.tmp`, `.restoring`, `.before-restore-…`, the lock file, uppercase hex, 15 or 17 hex digits, and other logs' temporary files (new test in `57e6811`). Development build with a second window: there is no lock, so window B opening can delete window A's in-flight temporary file. A's rename then fails and is reported as `VAULT_WRITE_FAILED`, which is true. The one exception: if the log meanwhile grew to exactly the staged length, A would count the batch as stored | Left. Plaintext development only, and the same class as the I003 F-4 race (D-060) |
| I-1 | Info | Cost, races | `_stillHolds` reads the whole log once more and compares it byte by byte. Measured on a 100 MB file on this host: read 165 ms, read plus compare 370 ms. Peak memory during a batch is about three copies of the log (copy, staged bytes, re-read). This happens only per batch (an import); single saves still append. The check-then-rename gap remains for a second development window (as I003 F-4); the encrypted vault is one process at a time | Left. Proportionate. A chunked compare would save one copy if large vaults on phones become real |
| I-2 | Info | Memory | After the app lock, a hung write's closure still holds the record's JSON strings until the write ends. Dart strings cannot be wiped (G-37). The repository's state is dropped at close, the key is zeroed in place, and the buffers of `FileLogSink` hold sealed bytes only. S003's code makes no other copy of the key. The H-1 path held a *reference*, not a copy. A late write needs no key: its lines were sealed before it started | Left |
| I-3 | Info | Consistency | After a stall (not a close), a late write that succeeds updates memory, so the entry appears in Timeline while the banner still says "may or may not be saved". Both statements are true. After a close, nothing reaches memory (`_state?.apply`). Mutation M21 is caught | As designed (D-061) |
| I-4 | Info | Timers | `_bounded` timers belong to the caller's zone, so they are fake under `testWidgets` and cancelled when the write ends, which leaves no pending timer. `syncParentOf` deliberately uses a timer in `Zone.root`, so under fake time a hanging folder sync would need real time. No widget test hangs the sync, and the unit test uses real time | Left |
| I-5 | Info | Temp names | Mutation M09 (create without `exclusive`) survived. A collision needs two equal 64-bit random names, so the mutation is equivalent in practice | Left |
| I-6 | Info | D-061, stored data | Records are never re-parsed, so stored records are unchanged and no migration exists. Typed entries saved before S003 in a zone whose offset had seconds keep their minute-cut moment (for example 4 s off for Istanbul before 1910), so they will not match an imported line for the same minute. In a change of less than a minute (Istanbul 1910 `00:03`, Amsterdam 1937 `00:00`), the minute whose :00 never showed is now refused. That is the safe direction | Left |

## Checked, no defect

- **Late write after the lock (rule 2).** The late write lands only bytes sealed before it began, and needs no key. After the fix, nothing new is sealed or written once the sink is closed: sealing goes through `_key`, which throws, and every raw write goes through `_rawWrite`, which refuses. The vault lock is released only when the in-flight raw writes have settled, so a second instance cannot open while one is in flight (M05 is caught). If the late write throws, `finally` still releases the lock. Nothing goes to another sink and nothing is written in plaintext, so there is no plaintext fallback. Non-development web stays on memory.
- **What the UI says.** Nothing is ever shown as saved before the write lands: memory is updated after the write, and `_state?.apply` does nothing after close. `STORAGE_NOT_RESPONDING` is used only when the outcome is unknown. Invariants hold: S003 adds no record, state or value path, so missing ≠ zero and planned ≠ completed are untouched.
- **Restore and import switch.** `lockAndDrain` throws `StorageNotResponding` while a write hangs, so the vault file is never moved under a late write (M16 is caught).
- **D-061 across clock changes.** A round-trip probe on the device zone (`SystemLocalZone`) checked every whole-minute UTC instant in 36-hour windows around 12 dates (1905–2026). Each local reading with seconds 0 parses back to that instant, or is `TIME_AMBIGUOUS` with the instant among the candidates. Zones probed: Europe/Istanbul, Europe/Amsterdam, Africa/Monrovia, America/New_York, Australia/Lord_Howe, Pacific/Chatham, Asia/Kolkata, Europe/London and UTC. In total 213,970 round trips passed, 600 of them ambiguous. The probe was not committed. For whole-minute offsets the results equal the code before S003.
- **Text and layout.** EN and TR read correctly and say the same thing. The banner is a live region, at most 40 % of the screen, and scrolls inside. The S003 widget test passes in EN and TR at 320x640, 1× and 2×. The TR import text for several measurements says "all of them or none were saved", and the EN text says "may or may not have been saved, all of them or none". Both are true.

## Mutation probes

Each mutation was run against the S003 tests, the review test, the I003 atomicity and offset tests, and the S001 tests, under `TZ=Europe/Istanbul`. The first run caught 18 of 21. After `3f49862`, **19 of 21 are caught**: M14 is now caught too. The two survivors are M09 (equivalent, I-5) and M20 (L-5).

| Mutation | Result |
|---|---|
| M01 the "slow" state is never shown | caught |
| M02 the give-up never answers the caller | caught |
| M03 no early refusal once stopped | caught |
| M04 `close` waits without a bound | caught |
| M05 the vault lock is released at close, not when the writes settle | caught |
| M06 the content check compares the length only | caught |
| M07 no cleanup of leftovers | caught |
| M08 fixed `<log>.tmp` name | caught |
| M09 no exclusive create | survived (equivalent) |
| M10 a vanished temporary file counts as stored | caught |
| M11 the folder sync waits without a bound | caught |
| M12 a raw write is allowed after close (H-1) | caught |
| M13 queued saves are not refused (L-1) | caught |
| M14 no seconds-0 check | survived → caught after `3f49862` |
| M15 typed entry cut to the minute again | caught |
| M16 `lockAndDrain` waits without a bound | caught |
| M17 a stall without the banner | caught |
| M18 the state never returns to idle | caught |
| M19 looser temporary-name pattern | caught |
| M20 the app lock's preferences wait is unbounded | survived (L-5) |
| M21 a late write is applied after close | caught |

## Fixes

| SHA | What |
|---|---|
| `57e6811` | H-1: `_rawWrite` refuses after close. L-1: queued saves are refused at once. New `test/data/s003_review_test.dart` (the passphrase change racing the app lock, the two queued-save cases, cleanup leaves other files) |
| `2d28fa5` | L-2: `tempsOf()` in the I003, S001 and S003 stale-temp tests no longer asks `isTempName` |
| `3f49862` | L-3: Amsterdam 1937 test for typed entry across a change of under a minute |

## Test counts

| Run | Result |
|---|---|
| `dart format --set-exit-if-changed .` | 0 changed |
| `flutter analyze` | No issues found (after an unused import in the review test was removed, in the report commit) |
| `TZ=UTC flutter test` on `062dd82` (before the review) | 2151 passed, 1 skipped |
| `TZ=UTC flutter test` after the fixes (`3f49862`) | 2156 passed, 1 skipped (+5 review tests) |
| S003 tests, review test and I003 offsets, `TZ=Europe/Istanbul` | 42 passed |
| The same, `TZ=America/New_York` | 42 passed |
| New review tests (`s003_review_test.dart`) | 5 (3 failed on `062dd82`; the Amsterdam test passes there and fails under M14) |

NOT_RUN: a real hung disk or network mount, Windows, macOS, phones, release (AOT) builds, the web build.
