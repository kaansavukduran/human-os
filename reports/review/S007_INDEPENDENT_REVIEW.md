# S007 independent review: key slots authenticated as a set (G-39, D-064)

Range reviewed: `77ff5cf..4cd8e70` (5 commits). Reviewer: an independent adversarial review session (no model output treated as fact; every claim below was checked against the code or a test run). Data: synthetic only.

## Verdict

**PASS with two fixes and one narrowed open remainder.** The cryptography is sound: HKDF-SHA-256 and HMAC-SHA-256 are used correctly, the comparison is constant time, the encoding is unambiguous, and the slot open paths all apply the set check. Two problems were found and fixed with tests that fail on the unfixed code (F-1, F-2). One documented claim was too broad (F-3): for vaults that gained the MAC by migration, "once a vault has the MAC, a line 1 without it is refused" holds only within a session that saw the MAC, not for a new session. That is now stated in D-064, G-39 and LORE; closing it needs an owner choice.

## Claims checked

| Claim | Result | Evidence |
|---|---|---|
| HKDF-SHA-256(dataKey, no salt, info label), 32 bytes; HMAC-SHA-256 with block size 64 | Holds | `vault_crypto.dart`; RFC 5869 A.3 and RFC 4231 case 2 known-answer tests; **new** independent known answer for the whole line-1 MAC, computed with Python's `hmac`/`hashlib` (`s007_review_test.dart`) |
| Constant-time MAC comparison | Holds (by inspection) | `proves` uses `_sameBytes` (XOR-accumulate, no early exit; only the length, which is public, exits early). Unit tests cannot see timing: mutation M2 survives, as expected |
| Encoding unambiguous; every variable field length-prefixed, including KDF params | Holds | 4-byte big-endian length before every field: format, version, vault id, cipher, slot count, and per slot kind, `alg`, `version`, `memory_kib`, `iterations`, `parallelism`, `salt`, nonce, wrapped key |
| No canonicalisation gap (JSON order, unknown fields) | Holds | The MAC is computed over the *parsed* values re-serialised (`KdfParams.toJson`, `base64Encode`), never over raw JSON text, so key order, whitespace, duplicate keys (last one wins in both use and MAC) and base64 spelling cannot split "what is checked" from "what is used". Unknown fields at the top level or per slot are ignored by the parser and by every consumer; none can change the cost, the cipher (`aead` is pinned to one value) or the version (`>2` is `ENVELOPE_NEWER`) |
| MAC key is never the data key; data key never MACs | Holds | `_slotsMac` derives a subkey per call and zeroes it; mutation M14 (data key as MAC key) now caught by the known answer |
| New slots use the marked AAD `hhos-vault-enc/2|id|key:kind|in-mac-set` | Holds | `KeySlot.wrap` always `bound: true`; mutation M6 caught |
| Checked at unlock, recovery, passphrase check/change, rotation (before and on the staged file), line-1 re-read, backup (`readBoth`), restore | Holds | each path calls `proves`/`_checkSlots`/`_trusts`; mutations M1, M5, M15, M19, M21, M22 caught (M19 only by a new test) |
| Mismatch: `KEY_SLOTS_CHANGED`, nothing written; restore `BACKUP_KEY_SLOTS_CHANGED` | Holds | S007 tests compare the stored text before and after |
| Downgrade: v1 line 1 with a marked slot refused | Holds, for marked slots | `proves` returns `!bound` for v1; mutation M7 caught |
| Downgrade: a session that saw the MAC refuses a line 1 without it | Holds | `_trusts` and `_checkSlots`; the `_checkSlots` half (passphrase change, rotation check) had no test: mutation M5b survived; **new** test |
| Downgrade in a *new* session for a migrated vault | **Does not hold** (F-3) | migrated slots are unbound; see below |
| Rotation must end with v2 | Holds | `_checkRotated` requires `hasMac` and a proven list under the new key |
| Migration only if line 1 unchanged, usual shape, store can replace | Holds | the "unchanged" half had no test: mutation M17 survived; **new** test. Shape: M18 caught |
| Migration crash safety | Holds (memory and Linux file tests) | old or new line 1 after a rename failure; leftover removed at next open |
| Recovery never silently re-adds a missing slot; rebuild only with `rebuildKeySlots` | Holds | M16, M20 caught; widget tests EN/TR: nothing written before the button |
| Rebuild authorised only by a secret that opened a slot | Holds | `acceptChangedSlots` bypasses only the set proof; `openSlot` must still succeed with the recovery key (AEAD under its Argon2id KEK, AAD bound to the vault id). The rebuilt list is the new passphrase slot plus the very recovery slot that opened (`slot(recovery)` is the first one in both places) |
| Rebuild cannot hand an attacker anything | Holds | The rebuild drops every other slot, so an attacker who removed or planted a slot loses it; the attacker cannot plant a slot that opens to this data key without a secret. The EN/TR explanation is plain and accurate ("nothing has been changed yet … every other key on the list stops opening it") |
| `debugKeyCopy` reachable only in debug | Holds | called only inside `assert(() { … }())` in `_debugKeyCopy`; release builds drop asserts. Not verified on a release build |
| Leftover cleanup cannot delete a live temp | Holds by inspection | a write adds its temp path to `live` before `create` and removes it in `finally` after the rename; the listing happens off-isolate, the `live` check runs on the main isolate right before each delete; a temp created after the listing is not in it. Not tested (no hook between create and rename), as S007 says |
| Rotation wait bound | Holds | `sealAgainAround(wait:)` times out the queue tail captured before the rotation; on timeout the queued step becomes a no-op and `PREFERENCES_NOT_RESPONDING` is thrown before `change` runs; test exists and fails under the mutation |
| Smoke script still verifies something meaningful | Weakened, **fixed** (F-1) | see below |

