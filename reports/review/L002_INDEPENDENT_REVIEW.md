# L002 independent review (LORE sync, version 0.3.0+3, release notes, Pages note)

Scope: commits 60b4c2e..18d2a40 (979ba58 LORE sync, 9f15e98 G-79, b993203 version, 18d2a40 release notes). Checked against `project_state/DECISIONS.md`, `project_state/KNOWN_GAPS.md`, `project_state/FORGE_LOG.md` and the code (`human_health_os/lib/src/data/local/vault_envelope.dart`, `lib/src/l10n/strings.dart`, the S008 tests). Code wins.

## Verdict

**PASS with three fixes** (90592d3, c1a69bc). The LORE sync is accurate on the envelope format, MAC coverage, HKDF label, marked associated data, checks, migration and the version-1 compatibility; the version bump is complete and consistent; the release notes match the app's words in EN and TR. One Medium and two Low findings were fixed. Nothing left open from this review.

## Claims checked

| Claim | Result | Evidence |
|---|---|---|
| DATA v2 MAC fields: format, version, vault id, cipher, slot count, per slot kind + six KDF fields (incl. salt) + nonce + wrapped key, each 4-byte length framed | Holds | `_slotsMac` in `vault_envelope.dart` (fields `alg`, `version`, `memory_kib`, `iterations`, `parallelism`, `salt`; `setUint32` length prefix) |
| HKDF label `hhos-vault-enc line-1 key-slot set MAC v2`, subkey never seals | Holds | `_slotsMacLabel`; `hkdfSha256(dataKey, _slotsMacLabel)` used only in `_slotsMac` |
| Slot AAD v1 `hhos-vault-enc/1\|<id>\|key:<kind>`, marked `hhos-vault-enc/2\|<id>\|key:<kind>\|in-mac-set`; entries and preferences keep v1 AAD | Holds | `_keyAad`, `_entryAad`, `_prefsAad`, `_sealedLinesVersion = 1` |
| Checked at unlock, recovery, passphrase check/change, rotation, line-1 re-read, backup and restore; `KEY_SLOTS_CHANGED` / `BACKUP_KEY_SLOTS_CHANGED`; rebuild only on "Rebuild the key list and open" | Holds | D-064 What/Recovery; strings 4137-4138 |
| Migration: one `replaceFirstLine`, opening slot rewrapped (same cost and salt, new nonce, no second Argon2id), usual shape only, failed write retried at next unlock, S007-migrated vault written once more | Holds | D-064 Migration and S008; `KeySlot.openSlot(rebind: true)` |
| No downgrade; pre-S007 apps say `ENVELOPE_NEWER` | Holds in DATA; overstated in ARCH and LORE D-064 (fixed, F-1) | D-064 Downgrade rule (1) and (2) |
| Remainder (G-39) | Incomplete in LORE and KNOWN_GAPS (fixed, F-1) | D-064 "S008 review"; `test/data/s008_review_test.dart`; FORGE_LOG S008 |
| LORE D-055, D-056, D-057, D-062, D-063, D-064 summaries match the canonical entries | Holds (D-064 after F-1) | `project_state/DECISIONS.md` lines 290-350 |
| D-041…D-054 moved unchanged | Holds | Entry-by-entry comparison with 60b4c2e: all 14 identical; D-058…D-061 unchanged in place |
| Links and index to `decisions/04_D-041_D-054.md` | Hold | DECISIONS.md index line; file header links `../DECISIONS.md` and `../../project_state/DECISIONS.md`; no other `DECISIONS.md#` anchors in the repo |
| Line limits (GENERATE.md) | Hold | STATE 34/40; ARCH 58, DATA 77, DECISIONS 65, OPS 54, STACK 50, GENERATE 60, decisions/04 89 (each ≤ 120); decision entries ≤ 5 lines |
| Privacy | Holds | No account, Drive or environment ids, no model ids, no secrets in the diff (the Drive mention in D-054 is moved text with no id) |
| Version pins | Consistent | pubspec `0.3.0+3`; ci.yml web/linux `APP_VERSION=0.3.0+3`, deb `0.3.0~ci<N>`; downloads.yml `RELEASE_VERSION 0.3.0-dev.N`, `PACKAGE_VERSION 0.3.0~dev.N`, windows input; windows-exe.yml and pages.yml defaults; `package_web_local.sh`; STACK, OPS, RELEASE_STRATEGY. Remaining `0.1.0+1` hits are test fixtures only; `CURRENT_STATE.json product_version` is left for the L002 close (noted in STATE) |
| Workflow edits only version strings and one comment; YAML parses | Holds | diff; `yaml.safe_load` on all four workflows |
| Release notes button and menu names | Match strings.dart exactly | "Settings > Passphrase and key > Rotate the key" / "Ayarlar > Parola ve anahtar > Anahtarı yenile"; "Rebuild the key list and open" / "Anahtar listesini yeniden kur ve aç"; "Save a copy where I can find it" / "Bulabileceğim bir yere kopyasını kaydet" (shown only where `copies`, phones) |
| Release notes claims | Hold after F-2 | Rotation: passphrase typed, new recovery key shown once, passphrase stays (`rotateKeyIntro`); older backups keep old keys. Screen readers: U057 (covered lines cleared), U058 (accent swatches, number pad keys). Backups: U059/U060/U061 labels and encrypted-build copy refusal. No device or "tested on phones" claims |
| Release notes dry run | Pass | `--version 0.3.0-dev.7`: exit 0, "What's new in 0.3.0" and "0.3.0 sürümünde yeni olanlar" present; `--version 0.2.0-dev.7`: no section |
| G-79 / OPS Pages text | Holds after F-3 | `gh api` runs: pages.yml runs 50-61 on main all `failure`; latest run jobs: build success, deploy failure; check-run annotation: "Branch "main" is not allowed to deploy to github-pages due to environment protection rules."; default branch is the development branch. The environment settings API returns 403 through the proxy |

## Findings

- **F-1 (Medium, fixed 90592d3).** LORE described the G-39 remainder only as "a whole older line 1", and ARCH and the LORE D-064 summary said a line 1 without the MAC is refused once the vault has it. The canonical D-064 (S008 review) and `s008_review_test.dart` show that a passphrase slot from before the migration, put back alone (or beside the current recovery slot) with the MAC stripped, opens with that copy's passphrase until a rotation; FORGE_LOG S008 says the same. Fixed in ARCH, DATA, LORE DECISIONS D-064, STATE and `project_state/KNOWN_GAPS.md` G-39, which had the same omission.
- **F-2 (Low, fixed c1a69bc).** The 0.3.0 note said a list changed outside Human OS is never opened, without the open case above; it now says in one plain sentence (EN, TR) that an older copy of the list still opens with that copy's passphrase until the key is rotated. The backup labels sentence now also names "Not a backup" / "Yedek değil", which the list shows (U061).
- **F-3 (Low, fixed 90592d3).** G-79 and OPS stated as fact that the `github-pages` environment allows only the default branch; that rule is inferred from the deploy error (the environment API is not reachable here). Marked as inferred; the owner's remedy is unchanged.

## Checks run

- `pnpm install --frozen-lockfile && pnpm test` at the root: pass.
- Dart changed only in a doc comment (`vault_envelope.dart`) and the pubspec version: `dart format --set-exit-if-changed` on the file: 0 changed; `flutter pub get --enforce-lockfile` and `flutter analyze`: no issues. No build made.
- `tools/validate_project_state.py`: reports the S008 gates as STALE for the L002 paths, expected until the L002 gates.
- Not run: `run_gate.py` (left to the Forge close), any Flutter test or build.
