# S009 independent review (vault follow-ups: no recovery slot, smoke rewrite check, fallback wording)

Scope: commits 72a7ec1..7bc074b (`vault_gate_screen.dart`, `strings.dart`, `capabilities.dart`, `tools/linux/vault_unlock_smoke.sh`, `tools/flutter_appearance_smoke.mjs`, tests, D-064 S009 paragraph, `LORE/DATA.md`, `reports/security/S009_REPORT.md`). Security review of the gate routing, the wording, the smoke script and the tests. Data is SYNTHETIC. Not a gate run: `run_gate.py` was not run and no receipt was written.

## Verdict

**PASS with two Low fixes.** No refusal is weakened. The data layer, the envelope and the crypto are unchanged. What the gate learns only picks words and the next page. The new texts are true in every state that reaches them. Fixes: (1) no test covered forgetting the findings at "Try again", so a new test was added; (2) the smoke's preferences check was structural only, so a base64-encoded plain JSON record passed and symlinks were not listed. Both are fixed.

## Checks

| Claim | Result | Evidence |
|---|---|---|
| Data layer, envelope, crypto unchanged | Holds | `git diff --stat 72a7ec1..7bc074b -- human_health_os/lib` lists only `vault_gate_screen.dart`, `strings.dart` and `capabilities.dart` (one string). Nothing under `lib/src/data` or crypto changed. |
| Recovery `NO_SUCH_KEY` writes nothing ("nothing was changed") | Holds | `EncryptedVault.recover` → `EncryptedLogSink.unlock`: `raw.read()`, `EnvelopeHeader.parse`, then `header.slot(kind) == null` throws `NO_SUCH_KEY` before any derivation, `_open` or `changePassphrase`. `_locked` gives the lock back. A passphrase refusal (`KEY_SLOTS_CHANGED` or `NO_SUCH_KEY`) is thrown from the same function, also before `_addKeySlotMac`. Every widget step compares `disk.raw.text` with the tampered bytes. |
| "About the key list, not the records" | Holds | The trigger is only a missing slot of a kind on line 1. No record was read or judged. The text says only that the state concerns the list. |
| "No longer has a recovery key" / "changed outside Human OS" | Holds | Every app version since the first envelope (7e7f273) writes both slots, so a missing recovery slot is always an outside change. The `neither` page is reached only with that slot missing and the passphrase refused for the list. D-064's "or a version-1 list that never had one" is possible only through outside edits (Info). |
| Findings only choose words; cannot skip a check | Holds | `_noRecoverySlot` and `_passphraseRefusedForSlots` are read only in `_noRecoveryKey` (texts and buttons), in the unlock's `wrongSecret` text and in the `_run` catch routing. No data call depends on them. Every step calls `_vault.unlock` / `_vault.recover`, which read the file again. |
| Forgotten at Try again / set-aside | Holds; was untested | `_forgetSlotFindings()` runs in `_retryInUse` (the only re-inspection) and after a successful `setAside`. Mutation "forget does nothing": all 8 S009 gate tests still passed. **Fixed:** new `test/widget/s009_review_forget_test.dart` fails under that mutation. |
| "Start a new vault" keeps the copy | Holds | `_startNew` → confirmation dialog → `EncryptedVault.setAside` (holds the lock) → `storage_io.dart` `setAsideStore` renames to `<vault>.locked-<stamp>` and syncs the folder. Nothing is deleted. The test checks `disk.keptAside == tampered`. |
| A build that cannot set aside | No such flavour | `canSetAside` is `setAsideStore != null`. The only production `EncryptedVault(...)` (`storage_io.dart`) always passes one. Non-development web has no vault (memory only), and development has no gate. So no build shows the `neither` page without the button. The report's note ("no such build today") is accurate. |
| Nothing before unlock, no plaintext | Holds | "Not now" on the new page uses `StorageReason.sessionOnly` / `LOCKED_VAULT_KEPT` (memory). Set-aside is a rename. Nothing else writes. |
| Smoke: second unlock byte for byte | Real and strict | Its own log (`$LOG2`), its own `vault_unlocked` event, liveness, the line-1 sha256 equal to the one after the first run, and the whole-file sha256 equal to `$after`. `mac_line1` requires v2, a 32-byte MAC and the two usual slots. |
| Smoke: relaxed data-folder check | Held with a gap; **fixed** | It allows exactly `<vault>.open-lock` (must be empty) and `<vault>.prefs`. The prefs check was shape only: `{"format","vault_id","n","c"}` with base64 `c` of 16 bytes or more passed even when `c` was a base64-encoded plain JSON record (driven: exit 0). It now also fails when `c` decodes to UTF-8 JSON. The listing was `find -type f`, which skips symlinks; it is now `-mindepth 1 ! -type d`. Re-driven: plain, base64-plain, wrong vault id and extra field all FAIL; random sealed bytes PASS. Without the key it remains a format check, not proof of encryption (Info). |
| Smoke: `python3 -I`, shellcheck | Holds | All three helpers use `python3 -I` with quoted heredocs and argv input, and no eval. `bash -n` is clean. `shellcheck -S warning` is clean; the three infos (SC1091, SC2015 ×2) are older lines. |
| Smoke run | PASS here | Linux production release build of this tree, the author's synthetic v1 fixture (synthetic passphrase), `xvfb-run`. Wrong passphrase refused; first unlock migrates line 1 (accepted by `migrated_line1`); second unlock opened with line 1 and the file unchanged; files: the vault, an empty lock file, sealed prefs; no passphrase in the output or the data folder. Result PASS. Not a gate run, no receipt. |
| "Old check failing since S002 although the gate passed" | Partly. The gate never ran this script. | `vault_lock_io.dart` never deletes `<vault>.open-lock` (S002), so the old "only the vault" check could not pass after S002. But the 14-gate set (scratch runner `mkgates.py`) builds Linux as **development** and runs `tools/linux/measurements_smoke.sh`, the Linux `integration_test` and the appearance smoke. It never runs `vault_unlock_smoke.sh`. The only receipts of this script are `EV-RUNTIME-F006-0003`, `-0006`, `-0009` (F006, before S002). So it was not "failing while the gate passed": no gate ran it after F006, and the failure was latent. |
| Wording: one phrase, EN/TR | Holds | Old phrasings are gone from `lib/` (grep and `s009_fallback_wording_test`). On the web, closing the tab closes Human OS, so the phrase is true. The web restore texts ("when you close or reload the tab") are consistent and more specific. A reload also clears memory entries on the web, which the general phrase does not name (Info, as before S009). |
| Appearance smoke regex | Matches; **run here** | `settings_screen.dart` shows `settingsSessionOnly` ("…until Human OS closes." / "…Human OS kapanana kadar tutar."). `node tools/flutter_appearance_smoke.mjs` on a development web release build: 24/24 PASS (en-US, tr-TR, de-DE), including "session persistence explained". |
| Tests assert behaviour | Holds (after the fix) | Mutations on the gate (S009 gate tests + the new test, 9 tests): recovery `NO_SUCH_KEY` branch off → 7 fail; passphrase-refused flag never set → 5 fail; wrong-passphrase text always the ordinary one → 2 fail; "start a new vault" shown before the passphrase was refused → 2 fail; forget does nothing → 1 fail (only the new test). The author's 6/8 figure is reproduced. |
| LORE/DATA.md, D-064 | Accurate, within limits | DATA.md is 77 lines (limit 120); the added sentence matches the code. D-064 lives in `project_state/DECISIONS.md` (no line limit there); test counts 5/8/3 match the files. The LORE/DECISIONS.md summary of D-064 is not amended for S009 (not required). |

