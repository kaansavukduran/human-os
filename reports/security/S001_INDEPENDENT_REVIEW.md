# S001 independent review: passphrase change while the vault is unlocked

Scope: `git diff bda631d..3f4ce77` (commits 8c9594f vault layer, 826e910 Settings page EN/TR, 3f4ce77 DESIGN "## S001", D-055, G-33 PARTIAL). Read from the code, not the commit messages. Synthetic data only.

## Verdict

**APPROVE WITH FOLLOW-UPS.**

The change does what D-055 says. No finding blocks it. One small hardening fix (zeroing the derived wrapping key) and three new tests were added in this review. The follow-ups below are low severity, and most of them were already there before S001.

## What was checked, and the result

### 1. Cryptographic correctness

| Question | Result | Where |
|---|---|---|
| Same data key rewrapped, not a new one | Yes. `KeySlot.wrap(..., _key, ...)` uses the session's data key. A mutation that wraps `randomBytes(32)` instead fails 7 tests. | `vault_envelope.dart` `replacePassphrase` |
| Fresh KDF salt, same parameters as first setup | Yes. `EncryptedVault.newKdf` (default `KdfParams.forNewKey`: a fresh 16-byte salt and the default cost) is the same factory that `create` uses. **The original tests did not check this**: a mutation that reused the old slot's `kdf` (old salt) passed every test. New test added (below). | `encrypted_vault.dart` `changePassphraseOf` |
| Fresh nonce | Yes. `seal` draws a random 12-byte nonce. This is now asserted. | `vault_crypto.dart` `seal` |
| Slot bound to vault id and kind | Yes. AAD is `hhos-vault-enc/1\|<vault_id>\|key:passphrase`, as before. This is tested. | `_keyAad` |
| Recovery slot or any record byte can change | No. `stored.withSlot(replacement)` keeps the other slots as stored, and `FileLogSink.replaceFirstLine` keeps every byte after the first newline. This is tested byte for byte. A mutation that dropped the recovery slot fails. | |
| Current passphrase checked against the file, not memory | Yes. Line 1 is read again from storage, the stored passphrase slot is unwrapped with `current`, and the result is compared in constant time with the session key (`VAULT_CHANGED` if a different key comes back). Mutations that skip the unwrap or the comparison each fail tests. | `replacePassphrase` |
| Unwrapped copy cleared | Yes (`opened.fillRange(0)` in `finally`). | |
| Derived wrapping key (KEK) cleared | **Not before this review.** Neither `KeySlot.wrap` nor `KeySlot.unwrap` cleared the Argon2id output. **Fixed** (see below). | |

### 2. Crash safety and ordering

- **Temp file and rename.** `replaceFirstLine` writes `<vault>.tmp` with `flush: true` and then makes one `rename`. A crash before the rename leaves the vault untouched (it opens with the old passphrase). The tests show that the leftover temp file holds a complete vault that opens only with the new passphrase. A torn leftover is overwritten by the next try. There is no directory fsync after the rename, and the codebase has no helper for one (see F-3).
- **Queue (`LogRepository.exclusive`).** It runs through `_serial`. `_serial` chains on a `Completer` that always completes normally, so a failed change never blocks or drops a later save. The task calls only the sink, never the repository, so there is no re-entrant deadlock. Saves that arrive during the change wait for it (about two Argon2id runs) and then land; this is tested (3 records, no warnings). `exclusive` checks `_lockedCode` inside the queue, so a change queued after `lock` / `lockAndDrain` (restore, import switch) or `close` (app lock) is refused. A mutation that removed this check fails a test. `closeVaultOf` waits for the repository to drain before `sink.close()` zeroes the key, so a change in flight is never cut short by the app lock.
- **Outcome-unknown path.** `_stale = true` in `finally` makes the next append read the file again. This is tested with a sink that stores line 1 and then throws.
- **UI on failure.** The success note is shown only after `change` returns. Every exception path sets an error and clears `_busy`. A failure with an unknown outcome says "opens with one of the two passphrases". That statement holds because the rename is the only step that changes the vault.
- **UI when the page is closed while a key is derived.** I traced this path. `TextEditingController.clear()` on a disposed controller is a no-op (its value is already empty), so the success is still logged as a success and nothing is thrown. A regression test was added. No code change was needed.

### 3. Leaks

