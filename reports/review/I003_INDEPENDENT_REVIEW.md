# I003 independent review

Scope: commit `1580132` against `9feb316` (`git diff 9feb316 1580132`), with `docs/DESIGN.md` § I003 and D-060. Linux test host only. Synthetic data only.

## Verdict

**APPROVE WITH FOLLOW-UPS.** The all-or-nothing save is correct on every store, and the storage rules (CLAUDE.md rule 2) hold. The vault uses a random nonce for every seal, so giving sequence numbers back cannot reuse a nonce. No security defect was found. Two Low gaps were fixed with tests:

- A branch that guards against reusing a sequence number had no test.
- A preview time was shown cut to the minute.

The remaining points are Low or Info and are listed below.

## Findings

| # | Severity | Area | Finding | Status |
|---|---|---|---|---|
| F-1 | Low | Atomicity, tests | `FileLogSink.appendLines` treats "rename reported a failure, but the temporary file is gone" as stored. This branch matters: without it, the encrypted vault would give its numbers back while the sealed lines are already in the file. The next save would then seal lines with numbers the file already holds. No test covered the branch. Mutation M1 (disable the branch) survived the I003 tests. | Fixed, `75af6b2`: new test. The rename moves the file and then throws. The batch counts as saved, no number is used twice in the file, and the vault reopens with no warning. M1 is now caught |
| F-2 | Low | Offsets, words | `ImportRow.localText` showed seconds only when the file wrote them. An offset with seconds moves the device's clock off the minute, so `1930-06-01 07:45+00:19:32` was shown as "On this device's clock it is 1930-06-01 07:25". The real time is 07:25:28. This is display only: the stored moment was exact. But it shows a cut time, the very thing D-060 meant to stop. The I003 test pinned `07:25`. | Fixed, `75af6b2`: seconds are shown when the file wrote them **or** the shifted clock is off the minute. Whole-minute offsets keep the file's precision as before (I002 tests unchanged). Test updated and extended (a device zone with seconds, a whole-minute control). DESIGN I003 row 4 now says so |
| F-3 | Low | Integrity (encrypted) | Suppose a failed batch's temporary file cannot be removed: a full disk where the delete also fails, or a crash between the write and the rename. Then `<vault>.tmp` keeps the old file plus the failed batch, sealed under the vault key with the sequence numbers that are then given back. Later lines reuse those numbers with fresh random nonces. This does **not** break AES-GCM: the nonce is never reused. But someone who can already write the data folder could swap in a stale line, or the whole `.tmp`, and it would open as authentic. It would hold only a batch the owner chose to save, never anyone else's data. This attack class already exists through backups and copies (G-35: removing the newest entries cannot be detected). | Left: documented in D-060 Limits. A proportionate fix would be a per-file epoch in the associated data, which is a format change |
| F-4 | Low | Atomicity, race | The size check before the rename narrows but does not close the race with a second development window: a line appended between the check and the rename is lost. Encrypted vaults are one process at a time (lock file, D-056). | Left: documented in D-060. Plaintext development only |
| F-5 | Low | Offsets | Near a zone change whose offset has seconds, typed-entry rules work on the whole minute, so real times near the change are skipped as "does not exist". Probe with the real Istanbul rule (IMT ends 1910-09-30 22:03:04 UTC): `1910-09-30 23:59:30` and `1910-10-01 00:03:30` are both skipped, though both exist. True gap times (00:00:30, 00:01:30) are skipped too. With Liberia's 1972 change, `23:59:30` is read exactly (00:44:00 UTC). Nothing wrong is stored: a skip is the safe direction | Left: very rare (a few minutes in 1910 or 1972), safe |
| F-6 | Info | Offsets | `+03:20:10` is accepted (a seconds offset within range), while `+03:20` and `+03:20:00` are skipped. That is what D-060 decides (offsets with seconds were never in 15-minute steps). Neither RFC 3339 nor ISO 8601 allows seconds in an offset, so this is an extension | Left: as designed |
| F-7 | Info | Durability | macOS `fsync` does not flush the drive cache (`F_FULLFSYNC`), and Windows has no directory sync. This affects durability after power loss, not atomicity: the same as `create` and `replaceFirstLine` since S002 | Left |

## Checked, no defect

### Rule 2, security and storage

- **Plaintext in staging, production and portable builds.** In these builds the repository's sink is `EncryptedLogSink`, and only sealed lines reach `FileLogSink.appendLines`, so `<vault>.tmp` holds sealed lines only. The torn-line closer is an empty string and holds no data.
- **Decrypted bytes on disk.** No decrypted bytes reach the disk. The bytes copied are the stored file's own bytes.
- **Before unlock.** Nothing is written: there is no sealing sink before unlock, and `appendLines` refuses after `close` (`VAULT_LOCKED`).
- **No plaintext fallback.** A failure raises an error and never writes in another way. A missing log is not re-created (`VAULT_MISSING`).
- **Non-development web.** It stays on `MemoryLogSink`.
- **Stale `.tmp`.** It is never taken for the log. No reader opens `<log>.tmp`. The backup listing takes only `*.hhosbackup.json`. Restore stages its own `.restoring` file. The next batch, create or header change truncates and replaces the `.tmp`. A new test shows that a crash leftover is ignored and then replaced.
- **Lock file.** The vault lock is a separate `.open-lock` file, so on Windows no handle of the app's own blocks the rename over the vault.

