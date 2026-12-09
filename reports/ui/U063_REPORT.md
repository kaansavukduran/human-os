# U063@v0.32: UI follow-ups to U062

Scope: the open items of the U062 audit and its independent review: plain words for the restore check (D11) and the automatic "memory only" fallbacks, Measurements as a card (D12), the Turkish bottom-bar label (D9), and a screenshot of the vault gate's unlock step.
No storage, vault, record or invariant change; no dependency added; synthetic data only.

## 1. Plain words (EN and TR, `lib/src/l10n/strings.dart`)

What the check does in code: a backup's manifest records a digest of its content; restore and import refuse the file when the content does not give that digest (`DIGEST_MISMATCH`), then check the version and every record. A match shows the file is whole and not damaged; it does not prove that nobody rewrote both, so the words promise no more than that. The help text said "whole and unchanged"; it now says "whole and not damaged", the same words the preview uses.

| Where | Before | After |
|---|---|---|
| Restore preview (EN) | …Checksum, version and contents were checked. | …The file is whole and not damaged; its version and contents were checked. |
| Restore preview (TR) | …Sağlama toplamı, sürüm ve içerik kontrol edildi. | …Dosya eksiksiz ve bozulmamış; sürümü ve içeriği kontrol edildi. |
| "Check a backup" line (EN) | Checked: N records and M profiles, checksum matches. Made … | Checked: N records and M profiles; the file is whole and not damaged. Made … |
| "Check a backup" line (TR) | Kontrol edildi: N kayıt ve M profil, sağlama toplamı eşleşiyor. … | Kontrol edildi: N kayıt ve M profil; dosya eksiksiz ve bozulmamış. … |
| Encrypted backup check (EN / TR) | Checked: checksum matches; encrypted; … / Kontrol edildi: sağlama toplamı eşleşiyor; şifreli; … | Checked: the file is whole and not damaged; encrypted; … / Kontrol edildi: dosya eksiksiz ve bozulmamış; şifreli; … |
| Refusal `DIGEST_MISMATCH` (EN) | This backup is damaged: its content does not match its checksum. Nothing was changed. | This backup is damaged: part of the file is missing or was changed after it was made. Nothing was changed. |
| Refusal `DIGEST_MISMATCH` (TR) | Bu yedek bozuk: içeriği sağlama toplamıyla eşleşmiyor. Hiçbir şey değişmedi. | Bu yedek bozuk: dosyanın bir kısmı eksik ya da yedek alındıktan sonra değiştirilmiş. Hiçbir şey değişmedi. |
| Development import preview, backup (EN / TR) | Checksum, version and contents were checked. / Sağlama toplamı, sürüm ve içerik kontrol edildi. | The file is whole and not damaged; its version and contents were checked. / Dosya eksiksiz ve bozulmamış; sürümü ve içeriği kontrol edildi. |
| Development import preview, export (EN / TR) | (an export has no checksum) / (dışa aktarımın sağlama toplamı yoktur) | (an export carries no check that the file is whole) / (dışa aktarım, dosyanın eksiksiz olduğunu ayrıca göstermez) |
| Browser restore help (EN / TR) | (that it is whole and unchanged, …) / (eksiksiz ve değişmemiş mi, …) | (that it is whole and not damaged, …) / (eksiksiz ve bozulmamış mı, …) |