- Logs: `logEvent('vault_passphrase_changed')` and `logEvent('vault_passphrase_change_failed', error: e)` go through `describeError`, which prints only the type and the code. `PassphraseChangeRefused.toString()` shows only the code. No passphrase reaches an exception, `toString`, analytics or the file (the file is tested with `isNot(contains(...))`).
- Fields are cleared on success and in `dispose`. The current-passphrase field is cleared after a wrong try. Dart `String`s cannot be wiped; this is already recorded as G-37.
- Visibility: `servicesFor` keeps `changePassphrase` only when `repo is LogRepository && repo.sink is EncryptedLogSink`. A development plaintext log, a memory-only session and non-development web (memory only) therefore never show the entry. Widget tests cover all three, plus the real `startApp` path for staging and development. A mutation that removed the filter fails 3 tests.

### 4. UI

- EN and TR strings are complete and use plain words. Errors are shown whole (`errorMaxLines` 20; tested at 320x640, 1× and 2× text, EN and TR). The show button has a tooltip, so it has an accessible name. The general error is a `liveRegion`. The success note uses ordinary text colours (tested: not `colorScheme.error`). The note about older backups is honest and shown after every success.
- Minor (info): there is one show toggle for all three fields, and it sits on the current-passphrase field. This is acceptable.

### 5. Test quality: mutation results

| Mutation | Result before review | After review |
|---|---|---|
| M1 skip the key comparison | killed (1 test) | killed |
| M2 wrap a new random key | killed (7) | killed |
| M3 drop the recovery slot | killed (1) | killed |
| M5 `exclusive` ignores the lock | killed (1) | killed |
| M6 entry offered in dev / memory | killed (3) | killed |
| M7 skip the unwrap of the stored slot | killed (6) | killed |
| M8 reuse the old slot's salt / KDF | **survived** | killed (new test) |
| KEK not zeroed (pre-review code) | no test | killed (new test) |

All mutations were reverted. The tree was checked clean after each one.

## Findings

| Id | Severity | Finding | Status |
|---|---|---|---|
| F-1 | Low | The Argon2id-derived wrapping key (KEK) was never overwritten after `KeySlot.wrap` / `unwrap`. This applied to S001 and, as before, to create, unlock, recovery and backup open. | **Fixed**: both now clear it in `finally`, and an unauthentic result of the wrong length is cleared too. No deriver caches its output (checked: `deriveInline`, `deriveInIsolate` and the tests' `slowDerive` all return a fresh buffer). |
| F-2 | Low (test gap) | No test checked that the new slot gets a fresh salt and the setup KDF cost (mutation M8 survived). | **Fixed**: new test. |
| F-3 | Low, pre-existing | `replaceFirstLine` (and `create`) do not fsync the directory after `rename`. After a power loss the old file may come back. That file still opens with the old passphrase (old or new, never neither), but the person may find the old passphrase needed again. The codebase has no directory-fsync helper. | Follow-up |
| F-4 | Low, pre-existing | `replaceFirstLine` reads the whole file and then renames a copy over it. A second app process writing to the same vault in that window (the code allows for a second window, see `_syncIfStale`) would lose its append. The window is a few milliseconds; the KDF runs before the read. The recovery path has the same window. | Follow-up (a file lock or a check of size and modification time before the rename) |
| F-5 | Info, disclosed | No data-key rotation: older copies and backups keep opening with the old passphrase. Slots are not authenticated as a set (G-39): someone who can write the file can put back an older passphrase slot for the same key. Both are recorded in G-33 / G-39 and shown to the person. | Open (G-33, G-39) |
| F-6 | Info | Someone at an unlocked, unattended app can try current passphrases without a rate limit (one Argon2id run, about 0.25 s, per try). Low value to them, because the open app already shows the data. | No action |
| F-7 | Info | The passphrase is compared and derived as typed. There is no Unicode normalization, the same as at setup, so the behaviour is consistent. | No action |

## Fixes in this review

- Commit `9a221dd`: `KeySlot.wrap` / `unwrap` clear the derived wrapping key. New tests: the new slot has a fresh salt and nonce and the KDF cost of setup; every wrapping key derived during a change (wrong try, current, new) is all zeros afterwards; widget regression test for closing the page while a key is derived (right and wrong current passphrase: no error, the outcome logged as it is).

Gates: `dart format` (no changes), `flutter analyze` (no issues), full `TZ=UTC flutter test`: 1675 passed, 1 skipped, 0 failed (S001 files alone: 24 tests, of which 4 are new).

## Not verified

- Any device or platform run (Android, iOS, Windows, macOS, Linux desktop), and Windows rename semantics over an existing file on a real NTFS volume.
- A real power-loss test of the rename's durability (F-3).
- A screen reader, and the screen matrix (no web or Linux builds, because disk space is tight).
- Two app processes on one vault at the same time (F-4).
- Memory residue of passphrase `String`s and decrypted state (G-37; Dart cannot wipe them).
