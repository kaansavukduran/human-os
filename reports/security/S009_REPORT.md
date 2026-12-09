# S009 report: vault follow-ups (no recovery slot, smoke rewrite check, fallback wording)

Base: 72a7ec1. Data is SYNTHETIC. No envelope, key or crypto change; no new dependency; storage rules unchanged. Open items closed: S008 review F-4 (wording) and F-3 (smoke), U063 review wording note. Decision: D-064 (S009 paragraph); LORE/DATA.md one sentence.

## 1. A recovery with no recovery slot (S008 review F-4)

**Before.** A recovery of a line 1 that holds no recovery slot ends in `NO_SUCH_KEY` from `EncryptedLogSink.unlock`, thrown before any key is derived. The gate showed it as "The vault file is damaged or not a Human OS vault (NO_SUCH_KEY)". That is a key-slot state, not damage. A passphrase unlock on such a vault, when line 1 carries a MAC, is refused as `KEY_SLOTS_CHANGED`, and the gate's way on ("Use the recovery key") led back to the same dead end.

**Now** (`vault_gate_screen.dart`, new step `noRecoveryKey`; strings EN and TR). The page uses the page's own colours, has a live region and drops the typed recovery key and passphrases.
- **Recovery first.** Title "This copy has no recovery key" / "Bu kopyada kurtarma anahtarı yok". The page says this copy no longer has a recovery key, that this is about the key list and not the records, and that nothing was changed. Next step: "Unlock with the passphrase" / "Parolayla kilidi aç". If the passphrase does not open it either, the data cannot be opened from this copy, and a backup made earlier can bring it back. After this, a wrong passphrase gets text that does not point to the recovery key: "…if the passphrase is lost, only a backup made earlier can bring your data back".
- **The passphrase also refused for the key list** (`KEY_SLOTS_CHANGED` or no passphrase slot, before or after the recovery). Title "This copy cannot be opened" / "Bu kopya açılamıyor". The page says this copy cannot be opened, by the person or by Human OS, and that nothing was changed. If a backup exists: start a new vault (this copy is kept, not deleted) and restore the backup under "Your data". The buttons are "Back to unlock", "Not now" (memory only) and "Keep the locked vault and start a new one" (the existing set-aside, behind its confirmation dialog).
- The gate's two findings (`_noRecoverySlot`, `_passphraseRefusedForSlots`) only choose the words. They are forgotten when the file is inspected again ("Try again") or set aside. Every refusal stays in the data layer and reads the file again at each step. A wrong passphrase (`NOT_AUTHENTIC`) does not count as refused for the key list.
- Unchanged: a list the recovery key opens but the MAC does not prove (rebuild offer, S007), the "no passphrase slot" route of the S008 review (shown as a changed list, with "Use the recovery key"), and a wrong recovery key ("This recovery key did not open the vault").

**Tests.**
- `test/data/s009_no_recovery_slot_test.dart` (5):
  - Version 2 with the recovery slot removed under the MAC: recovery → `NO_SUCH_KEY`, also with `rebuildKeySlots: true`; passphrase → `KEY_SLOTS_CHANGED`. Nothing written in any case.
  - Version 1 without a recovery slot: recovery → `NO_SUCH_KEY` with nothing written; the passphrase opens it (no lockout).
  - No slot at all: both refused as `NO_SUCH_KEY`.
  - EN/TR words: never "damaged" / "hasarlı"; always "nothing was changed", "this copy" and a backup.
- `test/widget/s009_no_recovery_slot_gate_test.dart` (8, EN and TR):
  - Recovery, then passphrase, then "cannot be opened", then set-aside (the file is kept as it was).
  - Passphrase refused first, then recovery: straight to "cannot be opened"; going back and unlocking again stays refused.
  - Version 1 without a recovery slot: the recovery points to the passphrase; a wrong passphrase gets the new text; the right passphrase opens Today.
  - Regression on a whole vault: wrong passphrase and wrong recovery key texts are unchanged.
  - Every step checks that the file is byte for byte unchanged and that no "damaged" text is shown.
- Mutation: with the recovery `NO_SUCH_KEY` branch disabled, 6 of the 8 widget tests fail. The 2 regression tests pass, as they should.

## 2. Linux unlock smoke: a second unlock writes nothing (S008 review F-3)

