# FIG1 · "Verin nasıl korunuyor?" / "How your data is protected"

Interactive isometric figure for the GitHub Pages site. Built with the Anatomy skill's kit (vendored in `site/protection/kit/`, MIT). Size: Figure (one mechanism), SVG only, no WebGL.

- Pages: `site/protection/index.html` (TR, default), `site/protection/en.html` (EN). Built with `node site/protection/build.mjs`. The output is deterministic (two builds give the same bytes).
- Sources: `build.mjs` (static geometry and page), `parts.mjs` (the key and dial ticks, shared by the build and the page), `live.js` (motion and input), `model.mjs` (every number, with its source line), `protection.css`.
- Published by `.github/workflows/pages.yml`, which copies `site/protection/*.html` into `build/web/protection/` after the Flutter web build.

## Concept mapping
| Object | Vault (code) |
|---|---|
| Drawer of record cards (the one lit accent) | Sealed entries, line 2 onward; one data key seals them all |
| Combination dial | Passphrase key slot (Argon2id from the passphrase) |
| Key lock and the key on the bench | Recovery-key slot (160-bit recovery key, also through Argon2id) |
| Plate with two engraved rows, wire and lead seal | Line 1's slot list and its MAC (HMAC-SHA-256, key HKDF-SHA-256 of the data key) |
| Two bolts into keepers on the drawer | Access: they retract only when a slot opens *and* the MAC proves the list |
| "Break the seal": wire cut, seal cracked; the bolts lift a little and fall back | Changed list: `KEY_SLOTS_CHANGED`, key dropped, nothing written |
| "Rotate": dial checked, cards sealed again one by one, key re-cut, plug re-keyed, seal re-stamped | D-062 rotation: new data key, new recovery key, same passphrase with a fresh salt, every entry sealed again, new MAC |
| "Lock": drawer shuts, bolts drop, key returns to the bench | Data key dropped from memory, bytes zeroed |

Rotation is offered only through the passphrase (the dial turns first) and is refused while the seal is broken, as in `rotateDataKey`. Tampering closes an open safe first. Nothing on the page claims more than the code: no "unbreakable", no cloud. The caption states the limits: copies and backups made earlier keep their own passphrase and recovery key (D-062); an older line 1 of the same file put back whole opens it with that older passphrase until a rotation (G-39, D-064); web builds do not encrypt (the Pages web app is the development build, labelled as such; other web builds keep entries in memory only, G-32). Corrected by the independent review (`reports/review/FIG1_INDEPENDENT_REVIEW.md`).

## Parts
68 solids (the resting key counted: blade, 5 teeth, shoulder, bow): bench plate, 4 feet (flange + foot), ruler strip, label plate, key pad, plinth, body, 2 handle posts + bar, top cap, recess, drawer (floor, 3 walls, 9 cards + 9 index tabs, front, 2 pull posts + bar, label holder + card, 2 keepers), 2 bolt rails, 2 bolts, lock case, dial (escutcheon, dial body, knob), slot plate, lead seal, keyhole escutcheon, plug. Lines and dots on top of that: seams, screws, ruler ticks, dial ticks, rule lines on the plates, seal wire.

## Truth sources (file:line)
- `human_health_os/lib/src/data/crypto/vault_crypto.dart:5-8` Argon2id v1.3; ChaCha20-Poly1305, 256-bit key.
- `vault_crypto.dart:48-50` 19456 KiB (19 MiB), 2 iterations, 1 lane; `:59` fresh 16-byte salt per new slot.
- `human_health_os/lib/src/data/crypto/recovery_key.dart:1-2,23` recovery key: 160 random bits, 8 groups.
- `human_health_os/lib/src/data/local/vault_envelope.dart:8-23` line 1, envelope v2 with `mac`; `:25-27` one random 256-bit data key, held only wrapped; `:169` MAC label; `:175-215` `_slotsMac` (HMAC-SHA-256 over every slot in order, key `hkdfSha256(dataKey, label)` at `:210`); `:642` `randomBytes(32)`; `:693` `KEY_SLOTS_CHANGED` at unlock; `:771` lock drops and zeroes the key; `:1469-1541` `rotateDataKey` (new key at `:1516`, both slots wrapped with `newKdf()`).
- `human_health_os/lib/src/data/local/encrypted_vault.dart:166` `newKdf` defaults to `KdfParams.forNewKey`.
- `LORE/DATA.md:53` nothing written before unlock; `LORE/DATA.md:47-50` storage by profile (web not encrypted).
- `project_state/DECISIONS.md` D-062 (rotation, old copies keep old keys), D-063, D-064 (slot-set MAC, refusal, limits).
- No network: `human_health_os/pubspec.yaml` has no HTTP dependency; `lib/` has no HTTP client; `LORE/ARCH.md:51`.

## Verification
Tools: the skill's `scripts/capture.mjs`, `drive.mjs` and `lines.mjs` with headless Chromium.

- Line ends (`lines.mjs` / `drive.mjs ["lines"]`), both pages × dark and light × five poses (rest; open by dial; open by key, key seated and turned; seal broken; after a refused rotation and a rotation): `line ends: 0 of 248–250 ends` in all 20 runs; `console: clean` every run.
- Audit (`kit/audit.mjs`): not used. The figure has no pipes or cables; painter's order is by construction (drawer clipped to its opening, bolts under the lock case, key drawn last and cut at the plug face) and was checked at 4×.
- No sideways scroll at 1440 and 390 px. No external requests (only the SVG namespace string); no tracking.
- Reduced motion: values jump, no tour, input still works.
- Fixed during review: the key in the lock lay across the slot plate (keyhole moved up and right, plate moved down); the hook end of the key glyph floated (1 line end, fixed); the dial's knurl was too heavy (`faint`); the figure was too small at 390 px (stage scaled to 124% on phones).

Screens read (scratchpad, not committed): desktop light and dark at rest; dial-open and key-open (dark); slowed key insertion contact sheet (16 frames); tamper and refusal 4×; rotation contact sheet (card re-seal sweep, plug turn); phone 390 light (whole page, TR) and dark (EN, tour open); 4× light close-ups of the open drawer and the key on the bench. Committed: `reports/ui/fig1/open-dark.png` (EN, dark, open by the dial, 1×).

## Left
- A real screen reader, Safari, and touch devices: not run (COMPILED, not RUNTIME_TESTED outside headless Chromium).
- The Pages deploy itself is blocked by the environment rule (G-79). The workflow change was checked only as parsed YAML.
