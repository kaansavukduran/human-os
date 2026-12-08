# S005 independent review: data-key rotation (G-33 second slice, D-062)

Range reviewed: `0673e58..da9d0f5` (first labelled S002, renamed S005). Reviewer: independent adversarial pass. Data used: SYNTHETIC only.

## Verdict

**PASS after one fix.** The design holds: nonces, associated data, verify-before-rename, the whole-log comparison, the key swap after the rename, refusals and the UI flow all check out in code and tests. One real defect was found and fixed (F-1, High): a rename that landed but was reported as failed made the session keep the old key, tell the person "nothing was changed", and seal the next record under the old key into the new file, where it could not be read after a restart. Two Low items stay open (F-2, F-3).

## Claims checked

| Claim | Result | Evidence |
|---|---|---|
| Passphrase checked against the stored slot, before the key is shown and again in the rotation | Holds | `checkPassphrase`, `rotateDataKey` (slot unwrap, `_sameBytes` with the session key); widget test "wrong: nothing written"; mutation M14 not needed (same code as S001) |
| New recovery key shown once, two groups typed back before any write | Holds | `rotate_key_screen.dart` `_rotate` only from the confirm step; widget test checks `raw.text` unchanged after a wrong group |
| Leaving after the key is shown writes nothing; the old recovery key still opens | Holds (code reading) | `rotate()` is called only by the "Rotate the key" button; `dispose`/"Back" drop the key. No widget test leaves at that step (gap, low) |
| `VAULT_NOT_WHOLE` for any unreadable or missing entry | Holds | `before.unknown > 0`; mutation M13 caught |
| Fresh data key, same passphrase, new recovery key, fresh salts | Holds | `randomBytes(32)`; `newKdf()` called per slot (`KdfParams.forNewKey` draws a 16-byte salt) |
| Every entry re-sealed under its own sequence number and the same vault id | Holds | `_sealWith(fresh, vaultId, i, …)`; since `unknown == 0`, entries are exactly sequences `0..n-1`, so `i` is the original number; same `_entryAad` function as normal appends |
| Nonce misuse | None found | `seal` draws a fresh 96-bit random nonce on every call; no path seals with a given nonce; the old key is never used to seal during a rotation |
| Temp file written, read back from disk, both slots and every entry checked | Holds | `replaceVerified` verifies `decodeLogBytes(tmp.readAsBytes())`; mutations M1, M2, M3, M4 caught; M15 (slot not compared with the new key) **survived** and is now caught by a new test |
| Rename only while the log is unchanged | Holds | full decoded text compared (not length or mtime); M9, M17 caught. Between the check and the rename only this process can write (queue + D-056 lock), except on file systems without locks (G-40) |
| Folder synced | Holds | `syncParentOf` after the rename |
| Key swap after the rename, old bytes overwritten, temp key zeroed | Holds | `onReplaced` → `_dataKey.setAll`; `fresh.fillRange` in `finally`; M5 caught. Zeroing of `fresh` is not observable by any test (M8 survived; open, low) |
| Inside `LogRepository.exclusive`; refused after the session stopped writing; `KEY_ROTATION_RUNNING` | Holds | M10, M12 caught; a write queued behind the rotation runs only after it and seals with the key in the buffer at that time (the swapped one) |
| A write between the rename and the swap sealed under the old key | Not possible in the normal path | appends wait behind `exclusive`; `onReplaced` runs right after the rename. **Possible in the failure path: F-1** |
| Backups wait during the switch | Holds, but the wait is not needed in practice | `readBoth` opens synchronously after its read; M6 survived (equivalent in practice) |
| Old checkpoint backups opened with the new key and misreported | Not found | a restore unwraps the backup's own slot with the typed secret (`backup_bundle.dart`); the live import compares `liveRaw` and refuses a rotated vault (`IMPORT_VAULT_CHANGED`) |
| Preferences re-sealed; crash between rename and re-seal | Holds as documented | old-key prefs open as `unusable` → defaults; the next change the person makes overwrites the file; nothing fails forever. M11 caught |
| Leftover temp picked up as the log | No | no reader opens `<log>.<hex>.tmp`; `removeStaleTemps` removes it at the next open, under the vault lock (crash tests) |
| No plaintext on disk | Holds | crash tests read the leftover temp and the log for record text |
| Storage rules: only an encrypted vault; development plaintext log and memory-only web never offer it | Holds | `rotateKeyOf` only for a `VerifiedReplaceable` raw store under an `EncryptedLogSink`; `servicesFor` drops it otherwise; widget test "development build and memory-only session: not shown" |
| New recovery key not logged | Holds | `logEvent` gets the event name and the error only; the key lives in page state |
| EN and TR complete and plain | Holds | widget tests EN/TR at 320x640 1x/2x, no English in TR |

