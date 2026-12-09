# DATA: what does a record look like and where is it stored?
Veri modeli ve şemalar (gerçek veri yok). Details: [DATA_MODEL.md](../docs/DATA_MODEL.md), [SECURITY_MODEL.md](../docs/SECURITY_MODEL.md); normative: v0.24 handoff.

## Record envelope (every canonical record)
| Field | Meaning |
|---|---|
| `id` | Stable UUID, never derived from a path or display name |
| `profile_id` | Owning profile (UUID); a portable vault keeps it across machines |
| `kind` | e.g. `body.weight`, `lab.result`, `medication.intake` |
| `state` | OBSERVED · REPORTED · PLANNED · COMPLETED · DERIVED · MODELLED · ASSUMED · UNKNOWN |
| `value` / `value_status` | Typed value (may be absent) / PRESENT · NOT_REPORTED · NOT_MEASURED · NOT_APPLICABLE · UNKNOWN (missing is a status, never 0) |
| `context`, `details` | Free text as typed (≤ 500 chars) / kind-tagged structured value (e.g. blood pressure) |
| `original` | Source representation kept verbatim |
| `provenance` | MANUAL · DEVICE · PROVIDER · DOCUMENT · API · DERIVED · MODELLED · IMPORTED · UNKNOWN |
| `observed_at` / `recorded_at` | When it happened / when it was entered |
| `supersedes_id`, `amend_reason` | Correction lineage; a correction is a new record |
| `deleted_at` | Tombstone |
| `schema_version` | Record schema version |

Profiles: `SELF | REAL_OTHER | SYNTHETIC | SCENARIO`; synthetic and scenario profiles are labelled and never mix with SELF data.

## Record schema versions (all additive; each record written at the oldest schema that holds it)
| Schema | Adds | Decision |
|---|---|---|
| 1 | envelope, profile, `body.weight` (F002) | — |
| 2 | `amend_reason` (correction, entered in error, delete) (F003) | — |
| 3 | `lab.result` with printed details (F004) | — |
| 4 (RS-004) | waist, resting heart rate, blood pressure; `context`, `details` | D-018 |
| 5 (RS-005) | height, body temperature, SpO2, respiratory rate | D-019 |
| 6 (RS-006) | `medication.item`, `medication.plan`, `medication.intake` | D-030 |
| 7 (RS-007) | `sleep.night` | D-031 |
| 8 (RS-008) | `self.feeling_check_in` | D-032 |
| 9 (RS-009) | `nutrition.food_entry` | D-033 |
| 10 (RS-010) | `activity.entry` | D-034 |
| 11 (RS-011) | `condition.entry` | D-035 |
| 12 (RS-012) | `preventive.entry` | D-036 |
| 13 | `document.reference` (RS-013 label not used in the source) | D-040 |
| 14 (RS-014) | `lab.result` printed result: censored (`<`, `≤`, `>`, `≥`) or text | D-043 |
| 15 (RS-015) | lab `reported_at`, `method`, `reference_interval` as printed | D-045 |
| 16 (RS-016) | `glucose.capillary` (mg/dL or mmol/L as chosen), `body.fat_percentage` | D-048 |

An app refuses a store holding a newer record schema (`RECORD_SCHEMA_NEWER`) and leaves it untouched. Synthetic fixtures per schema: `human_health_os/test/fixtures/vault/`.

## Storage by build profile (`APP_ENV`)
| Profile | Where | Encrypted |
|---|---|---|
| development (desktop) | JSON-lines log under XDG (`$XDG_DATA_HOME/human-health-os/`), Application Support or LOCALAPPDATA | No, labelled "not encrypted (development)" |
| development (web) | browser `localStorage` | No |
| staging / production / portable desktop | `hhos-vault-enc` envelope (v2 since S007; v1 still read) (`vault-staging.hhosvault`, `vault.hhosvault`; portable: `UserData/`) | Yes (D-016) |
| non-development web | memory only (G-32) | — |
| phones | app-private `HumanHealthOS/` via native channel (D-026), same policy | per profile |

- Nothing is written before the vault is created or unlocked; a failed unlock writes nothing; never a plaintext fallback.
- Unknown non-empty `APP_ENV`, or a release build without it, falls back to staging (fail closed) and does not open a development vault.
- Never write plaintext health data next to an executable.

## Encrypted vault (D-016)
Line 1: vault id + two wrapped copies of a random 256-bit data key (Argon2id from the passphrase; 160-bit recovery key shown once). Each log line sealed with ChaCha20-Poly1305 as `{"s":seq,"n":nonce,"c":sealed}`, vault id and sequence as associated data. Display preferences sealed beside it in `<vault>.prefs` (D-027).

| Envelope | Line 1 | Decision |
|---|---|---|
| v1 | `format`, `envelope_version`, `vault_id`, `aead`, `keys` | D-016 |
| v2 | + `mac`: HMAC-SHA-256 over version, vault id, cipher and every slot in order, key = HKDF-SHA-256(data key, own label); new slots bound to v2 in their associated data; entries unchanged | D-064 (S007) |

- A slot list the MAC does not prove is refused (`KEY_SLOTS_CHANGED`), nothing written; recovery rebuilds it only when the person chooses.
- A v1 line 1 opens and gains the MAC right after unlock (`replaceFirstLine`, temp and rename); in the same write the passphrase slot is wrapped again bound to v2 with the wrapping key the unlock derived (same key cost and salt, new nonce; no second Argon2id), and a recovery does the same for the recovery slot (S008). A v2 line 1 that S007 migrated with unbound slots is written once more for this. Once a vault has the MAC, a line 1 without it is refused (v2-bound slots, open session): after S008 a stripped line 1, with or without its recovery slot, no longer opens with the passphrase in any session. After a passphrase migration the recovery slot stays unbound until a recovery or rotation; a recovery always sets a new passphrase and leaves only the two slots, both bound. A v1 list of unusual shape is never given the MAC at unlock nor sealed by a passphrase change ("Rotate the key" is the way on). Apps before S007 say "newer" for v2.

## Backup, export, import
- Backup: `hhos-backup` bundle = manifest (format, app version/revision, vault id, schema versions, counts, SHA-256) + log bytes; restore runs the staged gate `stageRestore` before any write (F005).
- Export: `hhos-export` v1 JSON, `encryption: none`; from an encrypted vault only behind the warning (D-044).
- Import: development records enter only an empty encrypted vault (D-050); measurements from a text file come in as one batch, saved all or nothing on every store (D-057, D-059, D-060); other external formats not built (G-31).

## TS reference API
`services/api`: SQLite kernel `migrations/0001_kernel.sql`, invariants as CHECK constraints (PRESENT ⇒ value, COMPLETED ⇒ completion record).
