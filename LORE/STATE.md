# STATE: where are we now? (2026-12-09)
Şu an neredeyiz, sıradaki adım, açık işler. Machine cursor wins: [CURRENT_STATE.json](../project_state/CURRENT_STATE.json).

## Last verified step
- CONFIRMED · 2026-12-09 · S008@v0.32 closed: 14 gates PASS (EV-*-F007-2256…2269). S005–S008 gave data-key rotation (D-062, D-063) and envelope `hhos-vault-enc` v2 with a key-slot set MAC (D-064); passphrase slot rebound at first unlock, a line 1 stripped of its MAC no longer opens with the passphrase.
- PROPOSED · 2026-12-09 · L002@v0.32 built, not yet gated: LORE synced to D-064 (D-041…D-054 moved to `decisions/04`), version 0.3.0+3, 0.3.0 release notes (EN/TR), Pages deploy cause recorded (G-79).

## Next step
- PLANNED · U063@v0.32: UI follow-ups (plain words for checksum and memory-only, Measurements card, Turkish bottom-bar label, gate unlock screenshot).

## Open questions for the owner
- CONFIRMED · 2026-12-09 · GitHub Pages: `deploy` fails on every main push, `build` passes; GitHub says "Branch main is not allowed to deploy to github-pages due to environment protection rules" (default branch is the development branch). Owner only: allow `main` under Settings > Environments > github-pages (G-79, [OPS.md](OPS.md)).
- CONFIRMED · 2026-11-25 · `docs/lore/` (fictional Aion lore, D-051) stays (owner).
- CONFIRMED · 2026-11-25 · LORE adopted; CLAUDE.md and AGENTS.md are the short routers (owner).
- PROPOSED · Decision source of truth: full text stays in `project_state/DECISIONS.md`, LORE holds 5-line summaries with the same id (see [GENERATE.md](GENERATE.md)). Confirm or pick one.
- CONFIRMED · 2026-11-25 · The private backup-folder id is no longer kept in the repository (owner).
- PROPOSED · `CURRENT_STATE.json` `product_version` still reads `0.1.0+1`; the pubspec is `0.3.0+3` since L002 (to be set at L002 close).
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
- G-39 (narrowed by S007, S008): a whole older line 1 of the same data key put back as it was, or only its passphrase slot with the MAC stripped, opens with that copy's passphrase; after a passphrase migration the recovery slot stays unbound until a recovery or rotation (a stripped line 1 opens with the recovery key only as a recovery); vaults not yet unlocked by an S008 app keep the S007 remainder. A rotation ends it. G-33 is closed (D-055, D-062).
- G-35 removal of the newest encrypted entries cannot be detected.
- G-13 OS key stores as a convenience unlock are not built.
- G-43 one canonical unit per kind; no conversion, no UCUM.
- G-10 no SessionStart hook to reinstall Flutter in fresh cloud containers.
