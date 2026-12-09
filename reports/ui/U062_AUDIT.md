# U062@v0.32: everyday screens UI audit (AIONIA, YKSmania)

Scope: Today (date line, weight, measurements, Sleep, How you feel, tools, Your data, Explore), Settings, the Your data backup actions, the vault gate (create, recovery key).
Standard: calm and clear for a first-time reader, accessible (48 px targets, headings, labels), responsive, dark by default plus light, system font, no XP or judging colours, natural Turkish and English.

## How it was audited
- Development web build (`APP_ENV=development`, `APP_VERSION=0.3.0+3`, `--no-web-resources-cdn`) at 7e794e6, served locally, driven in headless Chromium with Playwright, Flutter semantics on (as `tools/flutter_web_smoke.mjs` does).
- Screenshots of Today and Settings, scrolled top to bottom, at 360x800 and 1440x900, dark and light, `en-US` and `tr-TR` (132 images); light chosen in Settings as a person does.
- A target scan: every button, checkbox, switch, tab and slider node in the semantics tree with a side under 48 px, on Today and Settings, 360 and 1440, EN and TR.
- The vault gate is not reachable on the web (a web build keeps no vault). A scratch entry point, never committed, opened the gate on a memory vault (staging profile, SYNTHETIC passphrase) for the same sizes, themes and languages: the create step and the recovery key step. The unlock step could not be reached that way (creating the vault before the first frame hung in the browser); it was read in code and its strings checked.
- Screenshots stay out of git (scratch only). The gates' smoke tools refresh `reports/runtime`.

## Before: defects found
| # | Defect | Screen | Size | Theme | Language |
|---|---|---|---|---|---|
| D1 | Top bar icon buttons (Settings, Back) 40x40; Settings > Today screen: tile checkboxes 40 px high, up/down arrows 40x40. Flutter shrink-wraps targets on desktop platforms, a desktop browser included | Today, Settings | 360 and 1440 (desktop browser) | both | both |
| D2 | "Less motion" and "Show Aion" switches sit under the "Font" heading: the heading does not say what is below it, a reader looking for motion does not find it | Settings | all | both | both |
| D3 | The discovery switch in Settings says "Turn off here or in Settings" (TR "Buradan ya da Ayarlar'dan") while the reader is already in Settings | Settings | all | both | both |
| D4 | Restore help uses "checksum" (TR "sağlama toplamı"), jargon for a first-time reader | Today > Your data | all | both | both |
| D5 | Vault gate's way out "Not now: keep this session in memory only" (TR "yalnız bellekte tut"): "memory" is jargon | Vault gate (create, unlock, unreadable) | all | both | both |
| D6 | "Installed version: 0.3.0+3 (source unknown)" (TR "kaynak bilinmiyor"): "source" alone is unclear and differs from About's "Source revision" | Settings > Updates | all | both | both |
| D7 | Awkward Turkish: tool group "Muayene ve sayıların için" | Today | all | both | TR |
| D8 | Awkward Turkish: plant chemicals hint "USDA bitki maddeleri veritabanından bir tabloya internetsiz bak" (title says "Bitki kimyasalları") | Today | all | both | TR |
| D9 | Bottom bar: "Zaman çizelgesi" wraps to two lines, so its icon sits higher than the other four | Today (every primary screen) | 360 | both | TR |
| D10 | Explore card: "0 / 3 tools explored" with a progress bar, on by default | Today | all | both | both |
| D11 | Restore preview and refusal lines still say "checksum matches" / "does not match its checksum" | Your data restore preview | all | both | both |
| D12 | Measurements is a plain section between cards (weight, Sleep and How you feel are cards) | Today | all | both | both |
| D13 | Extended rail items 44 px high; Interface scale slider 44 px high | Rail, Settings | 1440, all | both | both |
| D14 | Passphrase rule ("At least 12 characters…") in small text under the second field | Vault gate create | all | both | both |

Checked and found clean: no heading directly on a heading (Today's tool groups and Settings sections have one level), no decorative numbering, no scrollbar inside a short panel, no overflow or clipping in any screenshot (no overflow message in the console), no dead action seen, no red/green on health values (error colour only on input errors and a refused restore), dark is the default and light works, system font by default, every Settings control has a spoken name.

## Fixed
| # | Change | Test |
|---|---|---|
| D1 | `materialTapTargetSize: padded` in the app theme: icon buttons, checkboxes and radios get 48x48 on every platform (review correction: "Compact" spacing does not shrink them; Material 3 gives icon buttons and checkboxes standard density, so they stay 48x48) | `u062_everyday_ui_test.dart`: top bar Settings and Back, tile checkbox and arrows at least 48x48 on Linux, Windows and macOS |
| D2 | New Settings section "Motion and Aion" / "Hareket ve Aion" right after Font; wide letter spacing stays under Font | EN and TR: heading is a heading; spacing under Font, motion and Aion under the new heading, in order; `u035_text_fit_test.dart` lists the new section |
| D3 | Settings uses its own note: "…Turning it off keeps your records and progress." / "…Kapatınca kayıtların ve ilerlemen korunur." The Today card keeps its note | Widget test of the switch's subtitle; string test |
| D4 | "it is checked first (that it is whole and unchanged, its version, what it holds)" / "(eksiksiz ve değişmemiş mi, sürümü, içinde ne var)" | String test |
| D5 | "Not now: use it without saving anything" / "Şimdi değil: hiçbir şey kaydetmeden kullan" (true on every gate step: nothing is saved, the vault is untouched) | String test; `f006_vault_gate_test.dart` updated |
| D6 | "(source revision …)" / "(kaynak kodu sürümü …)", the words About uses | `u023_settings_nav_test.dart` updated; string test |
| D7 | "Muayene ve hesaplamalar için" | `u015`, `u018` tests updated; string test |
| D8 | "USDA bitki kimyasalları veritabanından bir tabloyu internetsiz incele" | String test |

## Left, and why
- D9: the two-line wrap is the recorded U035 choice (never shrink every label below the person's text size to fit one); the web smoke finds the item by that name. A shorter Turkish bar label needs an owner decision.
- D10: discovery is the owner's optional, calm counter (D-029: three explicitly opened tools, never health progress, can be turned off). Not changed here.
- D11: the restore preview's "checksum" lines are read by existing tests and the screen matrix; worth one wording pass with them (next UI Forge).
- D12: a layout change across Today; out of a "smallest change" pass.
- D13: Material's own rail item height on a mouse-driven wide window, and the slider's 44 px is its track; both keep 48 px wide targets. Not changed.
- D14: legible at every size seen; moving it above the fields is a design change, left for the gate's own pass.
- The vault gate's unlock and recovery steps were not screenshotted (see above); their strings were read.

## Checks
`dart format` (no changes), `flutter analyze` (no issues), full `flutter test`: 2919 passed, 1 skipped, 0 failed. After the fixes the target scan finds no 40x40 control on Today or Settings (360 and 1440, EN and TR), and the Settings screenshots show the new section under Font. Not gated here (`run_gate.py` belongs to the Forge close). No dependency added; storage, vault and invariants untouched (only labels, one Settings grouping and the theme's target size changed).
