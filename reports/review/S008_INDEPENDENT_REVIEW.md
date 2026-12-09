# S008 independent review (migrated-vault downgrade, S007 review F-3)

Scope: commits dd2ee6d..84a95cb (`vault_envelope.dart`, `encrypted_vault.dart`, `change_passphrase_screen.dart`, `strings.dart`, `tools/linux/vault_unlock_smoke.sh`, tests, D-064, G-39, DESIGN S008). Adversarial review of cryptography, downgrade paths, words and tests. Data is SYNTHETIC.

## Verdict

**PASS with one fix.** The rewrap is sound: a fresh random nonce every time, the same key-encryption key and salt, version-2 associated data, no second Argon2id, and it is written in the same `replaceFirstLine` as the MAC. A fresh session refuses a line 1 stripped of its MAC because the bound passphrase slot does not open as an unbound one. One Low finding was fixed: a line 1 whose passphrase slot was removed was called "damaged" at the gate, with no way to the recovery key. Two Low/Info items stay open.

## Claims checked

| Claim | Result | Evidence |
|---|---|---|
| Rewrap at passphrase unlock: same KDF cost and salt, fresh nonce, v2 AAD, no second Argon2id | Holds | `KeySlot.openSlot(rebind: true)` calls `seal(kek, k, _keyAad(..., bound: true))`. `seal` draws `randomBytes(12)` from `Random.secure()`. `sealWithNonce` is called only from `seal` in `lib/`. The derivation count is 1 (`Counting` test). |
| No nonce reuse under the same KEK | Holds | The rewrap never takes the stored nonce. A failed write discards `_rebound`, or keeps it for the same line 1 only: identical bytes, never sealed again. Every new unlock seals again with a new random nonce. New test: three rewraps of one slot give three distinct nonces, none equal to the stored one. A bound slot is not rewrapped. Mutation "rewrap with the stored nonce" is caught. |
| Written with the MAC in one `replaceFirstLine` | Holds | `addKeySlotMac`: `base.sealedWith(_key)`, then one `_writeHeader`. |
| Recovery slot and entries unchanged at passphrase migration | Holds | Tests compare slot JSON and `afterFirstLine`. |
| S007-migrated vaults with unbound slots written once more | Holds | `keySlotsMigrationDue` / `addKeySlotMac` fire on `hasMac && _rebound != null`. The test checks that the second unlock writes nothing. |
| Recovery rewraps the recovery slot (also on rebuild) | Holds | `changePassphrase` uses `withRebound` when the rebound kind is recovery. The rebuild path reads `header.slot(recovery)` from the rewrapped header. |
| `withRebound` replaces only the slot of the same kind, cost and salt | Holds | It compares `kdf.toJson()` (cost and salt) of the first slot of that kind. `unlock` opens the first slot of the kind too. |
| Rewrapped slot dropped if another window changed line 1 | Holds (defence in depth) | `_syncIfStale` clears it. `addKeySlotMac` also refuses unless the stored line 1 equals `_head`, and `withRebound` checks the salt. Removing the clear is an equivalent mutant (no public path uses `_rebound` after a re-read), as DESIGN S008 says. |
| Fresh session: any line 1 without the MAC refused at a passphrase unlock | Holds, with the documented remainder | It comes only from `proves(): !hasMac → !bound`. The bound passphrase slot opens under v2 AAD, so a v1 line (or v2 without the MAC) holding it is refused. A version-2 line 1 without its `mac` gives `mac == null`, so it proves nothing. |
| Remainder = an older list | Holds in effect; the wording was narrower than the facts | Stripping the MAC and putting back the **unbound passphrase slot from a pre-migration copy** (same data key) opens with that copy's passphrase. This works with the slot alone, or beside the current recovery slot. The next unlock then binds it and gives the list a MAC. So the remainder needs one older passphrase slot, not a whole older line 1. The effect is the documented one: an older passphrase opens it, and a rotation ends this. D-064 now says so, and `test/data/s008_review_test.dart` pins it. |
| Recovery on a stripped line 1 | Holds; nothing leaks or weakens | With the passphrase slot kept (bound) and the MAC stripped, the passphrase gets `KEY_SLOTS_CHANGED` and the gate explains. The recovery then runs as an ordinary recovery (v1 usual shape, unbound recovery slot) and writes exactly the new passphrase slot and the rewrapped recovery slot under a new MAC. An attacker without a secret cannot add a slot that opens to the data key. With the passphrase slot dropped, recovery asks before it rebuilds. The unlock page before it was the problem (F-1). |
| Words per context, EN/TR | Accurate | "Rotate the key" (TR "Anahtarı yenile", the real Settings entry) is suggested only from the passphrase change, which needs an open vault, so rotation is reachable. It works for the one case reopening does not fix: a v1 list without its recovery slot (test). For a list changed while open, rotation refuses too, and the text then says to close and reopen, then use the recovery key. The save, rotation, backup and import texts send the person to the gate, which explains. The backup text adds "another backup can still be restored". The TR text is plain. |
| Passphrase-change refusal plain colour, live region | Holds | `_generalPlain` uses `text.bodyMedium` without the error colour, inside the existing `Semantics(liveRegion: true)`. Other refusals keep the error colour. |
| Smoke `python3 -I` | Strict and safe | Quoted heredoc (no shell expansion). Lines go in as argv. Only `json.loads` and `base64.b64decode(validate=True)`, no eval. `-I` ignores `PYTHONOPTIMIZE`, so the asserts run. The script canonicalises and compares the whole rebuilt line. Driven with synthetic pairs: v1 and S007-migrated lines accepted. A changed recovery slot, a changed passphrase salt, reordered slots, an extra field, a reused nonce, a duplicate `mac` key and a non-canonical old line are all refused. |