### Nonce and sequence

`seal` draws a fresh 96-bit nonce from `Random.secure()` for every line. The associated data binds the vault id and the sequence number. Giving numbers back after a failed write (`StorageWriteRefused`, meaning nothing was stored) therefore reuses a *sequence number* under a *new nonce*, and no (key, nonce) pair repeats.

If the outcome is unknown (any error other than `StorageWriteRefused`), the sink marks itself stale and reads the next number from storage. `appendLine` did the same before I003.

### Atomicity

**Linux.** The order is:

1. `writeAsBytes(flush: true)`, which fsyncs the data.
2. `rename(2)` in the same folder, which is atomic.
3. A directory fsync through FFI.

A crash before the rename leaves the old log and a stale `.tmp`. A crash after it leaves the old or the new log, never a mix.

**macOS.** `rename(2)` is atomic on APFS and HFS+.

**Windows.** Dart's rename replaces the existing file. If another program holds the vault open, the rename fails, and the code removes the `.tmp` and reports `VAULT_WRITE_FAILED`, so it fails closed.

The Windows and macOS behaviour is NOT_RUN on those systems, as DESIGN says.

### Performance

Each import copies the whole log once. Measured on this host (read, build, write with flush, length check, rename, 1 000 new lines):

| Log size | Sealed lines (about) | Time |
|---|---|---|
| 1 MB | 1 300 | 59 ms |
| 10 MB | 13 000 | 72 ms |
| 50 MB | 65 500 | 326 ms |
| 100 MB | 131 000 | 527 ms |

Peak memory is about twice the log size. This is acceptable: imports are rare, and unlocking already reads and opens the whole file.

### Offsets

- **`-00:00`.** RFC 3339 §4.3 says the time is UTC and the local offset is unknown. The line keeps the UTC moment, a duplicate of the same moment written with `Z` is caught, and the note never says "same as".
- **"Same as this device's".** The wording appears only when the written offset and the device's offset are equal to the second, and never for `-00:00`.
- **Offset rules.** I002's 15-minute rules are unchanged for `±HH:MM` and for `±HH:MM:00`. The range is −12:00 to +14:00, and minutes or seconds above 59 are refused.
- **DST.** For a whole-minute device offset the old typed-entry path is unchanged, so the gap and the overlap are still skipped. Probed with New York 2026-03-08 02:30 and 2026-11-01 01:30.

### Tests

- **Older tests.** None were loosened. `i001_import_save_test` only renamed one test, and its line-by-line double is unchanged.
- **Mutation probes.** Each probe was run against the I003 tests. All 13 are caught after this review. M1 and M11 were caught only by this review's tests.

| # | Mutation | Result |
|---|---|---|
| M1 | Rename reported as failed but the file moved: treated as a failure | Caught by the new test (it survived before) |
| M2 | Numbers not given back after a refused batch | Caught |
| M3 | No check that the log grew | Caught |
| M4 | Temporary file not removed after a failure | Caught (6 failures) |
| M5 | `FileLogSink` not a `BatchLogSink` (line by line again, as before I003) | Caught (5) |
| M6 | `EncryptedLogSink` not a `BatchLogSink` | Caught (4) |
| M7 | `MemoryLogSink` not a `BatchLogSink` | Caught (2) |
| M8 | `-00:00` not marked unknown | Caught |
| M9 | Offset with seconds cut to the minute | Caught |
| M10 | No local mean time branch | Caught |
| M11 | Device clock shown cut to the minute | Caught by the updated test |
| M12 | Offset range not checked | Caught |
| M13 | Count in the "nothing saved" message ignored | Caught (widget) |

### EN and TR text

Both languages read correctly:

- **Singular and plural.** "the measurement was not kept" and "none of the 4 measurements were kept"; "ölçüm tutulmadı" and "4 ölçümün hiçbiri tutulmadı".
- **Minus sign.** The labels use the real minus sign (U+2212). The `−00:00` in the note does too, matching the labels, while the file itself writes an ASCII hyphen.
- **At 2×.** The widget test checks the message and both notes whole on 320x640 at 2× in EN and TR.

## Fixed

| SHA | What |
|---|---|
| `75af6b2` | F-1 test (a rename that moved the file but reported a failure; no number used twice). Test for a stale `.tmp` from a crash. F-2: `localText` shows the seconds an offset with seconds adds, with the test, and DESIGN I003 row 4 |

## Left, and why

- **F-3:** needs a format change (an epoch in the associated data). The same class exists through backups (G-35).
- **F-4:** development only, and documented.
- **F-5:** rare, and safe (skipped, never wrong).
- **F-6:** as designed.
- **F-7:** platform durability, the same as the existing renames.
- **Typed entry:** it still cuts a local time to the minute in a zone whose offset had seconds. This is D-060's own follow-up.

## Test counts

`dart format --set-exit-if-changed .`: 0 changed. `flutter analyze`: no issues.

| Run | Before (at `1580132`) | After |
|---|---|---|
| `TZ=UTC flutter test` | 2 124 passed, 1 skipped | 2 126 passed, 1 skipped |
| `i003_import_atomic_test` | 9 | 11 |
| Import tests (16 files) under `TZ=America/New_York` | not run | 178 passed |
| Import tests (16 files) under `TZ=Europe/Istanbul` | not run | 178 passed |

The two new tests account for the difference. NOT_RUN: Windows and macOS rename behaviour, real full disks, phones, the web build.
