# STATE: where are we now? (2026-11-25)
Şu an neredeyiz, sıradaki adım, açık işler. Machine cursor wins: [CURRENT_STATE.json](../project_state/CURRENT_STATE.json).

## Last verified step
- PROPOSED · 2026-12-09 · S007@v0.32 built, not yet gated: key slots authenticated as a set (G-39, D-064: envelope version 2, line-1 MAC; older vaults gain it at unlock; no downgrade; recovery rebuilds a changed list only when asked) and S006 review items.
- CONFIRMED · 2026-12-09 · S008@v0.32 closed (passphrase slot rebound with v2 AAD at first unlock, stripped line 1 no longer opens; clearer KEY_SLOTS_CHANGED words); 14 gates PASS (EV-*-F007-2256…2269).
- PROPOSED · 2026-12-09 · S008@v0.32 built, not yet gated: the migration write rewraps the opening slot with the v2 associated data (no second key derivation; a recovery rewraps the recovery slot), so a stripped line 1 no longer opens with the passphrase in a fresh session (D-064, G-39 narrowed); KEY_SLOTS_CHANGED says what helps in each place (S007 review F-2).

## Next step
- PLANNED · L002@v0.32: LORE sync after S005–S008, version 0.3.0+3, release notes.

## Open questions for the owner
- PROPOSED · GitHub Pages: `pages.yml` needs the one-time setting Settings > Pages > Source: GitHub Actions (owner only).
- CONFIRMED · 2026-11-25 · `docs/lore/` (fictional Aion lore, D-051) stays (owner).
- CONFIRMED · 2026-11-25 · LORE adopted; CLAUDE.md and AGENTS.md are the short routers (owner).
- PROPOSED · Decision source of truth: full text stays in `project_state/DECISIONS.md`, LORE holds 5-line summaries with the same id (see [GENERATE.md](GENERATE.md)). Confirm or pick one.
- CONFIRMED · 2026-11-25 · The private backup-folder id is no longer kept in the repository (owner).
- UNKNOWN · Dates of D-003…D-007 and D-022 are not written in the source.
- UNKNOWN · Live Linux app id: D-012 target `com.humanos.HumanHealthOS` vs `org.humanhealthos.HumanHealthOS(.Encrypted)` named in D-049.
- UNKNOWN · Duplicate ids: D-029 (two entries, here D-029a/D-029b); G-70 and G-71 (two rows each in KNOWN_GAPS).
- UNKNOWN · G-03 ("no Dart engines") and G-11 ("CI never run") read as stale against D-037/D-038 and later CI work; not re-checked.
- UNKNOWN · ADR-IMPL-001, D-001 and D-002 have no entry in `project_state/DECISIONS.md`.

## Open gaps (top 10 of [KNOWN_GAPS.md](../project_state/KNOWN_GAPS.md); risks: [RISKS.md](../project_state/RISKS.md))
- G-71 signed packages, Android key continuity, Apple notarization/store, trusted updater, two-package update drill; an update check needs an owner decision on network use.
- G-32 encrypted browser storage: non-development web builds are memory only.
- G-27 lab interpretation engine exists in Dart but is not wired into the app.
- G-76 (narrowed) development records under another SELF profile are refused, not merged; other-platform file choosers NOT_RUN.
- G-31 no import of external formats (CSV, FHIR, documents).
- G-33 closed by S005 (D-062): passphrase change (D-055) and data-key rotation with a new recovery key, both while unlocked; copies made before keep the old key.
- G-35 removal of the newest encrypted entries cannot be detected.
- G-13 OS key stores as a convenience unlock are not built.
- G-43 one canonical unit per kind; no conversion, no UCUM.
- G-10 no SessionStart hook to reinstall Flutter in fresh cloud containers.