## Findings

| # | Severity | Status | Finding |
|---|---|---|---|
| F-1 | Low (person not told) | **FIXED** | A passphrase unlock of a line 1 with no passphrase slot threw `NO_SUCH_KEY`. The gate showed "The vault file is damaged or not a Human OS vault (NO_SUCH_KEY)" with only "memory only" and "start a new vault" (set aside), and no "Use the recovery key". This is exactly the G-39 attack the S008 text answers ("dropped the passphrase slot"): the person was not told plainly and was steered toward a new vault. No app writes a line 1 without a passphrase slot, so the gate now shows the changed-key-list page (`keySlotsChangedBody`, "Use the recovery key"). The recovery then explains and rebuilds as for any changed list. Data-layer code stays `NO_SUCH_KEY`. `test/widget/s008_review_gate_test.dart` (EN and TR) fails on the unfixed gate (checked by reverting the line). |
| F-2 | Info (docs) | **FIXED (docs)** | D-064 and G-39 called the remainder "a whole older line 1". In fact it needs one older (pre-migration) passphrase slot, alone or with the current recovery slot, and that unlock then binds it and gives the list a MAC. The security effect is unchanged. D-064 has an S008 review sentence, and the test pins it. |
| F-3 | Low | OPEN | The smoke cannot tell a correct migration from a needless rewrite of an already bound v2 line (version 2 → 2, new MAC, new passphrase nonce and wrapped key are all accepted). It cannot see boundness without the key. The data test "a vault of this app: unlock writes nothing" covers this in Dart. |
| F-4 | Low (wording) | OPEN | A recovery of a vault whose **recovery** slot was removed under the MAC ends in `NO_SUCH_KEY`, which the gate calls "damaged". That is roughly true (only a backup helps). It could say that the list was changed and that a backup restores it. Not changed here, because `keySlotsChangedBody` would wrongly tell the person to use the recovery key. |

## Mutations (each applied alone to `vault_envelope.dart`; S007 and S008 data tests, `vault_compat_test`, `encrypted_vault_test`)

| Mutation | Caught |
|---|---|
| Rewrap with the old (v1) associated data | yes (many) |
| Recovery does not apply the rewrapped recovery slot | yes |
| `withRebound` by kind only (no cost/salt check) | yes (unit test) |
| `keySlotsMigrationDue` true only without a MAC | yes |
| `addKeySlotMac` returns when a MAC is present (S007 behaviour) | yes |
| Rewrap reuses the stored nonce | yes |
| Rebind bound slots too (rewrite at every unlock) | yes |
| Rebuild path takes the unrewrapped recovery slot | yes |
| `addKeySlotMac` seals the header without the rewrapped slot | yes |
| `_syncIfStale` keeps `_rebound` after line 1 changed | survived, equivalent (see above) |
| Gate: `NO_SUCH_KEY` shown as damaged (F-1 fix reverted) | yes (new widget test) |

## Tests

New: `test/widget/s008_review_gate_test.dart` (2, EN and TR) and `test/data/s008_review_test.dart` (3: the remainder pinned alone and beside the recovery slot; after a passphrase change the old slot opens with the old passphrase and not the new one; fresh nonces). `dart format` clean, `flutter analyze` clean, full `TZ=UTC flutter test -j 4` at the fix commit: 2911 passed, 1 skipped, none failed (2906 before, plus the 5 new).

## Not verified

The Linux smoke on a release binary (only its Python check was driven, with synthetic pairs). Windows and macOS rename semantics, phones, a real power loss, a screen reader. The S007 remainder until an S008 app unlocks a vault once (by design).
