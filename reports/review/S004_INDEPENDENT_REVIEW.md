# S004 independent review

Scope: commit `4b680f4`. `AppearanceController.adopt` now reads the new vault's preferences inside the same `_saving` chain as the saves. Data is SYNTHETIC.

## Verdict

**APPROVE AFTER FIXES.** The overlap that W001 F-6 named is closed. With only the old `appearance_scope.dart` restored, in a scratch copy, all three s004 tests fail.

Checked and found sound:
- **No deadlock.** `adopt` waits on its own read, not on `_saving`. `_saving` itself cannot fail.
- **Last change wins.** Saves still run in the order they were made.
- **`VAULT_LOCKED` stays honest.** A save that reaches a closed sink still fails with `VAULT_LOCKED`.
- **The app lock's 5 s wait** now also covers the read.
- **CLAUDE.md rule 2 holds.** Nothing is written outside the vault or before unlock.
- **r005 still tests the same thing.** It changed only because the old order would now deadlock.

## Findings

| # | Severity | Finding | Status |
|---|---|---|---|
| F-1 | Medium (new) | A save hangs past the lock's 5 s wait. Then: adopt vault 1, lock, adopt vault 2. When the save ends, read #1 is stale, and its `_save` writes this session's choices into the *current* store, which belongs to vault 2. Vault 2's file then held `language:"system"` while the screen showed `tr`. Reproduced with a probe. | Fixed `ebeff0a`: a guard after the read (`if (!identical(store, next)) return;`), plus a fourth s004 test that fails without the guard |
| F-2 | Low | A hung save now also delays applying the adopted vault's choices. | Documented in DESIGN row 3; no timeout added |
| F-3 | Low | "Half-written" was overstated: the real store writes a `.tmp` file and then renames it. The actual hazards are a blocked rename on Windows, or a read that sees the old file. | Reworded in `ebeff0a` |
| F-4 | Info | The r005 change is equivalent; s004 test 1 covers the held-read case. | — |

After the fixes: s004 4/4, full suite 2270 passed and 1 skipped (implementer's run). A real Windows run is CI only.
