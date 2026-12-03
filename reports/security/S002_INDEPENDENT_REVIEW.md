# S002 independent review: single-instance vault lock and directory sync

Scope: `git diff f4f280b..05e83d2` (3e48397 code and tests, 05e83d2 DESIGN "## S002", D-056, G-40, G-77). I read the code itself, not the commit messages or the design text. Synthetic data only. Linux host, Dart 3.13.5 and the Flutter SDK in `/opt/toolchains`; no web, Linux, Windows, macOS, Android or iOS build was made.

## Verdict

**APPROVE WITH FOLLOW-UPS.**

The lock and the sync do what D-056 says, and the tests are real: 9 of 10 mutations were caught (see below). One medium finding was fixed in this review: a set-aside ("start a new vault") did not take the lock, so it could move the live vault of another window. Two smaller fixes went in with it: the error numbers are now exact per platform, and the "still open" note now tells the person how to get out if they cannot find the other window. Nothing open blocks S002. The follow-ups are low or informational.

## Findings

| Id | Severity | Finding | Status |
|---|---|---|---|
| R-1 | Medium | `EncryptedVault.setAside()` renamed the vault without the lock. Window B shows the gate (unlock), window A then unlocks, and B's person picks "I lost both", then "Start a new vault": B renames A's live vault to `.locked-<time>`. A's next append is refused because the file is gone, and its line-1 replace and restore would act on a new file. No data is lost, since the bytes are kept under the new name, but A's session breaks and B has moved a vault that was open. | **Fixed**: `setAside` holds the lock while it moves the file and throws `VaultInUse` without moving anything. The gate shows the in-use step. 2 tests. |
| R-2 | Low | The fail-closed error set `{11, 13, 35}` was used on every POSIX system. On Linux 35 is EDEADLK, and on Apple 11 is EDEADLK. `F_SETLK` (non-blocking) never returns EDEADLK, so there was no effect in practice, but a number that does not mean "held" should not lock a person out. | **Fixed**: `lockRefusedByHolder` uses EACCES plus the platform's own EAGAIN (Linux and Android 11, Apple 35), and 32/33 on Windows. A table test covers it. |
| R-3 | Low (UX, lock-out) | The in-use step said only "Close that window, then try again." A window that is hidden, stuck or on another workspace, or a process left after a crash that did not exit, gives the person no way forward. | **Fixed**: the "still open" note (EN and TR) adds that restarting the computer or phone closes it and the data stays as it is. DESIGN row 3 is updated. It is still shown whole at 320x640 with 2× text (existing test). |
| R-4 | Low | App-lock race in one process. `_lock` shows the unlock gate first and calls `close()` (drain the writes, then release) afterwards. If the person presses Unlock before the release is queued, `acquire` finds this process's own entry in the register and the gate says "Open in another window". "Try again" recovers a moment later. To hit it, the passphrase has to be typed within the drain time. | Follow-up: `acquire` could wait for a release in flight from this process, or the gate could be shown only after `close()`. |
| R-5 | Low | `closeVaultOf` runs `await repo.close(); sink.close();` with no `finally`. Today `repo.close()` cannot throw, because `_recordWrites` always completes normally. If it ever did, the key would stay and the lock would leak in-process, which is the R-4 lock-out until restart. | Follow-up: `try { await repo.close(); } finally { sink.close(); }`. |
| R-6 | Low | `syncParentOf` is awaited inside each write. A sync that never returns (for example a hung network mount) holds the write and everything queued behind it. `Isolate.run` cannot be cancelled. The file's own `flush: true` fsync already had the same exposure before S002. | Follow-up, if wanted: a timeout on the sync (the isolate would be left running). |
| R-7 | Info | Comment and decision accuracy. D-056 says the calls are "`@Native` leaf calls", but `fsync` is (correctly) not a leaf call. `isLeaf` would stall the isolate's safepoint during a disk wait. The code is right and the text is slightly wrong. | Not changed (D-056 is the author's record). |
| R-8 | Info | `open` is called without `O_CLOEXEC`. A child process started at the same moment (`Process.start` forks) can inherit the read-only directory descriptor until it closes it. The descriptor holds no lock and gives no write access, so the effect is harmless. | None needed. |
| R-9 | Info | Opening the lock file through any other path in this process (for example, a person picking `…open-lock` in the backup file chooser) closes a handle and, on POSIX, drops this process's lock. The chooser only reads; the only effect is that a second window could then open the vault. | Accepted. The design already depends on the "one class opens it" rule. |
| R-10 | Info | Windows debug only: a hot restart leaves the old isolate's handle and its lock, and Windows locks belong to the handle, so the staging vault shows "in use" until a full restart. Development builds have no lock. | Developer note. |
| R-11 | Info | iOS: holding a file lock while suspended is fatal (0xdead10cc) only for files in a shared App Group container. The vault is in the app-private folder, so this does not apply today. | Keep the vault out of App Group containers. |