## Findings

**F-1 (low, fixed): the unlock smoke accepted any new line 1.** After S007 the smoke accepted a changed vault file when the entries were unchanged and the new line 1 merely contained `"envelope_version":2` and `"mac":"`, so a migration that replaced or dropped a slot would have passed. Now line 1 with `mac` removed and the version put back must equal the old line 1 byte for byte, and the MAC must be 44 base64 characters. The comparison was checked on synthetic lines (unchanged slots accepted, one changed salt refused); the smoke itself was not run (needs the release binary and a display).

**F-2 (medium, fixed): a passphrase change sealed a cut-down version-1 list under the MAC.** D-064 says a version-1 line 1 of another shape is never given the MAC without the person's say, and the migration at unlock respects that. But `replacePassphrase` on a version-1 line 1 without its recovery slot (removed by someone with write access) wrote version 2 with only the new passphrase slot under a fresh MAC: the MAC then vouched for the attacker's list, and the recovery key silently stopped opening the vault for good. Fix (`vault_envelope.dart`, `replacePassphrase`): a version-1 list that is not one passphrase plus one recovery slot is refused with `KEY_SLOTS_CHANGED`, nothing written. A rotation (both slots written anew, new recovery key) or a recovery rebuild is the way on. Test: `s007_review_test.dart` "a version-1 list without its recovery slot … a passphrase change does not seal the cut-down list" (fails without the fix). Residual: the in-session refusal text says "close Human OS and open it again", which does not help in this case (the vault reopens with the passphrase); "Rotate the key" works. Text not changed (low, open).