## Findings

| # | Severity | Status | Finding |
|---|---|---|---|
| R-1 | Low | Fixed (commit "S009 review: test that the gate forgets…") | No test covered `_forgetSlotFindings`: emptying it failed none of the 8 gate tests. New test: no recovery slot → passphrase refused → in use → file put back whole → Try again → a wrong passphrase gets the ordinary text and the right one opens Today. |
| R-2 | Low | Fixed (commit "S009 review: unlock smoke refuses…") | The smoke's sealed-preferences check accepted plain JSON that was only base64-encoded, and `find -type f` skipped symlinks in the data folder. Fixed and re-driven, and the smoke was re-run (PASS). |
| R-3 | Info | Open | A finding can go stale inside one gate: a passphrase refusal remembered before the file is changed by another program, with no "Try again" between, makes a later recovery `NO_SUCH_KEY` show "cannot be opened". The words only; "Back to unlock" tries the file again and the data layer decides. |
| R-4 | Info | Open | The report's claim about the old smoke check is accurate on the facts (it could not pass after S002), but the gate never ran this script (see Checks). The Linux vault unlock smoke is not part of the 14-gate set. |
| R-5 | Info | Open | On the web, a reload also clears memory entries; "until Human OS closes" does not say it (the restore texts do). This was the same before S009. |

## Test counts

`dart format` (0 changed), `flutter analyze` (no issues), full `TZ=UTC flutter test -j 4` on this tree: **2944 passed, 1 skipped, 0 failed** (the author's 2943 + the new review test).

## Not verified

Windows, macOS, phones, a real screen reader. The smoke and the appearance smoke were run here outside the gate, with no receipt.