## 1. FFI safety

- **Signatures.** `int open(const char*, int, ...)`, `int fsync(int)` and `int close(int)` are declared with `Int32` for flags, fds and results. These are the correct C `int` sizes on every LP64 and ILP32 ABI Flutter targets.
  - `open` is variadic. The call passes only the two named arguments, and no `O_CREAT` means no mode is read. Named arguments of a variadic function go in the same registers as a plain call, also on Apple arm64, where only the variadic part goes on the stack. So the non-variadic binding is correct.
  - `O_RDONLY` is 0 everywhere. Leaving out `O_DIRECTORY` is fine for an fsync.
  - errno is not read. Any failure returns false, which is all the caller needs.
- **Memory.** The path is a Dart `Uint8List` (UTF-8 plus a NUL) passed through `.address`. That is allowed only for leaf calls, and the compiler enforces it. `_open` is a leaf call, so nothing is allocated natively and nothing needs freeing. No `package:ffi`.
- **Symbol lookup.** `@Native` without an asset falls back to a lookup in the process (libc, or libSystem on Apple). Resolution happens on the first call, not at load. A failed lookup throws an `ArgumentError`, which `catch (_)` in `fsyncDirectoryNow` catches (it catches Errors too), and the sync returns false.
  - Windows never calls it (`Platform.isWindows` guard in both functions).
  - Web never compiles it: `directory_sync_io.dart` is reached only through `storage_io.dart` and `data_files_io.dart`, and `storage.dart` exports `storage_io.dart` behind `if (dart.library.js_interop)`. The architecture test pins the importers.
  - The AOT and phone lookup is reasoned from the Dart documentation, not run (G-77 says so).
- **Isolate cost.** One `Isolate.run` per rename: a vault create, each line-1 replace (passphrase change, recovery), each sealed-preferences save, a set-aside, a restore switch and a backup save. The ordinary record append does not rename, so it has no sync and no isolate. The spawn is within the same isolate group, typically about a millisecond or less, and the fsync itself costs more. Acceptable.
- **"A failed sync never fails a finished write."** True for failures:
  - `fsyncDirectoryNow` catches everything;
  - `syncDirectory` catches isolate errors;
  - `syncParentOf` catches anything an injected sync throws;
  - no sync runs after a rename that failed.

  Mutation M6 (drop the `catch` in `syncParentOf`) is caught by a test. A hang is not covered (R-6).
- **Dependency review (rule 3).** `dart:ffi` is part of the SDK, not a package. D-056 records the decision, the alternative it rejected (`package:ffi`) and the platform limits (G-77). The record is thin: it does not mention the variadic `open`, the leaf-only `.address`, the process-lookup fallback or the error handling. With this review's FFI section it is adequate. Future FFI use should not lean on this entry.

## 2. Lock correctness

- **POSIX per-process semantics.** These are handled correctly:
  - one static register `_held` and one per-path queue `_serial`, keyed by absolute path;
  - the probe (`heldElsewhere`) returns early while this process holds the lock, so it never closes a second handle that would drop the lock (mutation M4 is caught);
  - a second acquire in the same process is refused (M8 is caught).
