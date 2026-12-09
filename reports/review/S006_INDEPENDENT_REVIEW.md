# S006 independent review: rotation follow-ups (D-063)

Range reviewed: `5632cb6..57a7368` (5 commits). Reviewer: independent adversarial pass. Data used: SYNTHETIC only. No `lib` change by this review.

## Verdict

**PASS, no fix needed.** Every claim holds in code and in tests, and every mutation that changes behaviour is caught. No defect of Medium or higher severity was found. Four Low or Info items stay open (F-1 to F-4). None of them touches health data, the storage rules or the invariants.

## Claims checked

| Claim | Result | Evidence |
|---|---|---|
| F-2: line 1 compared before each append, as well as the size (`FirstLineReadable`, file and memory stores) | Holds | `_syncIfStale` → `_headMoved()`; `FileLogSink.firstLine` and `MemoryLogSink.firstLine`. `_head` is set at open, create, sync and `changePassphrase`. Where it is not refreshed (`replacePassphrase`, rotation), `_stale = true` forces a re-read. Mutations A and B are caught |
| A rotation elsewhere is refused with `VAULT_CHANGED` before sealing | Holds | `_syncIfStale` runs before `_sealLine` in `appendLine` and `appendLines`. After a rotation no entry opens with the old key (`nextSeq == 0 && unreadable > 0`). The refusal repeats on every later append because `_head` stays stale |
| A passphrase change elsewhere is picked up and saving continues | Holds, safe | The re-read adopts the stored header only when the vault id matches and the entries open with this session's key, so the data key is unchanged. The header's passphrase slot is not re-verified, but every later use checks it again: `replacePassphrase` and the rotation unwrap the stored slot and compare it with the session key. Only a writer with file access could forge line 1, and such a writer can already destroy the vault |
| Line-1 read is bounded | Holds | 4 KiB chunks. Reading stops at the first newline, or after at most 1 MiB + 4 KiB. A file with no newline or a huge line 1 costs at most that one bounded read per append. A cut-off or undecodable head never compares equal, so it falls back to a full re-read and the header check, as before |
| The line-1 read stays within the hanging-write bounds (S003) | Holds | `appendRecord` and every other write go through `LogRepository._serial` → `_bounded`, and `_syncIfStale` runs inside that run. A hung `firstLine` therefore reports "slow" at 2 s and gives up with `STORAGE_NOT_RESPONDING` at 20 s, as a hung `size()` or `read()` already did |
| F-3: one preferences store per opened vault, shared by appearance saves and the rotation | Holds | `encrypted_vault.dart` builds `preferences` once and passes the same object to `OpenedVault` and `rotateKeyOf`. Mutation J (two instances again) is caught |
| One queue; `sealAgainAround` does read + rotate + re-seal as one step | Holds | `_serial` in `SealedAppearanceStore`. Mutations C and D are caught. Failed ops do not block the queue (`onError` swallowed on the chain only) |
| No deadlock between `LogRepository.exclusive` and the preferences queue | Holds | Lock order is always repository → preferences. No preferences operation (`load`, `save`, `sealAgainAround`'s own I/O) calls into the repository or its queue. `sealPreferences` is synchronous and throws `VAULT_LOCKED` after close |
| Own exclusive `<vault>.prefs.<16 hex>.tmp` per write; a failed write removes its own temporary file | Holds | `sealedPreferencesBeside`. Mutation E is caught by the two-store test. The log's temporary-name matcher and the preferences matcher cannot match each other's files (`<vault>.<hex>.tmp` vs `<vault>.prefs.<hex>.tmp`) |
| Leftovers (incl. old `.prefs.tmp`) removed once per opened vault before the first read | Holds | `_tidy` is the first step of the first queued operation. Mutations F and K are caught. A live temporary file from this same process is not deleted: within one store the cleanup runs before any write. Across an app lock and unlock, `AppearanceController.adopt` waits for the previous store's saves (`_saving`) before `next.load()` |
| Widget tests: leaving after the key is shown writes nothing; the old recovery key still opens | Holds | 2 tests. They pass on old code by design (the behaviour already held). They catch W1 (rotate on dispose with the shown key: both fail) and W2 (rotate when "I wrote it down" is pressed: test 1 fails) |
| `debugKeyCopy`; 4 temporary key copies zeroed | Holds | 4 copies: the check, the new key and the two slot unwraps in `_checkRotated`. Mutations G and L (the S005 M8 gap) are now caught |
| D-063 recorded | Holds | `project_state/DECISIONS.md`. Its Why, Rejected and Limits match the code |
| Full suite 2837 pass, 1 skip | Holds | re-run by this review at `57a7368`: 2837 passed, 1 skipped |

## Findings

### F-1 Low, OPEN: `debugKeyCopy` is a public mutable field that is live in release builds
`EncryptedLogSink.debugKeyCopy` is not annotated, and nothing keeps it out of release builds. Any code in the process that holds the sink can set it and receive the new data key's bytes during a rotation. Without the hook, those bytes are reachable only through the private `_dataKey`.

In practice the exposure is nil. The app never sets the hook, and all Dart in the process is first-party, already able to seal and open with the key. Still, it departs from the codebase's existing global seam, `@visibleForTesting debugAppLockStepFault`, and from the injected `at:` parameter style of `rotateDataKey`.

Suggested change: call the hook only inside `assert(() { debugKeyCopy?.call(k); return true; }())`. Release builds drop asserts, so the hook would never receive a key there. If `package:meta` becomes a direct dependency after a recorded review, also add `@visibleForTesting`.

Not fixed: no test can fail on the current code, because `flutter test` always runs with asserts enabled.

### F-2 Low, OPEN: a preferences write that hangs now stops the whole session's saving during a rotation
The rotation waits in the preferences queue while inside `LogRepository.exclusive`. A theme or language save that hangs on the disk (preferences writes are not bounded by the repository) holds the rotation until the 20 s give-up. After that the session stops writing (`STORAGE_STOPPED`) until the next unlock.

Before S006 the rotation only read the preferences, and the earlier save was not waited for. D-063 says "holds the rotation's start", but not that saving stops. The preferences file sits on the same disk as the vault, so a disk that hangs there would usually hang the vault write too. Data-safe, because nothing is written.

### F-3 Info, OPEN: stale doc reference
The doc comment on `sealedPreferencesBeside` (`storage_io.dart`) points to `[SealedAppearanceStore.removeStaleTemps]`, which does not exist. The real hook is the `removeTemps` constructor argument, run by the store's first queued operation. The analyzer does not flag it because the `comment_references` lint is off.

### F-4 Info, OPEN: synchronous folder listing on the UI isolate
`_removeTempsOf` uses `existsSync`, `listSync` and `deleteSync`, once per unlock. The folder is the app's own data folder (`UserData/` in portable mode, the app folder elsewhere) and holds a handful of files plus checkpoint backups, so jank is unlikely. `HHOS_DATA_DIR` can point anywhere, though. A very large or slow folder, such as a network share, would block the screen for the time of the listing. The log's own `removeStaleTemps` uses an async listing, and that would also serve here.

### Notes (not defects)
- One extra open, read (≤ 4 KiB in practice) and close per append or batch, on top of the earlier `stat`. This is negligible next to the append itself and stays inside the disk bounds. On Windows, the short read handle could make another window's rename fail at that instant. That window's rotation is then refused and nothing changes. An append already opens the file in the same way.
- The line-1 compare uses the literal first line, while `_firstLine` (header parse) skips leading blank lines. The app never writes a leading blank line, so this matters only for a hand-edited file. A rotation of such a file elsewhere would go unseen until its size changed. Same exposure as before S006.
- After another window's rotation on a lockless file system (G-40), this session's later preference saves still seal under its old key and can overwrite the other window's re-sealed preferences. They then read as unusable and fall back to the defaults. Display preferences only.

## Mutations tried
On `lib` at `57a7368`, each mutation applied alone and then put back. Data mutations were run against `test/data/s006_rotation_followups_test.dart` and W1/W2 against `test/widget/s006_leave_rotation_test.dart`.

| Mutation | Result |
|---|---|
| A line-1 compare removed from `_syncIfStale` | caught |
| B `FileLogSink` no longer `FirstLineReadable` | caught (real-files case) |
| C `sealAgainAround` outside the queue | caught |
| D `save` outside the queue | caught |
| E one fixed `<vault>.prefs.tmp` (exclusive create) | caught |
| F leftover cleanup not run | caught |
| G slot key in `_checkRotated` not zeroed | caught |
| I `_head` not updated by `changePassphrase` | survived (equivalent: the next append re-reads once) |
| J rotation given its own preferences store again | caught |
| K legacy `<vault>.prefs.tmp` not matched | caught |
| L `fresh` not zeroed (S005 M8) | caught |
| W1 page `dispose` rotates with the shown key | caught (2 of 2 fail) |
| W2 "I wrote it down" rotates | caught (test 1 fails) |

## Tests run
- `flutter analyze`: no issues. `dart format --set-exit-if-changed lib test`: 0 changed.
- `test/data/s006_rotation_followups_test.dart` 9, `test/widget/s006_leave_rotation_test.dart` 2: pass.
- Full suite `TZ=UTC flutter test` at `57a7368`: 2837 passed, 1 skipped (17 min).

## Not verified
- Windows and macOS rename and share-mode behaviour with the new per-append read handle.
- Timing of a real hung disk.
- A large or slow data folder for the synchronous listing.
- Phones, a real power loss, a screen reader, the screen matrix.
- `run_gate.py` was not run, as instructed.