`tools/linux/vault_unlock_smoke.sh`:
- After the first run (wrong passphrase, then the right one; migration accepted by `migrated_line1` as before), the script now requires line 1 to be version 2 with a 32-byte MAC and the usual two slots (`mac_line1`, `python3 -I`).
- It then starts the binary a second time with its own log, so the events of the first run cannot answer for it, and unlocks it.
- That unlock must open the vault (its own `vault_unlocked` event), the app must be alive, and **line 1 bytes must be unchanged** (sha256 of line 1, reported separately as "no rewrite of a bound line 1"). The **whole file must be unchanged** as well. A 2-to-2 rewrite that the migration check would accept now fails.
- Data-folder check. The old "only the vault" check failed on every build since S002, which leaves `vault.hhosvault.open-lock`; an unlock also leaves `vault.hhosvault.prefs`. The check now allows exactly these two files and no others. The lock file must be empty. The preferences file must be a sealed `hhos-display-preferences` record of this vault: exactly `format`, `vault_id` (equal to line 1's), a 12-byte nonce and a sealed text of at least 16 bytes, checked with `python3 -I` from argv/file, with no eval and no shell expansion (quoted heredoc). No file in the data folder may contain either passphrase (`grep -F`).
- `bash -n` is clean. `shellcheck -S warning` is clean; the only infos left are older ones.

**Run here.** Linux production release build (`flutter build linux --release --dart-define=APP_ENV=production`), under `xvfb-run` with xdotool. The input is a synthetic version-1 vault with one synthetic weight, made with the app's own primitives by a temporary script that was not committed. Command form as in the F006 receipts: `env HOME=<tmp home> LANG=C.UTF-8 xvfb-run -a -s '-screen 0 1280x900x24' tools/linux/vault_unlock_smoke.sh s009-prod-unlock <out> <tmp home> '<synthetic passphrase>' -- human_health_os/build/linux/x64/release/bundle/human_health_os`. **Result: PASS.**
- Wrong passphrase refused.
- The right passphrase opened the vault. Line 1 gained the MAC and a rewrapped passphrase slot; the recovery slot and entries were unchanged.
- Second start: opened, with line 1 and the whole file unchanged.
- Header v2. The data folder held the vault, the empty lock file and the sealed preferences.
- No passphrase in the output or the data folder.
- The screenshot of the second start shows Today with the weight.

**Negative checks** (a stand-in command instead of the app, same script):
- A stand-in that rewrites an already bound v2 line 1 at its second start (new MAC, passphrase nonce and wrapped key) → FAIL ("line 1 at the second unlock: REWRITTEN"). The same stand-in without the rewrite → PASS.
- A plain-text preferences file plus a non-empty lock file → FAIL ("NOT SEALED", "NOT EMPTY").

This was not a gate run and produced no receipt. `run_gate.py` was not run.

## 3. One phrasing for unsaved entries (U063 review note)

Every notice about how long unsaved entries last now says **"until Human OS closes"** / **"Human OS kapanana kadar"**. Before, they said "until the app closes", "until the app is closed", "until the page closes", "uygulama/sayfa kapanana kadar", and, since U063, "until Human OS closes".
- The phrase is true on desktop, phones and the web: closing the tab or window closes Human OS.
- Changed: the storage notices (session only, locked vault kept, platform not built, data folder invalid, browser policy and blocked storage), the capability lines and their TR map, the storage status label, the display-settings notes and the file-import note.
- The web-only restore texts that name the tab ("when you close or reload the tab") are left as they are: they describe restored records in that tab, not the fallback.
- Tests: `shell_test.dart` updated, and the `tools/flutter_appearance_smoke.mjs` regex updated (not run here).
- New `test/widget/s009_fallback_wording_test.dart` (3): every memory-only notice and both settings notes carry the phrase in EN and TR, and a scan of `lib/` finds none of the older phrasings outside comments.

## Checks

`dart format` (no changes), `flutter analyze` (no issues), full `TZ=UTC flutter test -j 4` at 8521a84 (code unchanged since): 2943 passed, 1 skipped, none failed. The smoke was run again on a release build of 9f395da: PASS (same steps as above). Commits: b8212cb (gate), 8ea4fb8 (smoke), 8521a84 (wording), 9f395da (D-064, DATA, this report as WIP), then this report finished.

## Not verified / left

- Windows, macOS, phones, a real screen reader: not run.
- The appearance smoke (`flutter_appearance_smoke.mjs`) was not run after its regex change.
- The "cannot be opened" page names a new vault for the backup restore. Where a platform cannot set the vault aside (`canSetAside` false; no such build today), the button is missing but the text still names it.
- A refused passphrase unlock still cannot tell a changed list from damage (D-064 Limits). The new page appears only when both secrets have been refused for the key list in the same gate.