- **Release paths.**

  | Path | What happens | Mutation |
  |---|---|---|
  | App lock | `closeVaultOf`: drain, `sink.close()` (key zeroed, then release), then `await lockReleased`. | M5 caught |
  | Dispose | `HumanOsApp.dispose` calls `closeVault` without waiting for it. | M10 caught |
  | Failed unlock, create or recover | `_locked` releases in `catch`. | M1 caught |
  | Gate's `open` fails after unlock | `_openApp` closes the sink and waits for the release. | |
  | Recovery whose `changePassphrase` throws | The lock is released. The sink is not closed, so its key stays until GC; this was already the case before S002. | |
  | Set-aside | Now acquire, then release (R-1). | |

  `_FileHeld.release` is idempotent. No path releases early: the lock is given up only after the sink is closed and nothing of the session writes.
- **Two writers.**
  - Across processes the exclusive `F_SETLK` / `LockFileEx` call is atomic in the kernel.
  - The file is never deleted, so two holders can never be on two different inodes.
  - The shared-lock probe cannot give a false "free" that leads to two holders, because the real decision is the exclusive acquire. Two windows that both pass the probe race on acquire, and the loser gets `VaultInUse` before any key is derived (widget test).
- **Fail-open and fail-closed.**
  - Fail-closed only on a refusal by a holder (R-2 made the numbers exact).
  - Fail-open (`_Unenforced`) when the lock file cannot be opened or created, and on every other lock error (ENOLCK, EOPNOTSUPP, network shares).
  - The probe answers "free" on any open error.

  This matches D-056.
- **How dart:io reports the errors.** `RandomAccessFile.lock` throws `FileSystemException('lock failed', path, OSError(message, errno))`. `osError.errorCode` is the raw errno on POSIX and the `GetLastError` value on Windows. The non-blocking modes map to `F_SETLK` and `LOCKFILE_FAIL_IMMEDIATELY`. On Linux this was confirmed by the cross-process tests, which ran here and were not skipped.
- **Stale or orphaned locks.** The OS drops the lock when the process ends; the SIGKILL test shows it. There is no lock age and no owner id to go stale.

  The residual lock-out cases are:
  1. A process that never exits. R-3 now tells the person that a restart clears it.
  2. In-process: a release that never runs (R-4, R-5). An app restart clears it.
  3. A network file system whose lock server keeps a dead client's lock. This is outside the app.

  In every case the encrypted data is untouched and a restart (of the device, or of the remote machine) gives access back. There is no path that loses or rewrites data.

## 3. Storage rules (CLAUDE.md rule 2)

- **Development plaintext log.** It gets no lock (the `FileVaultLock` is built only in the vault branch of `createPlatformRepository`). Its renames now also get a directory fsync. That is a durability gain and writes nothing new.
- **Non-development web.** Memory only and unchanged; `vault_lock.dart` is pure Dart and the `_io` files are never compiled for web.
- **Before unlock.**
  - The probe writes nothing and creates nothing (tested).
  - `acquire` creates the data folder and the empty `.open-lock` when the person presses Create, Unlock or Recover. The file holds 0 bytes and says only that a vault lives there, which the vault file already says.
  - No record, key or passphrase byte is written before unlock.
- **Lock file contents.** Opened in append mode and never written. A test checks it stays empty after create, a passphrase change and close.

## 4. UI

- **Wording.** EN and TR are plain and need no prior knowledge. No error colour, a neutral icon, a header in the semantics tree, and the "still open" note as a live region. "Try again" is at least 48 dp and is disabled while it checks.
- **Whole text.** It is shown whole at 320x640 with 1× and 2× text in both languages. The existing tests cover the longer R-3 note in both languages at 2×, and they pass.
- **"Try again".** It inspects afresh (reads only). It moves on to unlock, create or the unreadable explanation, or shows the note again. It is tested both ways.
- **No other way in.** No memory-only session is offered here. That is a design choice and is acceptable, because the data is safe and R-3 gives a way out.

## 5. Tests and mutations

Each mutation was applied alone, `test/data/s002_vault_lock_test.dart` and `test/widget/s002_vault_in_use_test.dart` were run, and the line was restored.

| Mutation | Result |
|---|---|
| M1 failed open keeps the lock | caught (2) |
| M2 every lock error counts as "not held" | caught (4) |
| M3 no sync after the line-1 rename | caught |
| M4 probe ignores this process's own lock | caught (3) |
| M5 closing the sink keeps the lock | caught (4) |
| M6 a sync error escapes into the write | caught |
| M7 set-aside without the lock (R-1 fix) | caught (2, new tests) |
| M8 a second acquire in one process allowed | caught (4) |
| M9 `fsync` result ignored (always "synced") | **survived**: an fsync failure on a real folder cannot be produced in a unit test; the bool is informational only |
| M10 app dispose does not close the vault | caught (2) |

