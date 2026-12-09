# FIG1 independent review · "Verin nasıl korunuyor?" / "How your data is protected"

Reviewed: branch `worktree-agent-af4e09ac77ea3f63e` (93b0500, 78700f3, 8d856cd, ab7438d on 72a7ec1), merged fast-forward. Bar: the Anatomy skill's `SKILL.md` and `references/verify.md`.

**Verdict: PASS after fixes.** Three medium findings were fixed in 30bbc41 (a wrong limits sentence, low contrast of the caption and legend, the MIT notice missing from the published pages). Nothing above low is left open. Status stays COMPILED: checked in headless Chrome only.

## Checks
| Check | Evidence | Result |
|---|---|---|
| Argon2id 19456 KiB (19 MiB), 2 passes, 1 lane, 16-byte salt per slot | `vault_crypto.dart:5-6,48-50,59` | true |
| ChaCha20-Poly1305, 256-bit data key | `vault_crypto.dart:7-8`; `vault_envelope.dart:25-27,642` (`randomBytes(32)`) | true |
| Recovery key: 160 bits, shown once, also through Argon2id | `recovery_key.dart:1-3,23`; `vault_envelope.dart:25-27` | true |
| Slot-list MAC: HMAC-SHA-256 over every slot in order, key HKDF-SHA-256 of the data key | `vault_envelope.dart:13-18,169-215`; D-064 | true |
| Changed list refused `KEY_SLOTS_CHANGED`, key dropped, nothing written | `vault_envelope.dart:688-692`; D-064 | true (the recovery "rebuild the key list" path is not shown: an omission, not a false claim) |
| Rotation needs the passphrase and the open vault; refused when the list is not proven; new data key, new recovery key, same passphrase with fresh salts, every entry sealed again, checked before one rename | `rotateDataKey` `vault_envelope.dart:1437-1541` (`_checkSlots` before re-sealing); D-062 | true |
| Lock: key dropped, bytes zeroed | `close()` `vault_envelope.dart:771-790` (`fillRange(0)`) | true for the key (decrypted strings cannot be wiped, G-37; the figure claims nothing about them) |
| Nothing written before unlock; app sends nothing | `LORE/DATA.md` storage rules; no HTTP client in `lib/` | true |
| Web statement | `pages.yml` builds `APP_ENV=development`; `LORE/DATA.md` (development web: localStorage, unencrypted; other web: memory only); G-32; banner `DEVELOPMENT BUILD` / `GELİŞTİRME SÜRÜMÜ` (`strings.dart:188-205`) | fixed, see F1 |
| Overclaims, diagnosis, personal data, account or model ids | both pages read in full | none |
| TR natural and complete, EN/TR equivalent | read side by side | yes; one literal word fixed (F1) |
| Reproducible build; committed HTML equals the build | `node site/protection/build.mjs` three times: same SHA-256; `git status` clean after building | yes |
| Line ends | skill `scripts/lines.mjs`, both pages × dark and light, at rest (motion and reduced), and `drive.mjs ["lines"]` with the key open, the seal broken and after a rotation | `line ends: 0` every run, console clean |
| Captures | `capture.mjs` 1440 and 390, dark and light; 4× close-ups of the front (dial, keyhole, sealed plate, bolts), the side face and the key on the bench; drawer opened by the key | reads at once as a small safe on a bench; drawer, cards, bolts and key read; no floating lines |
| Keyboard, 48 px targets, focus, live region | `drive.mjs` measure: 5 buttons and the language link 48 px high; Tab shows a 2 px focus ring; stage `tabindex=0` with shortcuts 1/D, 2/K, T, R, L/Escape; `role=status aria-live=polite` | yes |
| Reduced motion, offscreen stop | `live.js`: values jump and the tour is off under `prefers-reduced-motion`; `IntersectionObserver` stops the loop | yes |
| Horizontal scroll at 390 px | `capture.mjs`: `scrolls sideways: no`; `scrollWidth` 390 | none |
| Contrast | computed: detail and caption text 6.9:1 light, 7.4:1 dark; button borders 3.3:1 and 3.4:1 | fixed, see F2 |
| External requests, storage | only `http://www.w3.org/2000/svg` (namespace) and relative `en.html`/`index.html` links; no `localStorage`, `fetch` or cookies | none |
| Vendored kit | `site/protection/kit/*` byte-identical to the skill's `kit/iso-kit.mjs`, `kit/lathe.mjs` and `LICENSE` (MIT) | yes; see F3 for the published copy |
| Workflow | diff adds only `site/**` to the paths and one copy step; `yaml.safe_load` passes; neither `human_health_os/web/` nor Flutter's web output has `protection/`, so `build/web/protection/` cannot clash; the pages use relative links only and the README link is a repository path, so `--base-href "/<repo>/"` does not touch them (`/<repo>/protection/` serves `index.html`) | yes |

## Findings
| # | Severity | Finding | Status |
|---|---|---|---|
| F1 | Medium (truth) | The caption's limits said "an older copy of the whole file still opens with that copy's passphrase until a rotation". Wrong on both counts: an earlier copy keeps opening with its own keys for good (D-062), and the G-39/D-064 remainder is an older **line 1** put back into the same file, which a rotation ends. It also contradicted the figure's own "rotated" text. The web sentence left out that other web builds are memory only. | Fixed 30bbc41: EN and TR rewritten to match D-062, D-064, G-39 and G-32 and to name the on-screen label. TR "anahtar bırakıldı/bırakılır" (too literal for "dropped") is now "bellekten atıldı/atılır". The same sentence in `reports/ui/FIG1_PROTECTION.md` was corrected. |
| F2 | Medium (accessibility) | The kit's legend (keys and the whole caption, 13 px), the footer and the card corners (hint, title) used the muted grey: 2.99:1 on the light page, 3.86:1 dark, under 4.5:1. | Fixed 30bbc41: `protection.css` gives them the text colour (6.9:1 light, 7.4:1 dark or better). |
| F3 | Medium (licence) | The pages inline the vendored kit and only the HTML is published to Pages, but the HTML did not carry the MIT copyright and permission notice. | Fixed 30bbc41: `build.mjs` writes the kit's `LICENSE` text as a comment before the inlined kit in both pages. |
| F4 | Low (craft) | The four side rivets (0.45 dots at z 47) on the large right face read as dust at 1×; the side face holds only the handle and the body seam. | Open: acceptable for a Figure; rings or a nameplate would help. |
| F5 | Low (wording) | The lead names "staging and production builds for desktop and phones" and leaves out the portable desktop build, which also uses the vault. | Open: an omission, not a false claim. |
| F6 | Low (behaviour) | "Rotate the key" from a locked safe turns the dial and opens it first; the app offers rotation only while unlocked. The caption says so, and the motion shows the passphrase step. | Accepted as a fair compression. |

## Not run
A real screen reader, Safari, touch devices; the Pages deploy itself (blocked by G-79), so the workflow change is checked as parsed YAML and by reading. A Flutter service worker, if the pinned Flutter still emits one, was not exercised against `/protection/`.