**F-3 (medium, open, documented): migrated vaults are not protected against a MAC strip in a new session.** The migration keeps both slots byte for byte, so they keep the unmarked version-1 AAD. Downgrade rule (1) needs a marked slot and rule (2) needs a session that saw the MAC. So for a migrated vault, until the passphrase is changed (passphrase slot becomes marked) or the key rotated (both), someone who can write the file can drop the MAC, set version 1 and remove the recovery slot. A new session's passphrase unlock opens it without comment (only the recovery attempt later reports `NO_SUCH_KEY`). With F-2, the cut-down list can no longer be sealed by a passphrase change. A dropped passphrase slot is still caught: the recovery path offers the rebuild. Confidentiality is not reduced beyond the documented remainder (an attacker cannot add a slot that opens to the data key, and older version-1 slots recombined are older genuine lists). Availability of the recovery key is reduced. Possible fix, for the owner: rewrap the passphrase slot with the marked AAD at the migration (the passphrase is at hand; one more Argon2id at the first unlock after the update). After that, a stripped line 1 refuses the passphrase unlock, and the remainder narrows to someone who holds a line 1 from before the migration (pre-S007 backups hold one anyway). Recorded in D-064 Limits, G-39 and LORE/DATA.md. Test: `s007_review_test.dart` "open remainder (D-064 limits)" pins the current behaviour.

**F-4 (low, fixed by tests only): untested guards.** The single mutations of the S007 report all hold, but these survived the existing suite and are now caught by `test/data/s007_review_test.dart`:
- `_checkSlots` without the "saw the MAC" clause (M5b);
- the migration ignoring a line 1 changed by another window (M17);
- the rotation check not proving the staged list (M19);
- seven ways of changing the MAC encoding (M3, M4c, M8, M10 to M14): dropping the vault id, a key-cost field, the nonce, the slot count, the kind, the version, the length framing, or the HKDF step. Several of these are not exploitable today, because the slot AAD and KEK already bind the vault id, kind and KDF parameters of the slot being opened. But each would silently change the on-disk format: older v2 vaults would then fail with `KEY_SLOTS_CHANGED`.

## Mutations

Run against the 9 vault test files of S007 (key-slot set, rebuild/review, gate widget, compat, encrypted vault, encrypted backup, S005 rotation, S006 follow-ups, S001 passphrase change), then against `s007_review_test.dart`.

| # | Mutation | Before review | After review |
|---|---|---|---|
| M1 | MAC not compared | caught (21) | caught |
| M2 | early-exit compare | survives | survives (timing; inspection only) |
| M3 | vault id not in MAC | survives | caught (known answer) |
| M4 / M4b | `iterations` / `salt` not in MAC | caught (1) | caught |
| M4c | `memory_kib` not in MAC | survives | caught |
| M5 | missing MAC accepted on re-read | caught | caught |
| M5b | missing MAC accepted at passphrase change / rotation check | survives | caught |
| M6 | new slots with unmarked AAD | caught (3) | caught |
| M7 | v1 accepts marked slots | caught (2) | caught |
| M8 | nonce not in MAC | survives | caught |
| M9 | wrapped key not in MAC | caught | caught |
| M10 to M13 | slot count / kind / version / length framing not in MAC | survive | caught |
| M14 | data key as MAC key (no HKDF) | survives | caught |
| M15 | restore ignores the proof | caught | caught |
| M16 | recovery rebuilds without the say | caught | caught |
| M17 | migration ignores a changed line 1 | survives | caught |
| M18 | migration ignores the shape | caught | caught |
| M19 | rotation check skips the proof | survives | caught |
| M20 | rebuild keeps all slots | caught (2) | caught |
| M21 | `open`/`readBoth` skip the trust check | caught (2) | caught |
| M22 | unlock ignores the proof | caught (10) | caught |
| MF2 | F-2 fix removed | n/a | caught (2) |

## Tests

- New: `human_health_os/test/data/s007_review_test.dart` (6 tests).
- `dart format` clean; `flutter analyze`: no issues.
- Full `TZ=UTC flutter test -j 2`: 2878 passed, 1 skipped (S007's 2872 plus the 6 new), no failure.

## Not verified

The smoke script on a real Linux release binary. Release builds dropping the `assert` around `debugKeyCopy` (inspection only). Timing of the MAC comparison. The leftover clean-up racing a live write (no hook). Windows/macOS rename semantics, phones, a real power loss, a screen reader. No gate was run (`run_gate.py` not run by this review).