## Fixes in this review

Commit `613f32d`:
- `lib/src/data/local/encrypted_vault.dart`: `setAside` holds the lock (R-1).
- `lib/src/features/vault/vault_gate_screen.dart`: a set-aside refused as in use leads to the in-use step (R-1).
- `lib/src/data/local/vault_lock_io.dart`: `lockRefusedByHolder` with exact numbers for each platform (R-2).
- `lib/src/l10n/strings.dart` and `docs/DESIGN.md` (S002 row 3): the "still open" note says a restart closes it (R-3).
- Tests:
  - `test/data/s002_vault_lock_test.dart`: set-aside refused while held and allowed after, and the errno table;
  - `test/widget/s002_vault_in_use_test.dart`: "start a new vault" after another window unlocked leads to the in-use step and moves nothing.

Checks: `dart format`: no changes. `flutter analyze`: no issues. Full `TZ=UTC flutter test` (after the fixes): 1706 passed, 1 skipped, 0 failed.

## Not verified

- Any run on Windows, macOS, Android or iOS:
  - `LockFileEx` error codes and the shared-lock probe on Windows;
  - Apple EAGAIN = 35 in practice;
  - the `@Native` symbol lookup in AOT release builds and on phones.
- A web build, to confirm it still compiles. The conditional export was checked by reading the code only.
- macOS `F_FULLFSYNC`, and a power-loss test of the directory sync.
- Network file systems (NFS, SMB) and their lock behaviour.
- A screen reader, and the screen matrix.
- A real second Human OS window. The cross-process tests use a second Dart process with the same `FileVaultLock` class, not the app.

## Integration gate follow-up

The Linux integration gate (`flutter test integration_test -d linux`) failed 3 of 13 tests in `integration_test/heartbeat_test.dart` after S002. The test side was wrong; the app behaved as designed. Each test simulated a relaunch inside one process but skipped what a real exit does (the vault closes and the process ends, which gives up the lock):

- F006 production gate: the file listing expected only `vault.hhosvault` and `vault.hhosvault.prefs`. S002 adds the empty lock file `vault.hhosvault.open-lock` (DESIGN S002 row 1). The listing now includes it, and a new check asserts the file is 0 bytes (nothing is written into it). The relaunch now waits until the closed app has given up the lock before it starts again.
- F006 recovery and key loss: the session from `create`, and later the one from `recover`, were never closed. So the unlock with the old passphrase was refused as `VaultInUse` before any key was derived, instead of `CryptoFailure`. The test now closes each session through the app's own `closeVaultOf` before the folder moves and before the old passphrase is tried. New checks: the lock is free after the refused unlock (the failure path gives it up) and after the set-aside.
- F007 production: the first session was opened directly and never closed, so the relaunched gate showed "Open in another window", with no passphrase field. The test now calls the session's `closeVault` (the app lock's close) and checks the lock is free before the relaunch.
- F005-S3 passed, but its three relaunches relied on the app's unawaited close on dispose winning a race. They now use the same `exitApp` helper: dispose the app, then wait (bounded, 10 s) for the release.

No assertion was removed or loosened. Real files, a real relaunch through `startApp`, and the no-plaintext checks stay as they were.

Observations, not changed (no person is trapped):
- After the app lock, the gate shows Unlock at once, and the vault closes right after, once any write in flight finishes. An unlock sent inside that short window would meet this process's own lock and show the in-use step. "Try again" then opens the vault. A later slice could make the gate wait for the pending close.
- The in-process register is keyed by path. A vault folder renamed while this process holds it is not recognised under its new path. A second opening in the same process could then succeed, because POSIX locks belong to the process. Across processes the OS lock still refuses it. The app opens one vault at a fixed path per process, so this path is only reachable from tests.

Checks: integration gate 13 of 13 passed (two runs); `dart format`: no changes; `flutter analyze`: no issues; full `TZ=UTC flutter test`: 1706 passed, 1 skipped, 0 failed.