Automatic fallbacks (`storageNotice`, reason `vaultUnreadable`): the saved data could not be opened, or was written by a newer version. In code (`bootstrap.dart` `_openChoice`, and the gate's "Not now" on its unreadable step) the app opens an empty memory store and leaves the file alone, so new entries are not written anywhere and are gone when the app (or, in a browser, the page that is Human OS) closes. "Human OS closes" is used instead of "the app closes" so the line is true in a browser too.

| Case | Before | After |
|---|---|---|
| Newer version (EN) | …update the app to see it. New entries are kept in memory only. | …update the app to see it. New entries are not saved: they last only until Human OS closes. |
| Newer version (TR) | …Yeni kayıtlar yalnız bellekte tutulur. | …Yeni yazdıkların kaydedilmez: yalnız Human OS kapanana kadar kalır. |
| Could not be opened (EN) | …New entries are kept in memory only until this is fixed. | …Until this is fixed, new entries are not saved: they last only until Human OS closes. |
| Could not be opened (TR) | …Bu düzelene kadar yeni kayıtlar yalnız bellekte tutulur. | …Bu düzelene kadar yeni yazdıkların kaydedilmez: yalnız Human OS kapanana kadar kalır. |

The rest of each line ("Nothing was changed on disk", the technical detail) is unchanged. The other session notices already used "entries last until the app closes"; these now match them.

Tests following the new words: `f005_your_data_test.dart`, `f005s2_web_restore_test.dart` (two), `f005s3_dev_import_test.dart` (two). No smoke or screen-matrix tool reads these lines (grep of `tools/`), so `tools/` is unchanged.

## 2. Measurements is a card (D12)

`measurements_card.dart`: the section is now a `Card` with `Space.card` (20) inside, like the weight card (Sleep and How you feel use the same 20), its title a heading node, `semanticContainer: false` as the other Today cards (Q018: each tile and the "More" button keep their own node). The key `measurements-card` stays on the outer widget.
The tile columns are still chosen on the card's whole width (U019): the card's padding would have dropped a 320 dp phone at normal text from two tiles a row to one (caught by `u019_narrow_large_text_test.dart`); now every window and text size gets the same count as before, each tile 20 px narrower. Long readings still wrap without overflow at 320 dp 1× and 360 dp 1.3× (U019 test).

## 3. Turkish bottom-bar label (D9): kept, not changed

"Geçmiş" (or "Tarihçe") was checked and not applied: it clashes with existing meanings in the app.
- The weight card on Today already has a "Geçmiş" heading (`S.history`, its own list of readings), so the bar and Today would show the same word for two different things.
- Turkish correction texts say an old version "geçmişte kalır" / "geçmişte görünür kalır" (stays in the record's history, which is not the Timeline list). With a "Geçmiş" tab, the Timeline principle "eskisi geçmişte görünür kalır" would read as "the old one stays visible on the Geçmiş tab", which is not what happens.
- "Kayıtlar" (records) is used throughout for the records themselves (export, import, restore lines), and "Akış" or "Çizelge" do not read naturally as the name of a dated list.
So the label keeps its two-line wrap at 360 px, the recorded U035 choice (never shrink one label below the person's text size to fit). The web smoke and the screen matrix keep finding "Zaman çizelgesi". A shorter label needs an owner decision on the word.

## 4. Vault gate unlock step screenshot

`integration_test/u063_gate_unlock_screenshot_test.dart` (Linux, real engine): creates a SYNTHETIC production vault in a temporary folder (no records), closes it as a real exit does, then starts the app at the gate 8 times (EN and TR, dark and light, 360 × 800 and 1440 × 900), waits for the unlock step, renders it to PNG through a `RepaintBoundary` and saves it to `$HHOS_SCREENSHOT_DIR` (or a printed temporary folder). It checks the passphrase field and Unlock button are there, no exception, and that showing the gate never changed the vault file. Screenshots stay out of git.
Run here: `xvfb-run flutter test integration_test/u063_gate_unlock_screenshot_test.dart -d linux`: 1 passed, 8 screenshots. Seen: title with lock icon, one-line intro, passphrase field with show button, Unlock, "Forgot the passphrase? Use the recovery key", "Not now: use it without saving anything"; nothing cut or overflowing; at 360 TR the two text buttons wrap to two centred lines. The Linux release-binary smoke (`tools/linux/vault_unlock_smoke.sh`) already captures the locked window; this test adds languages, themes and sizes without a release build.

## Left, and why
- D9: see above (owner decision on a shorter Turkish word).
- D10 (discovery counter): owner's choice (D-029), unchanged.
- "The backup is opened and checked in memory before anything is written" (open-backup dialog) and the lock help ("the key is dropped from memory") still say "memory": they describe where decryption happens, not a fallback, and were outside this slice.
- The unlock step's error state (wrong passphrase) and the recovery step were not screenshotted; the same harness can add them.

## Checks
`dart format` (no changes), `flutter analyze` (no issues), full `flutter test`: 2927 passed, 1 skipped, 0 failed (U062 review: 2923; +4 new). New tests: `test/widget/u063_ui_followups_test.dart` (wording EN and TR; the card at 360 and 1440: a `Card`, same edges and heading inset as the weight card, tiles inside its padding, heading and tile semantics). Not gated here (`run_gate.py` belongs to the Forge close).