## Findings

### F-1 High, FIXED: a rename reported as failed that did land left the session on the old key
`FileLogSink.replaceVerified`: when the rename threw, the temporary file was gone and the log did not read back exactly as the new text (a read error, or any change right after), the code threw `StorageWriteRefused('VAULT_WRITE_FAILED')`, whose contract is "log unchanged". So:
- the page said "Nothing was changed: the old recovery key still opens this vault" while the file on disk was the new one (only the new recovery key opens it);
- the session kept the old data key; the next save passed `_syncIfStale` (it checks only the vault id) and sealed a line under the **old** key into the **new** file. After a restart that record cannot be read (shown by the new test on unfixed code: `unknown` 1, expected 0).

Fix (three parts, each caught by its own test, mutations M19, M20, M18):
1. `storage_io.dart`: in that case the error is passed on as it is (outcome not known), never as `StorageWriteRefused`.
2. `vault_envelope.dart` `rotateDataKey`: after any failure of the write, if the stored file starts with this rotation's own line 1 (fresh salts and nonces make it unique), the checked file is in place: the session takes the new key and the rotation counts as done.
3. `vault_envelope.dart` `_syncIfStale`: a file none of whose entries opens with the session's key is refused with `VAULT_CHANGED` before any line is sealed (also covers an unknown outcome the read in part 2 could not settle).

Tests: `test/data/s005_review_test.dart` (4 tests; 3 failed on the unfixed code, the fourth covers M15).

### F-2 Low, OPEN: another window's rotation keeps the file size
On a file system without locks (where D-056 opens without the lock, G-40), a rotation in another window produces a file of exactly the same size (same plaintext lengths, same nonce and slot lengths). A session that compares sizes before appending does not look, and appends under its old key. The F-1 guard catches it once the size differs (the review test has the other window save once). Reading the whole file before every append would close it at a cost; left with G-40.

### F-3 Low, OPEN: preference read and re-seal bypass the appearance save queue
`rotateKeyOf` calls `openStored`/`storeSealed` directly, not through `AppearanceScope`'s queue (S004, W001 review F-6), and the prefs writer uses one fixed `<vault>.prefs.tmp`. A preference save that runs at the same time as the re-seal can race: a lost choice (already in D-062 limits) or, on Windows, a refused rename shown as "may not be saved". Display preferences only, no health data.

### Notes (not defects)
- A vault with a torn last line (an interrupted earlier write) is `VAULT_NOT_WHOLE` and can never be rotated; documented in D-062 limits.
- The recovery key is in a `SelectableText` (it can be copied); the screen does not block screenshots. Same as first setup.

## Mutations tried

On `lib` at `da9d0f5` against `test/data/s005_key_rotation_test.dart` (each applied alone, then put back):

| Mutation | Result |
|---|---|
| M1 one entry re-sealed under the old key | caught |
| M2 wrong associated data (another vault id) | caught |
| M3 verify disabled + one entry under the old key | caught |
| M4 rename before verify | caught |
| M5 key swapped before the rename | caught (with the review tests) |
| M6 `readBoth` does not wait | survived (equivalent in practice) |
| M7 `_stale` not set | survived (equivalent: the size check triggers the re-read) |
| M8 `fresh` not zeroed | survived (not observable; open) |
| M9 log comparison removed (file) | caught |
| M10 `KEY_ROTATION_RUNNING` guard removed | caught |
| M11 preferences not re-sealed | caught |
| M12 key restored after the app lock | caught |
| M13 whole-vault check removed | caught |
| M15 verify does not compare slot keys with the new key | survived → caught by the new test |
| M16 `_nextSeq` not set after the swap | survived (equivalent: `max` with the stored next number) |
| M17 log comparison removed (memory) | caught |
| M18 / M19 / M20 each part of the F-1 fix removed | caught by `s005_review_test.dart` |

## Tests run
- `flutter analyze`: no issues. `dart format`: clean.
- `test/data/s005_key_rotation_test.dart` 19, `test/widget/s005_rotate_key_test.dart` 11, `test/data/s005_review_test.dart` 4: pass.
- Full suite `TZ=UTC flutter test` with the fix: 2826 passed, 1 skipped (was 2822 + 4 new).

## Not verified
Windows and macOS rename semantics; a real power loss; a real network file system that misreports a rename (simulated by an injected rename); phones; large-vault timing and memory; a real screen reader; the screen matrix; `run_gate.py` (not run, as instructed).
