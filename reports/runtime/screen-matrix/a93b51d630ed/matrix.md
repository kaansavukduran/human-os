# Screen matrix (Chromium) at a93b51d630ed

Tool: `tools/flutter_screen_matrix.mjs` · 2026-12-03T11:27:26.279Z · chromium 153.0.8010.12 · working tree dirty: false
Release build main.dart.js sha256 `b0ebab2b3cb33229aea90c657cc9ce0ede1b2da5b841ba67c7534b513dceb491` · debug build sha256 `0aed0a79dd6e4550c4715d51db1c1768ab65d62614ce6040b86ac248b48a1e54`

**24 cells: 21 PASS, 3 FAIL.**

Touch sizes run as Android Chrome (touch, mobile user agent); desktop runs as desktop Chromium. 2× text sets the browser font size to 32px (Flutter web reads it as its text scale). Checks are listed in matrix.json → checks.

## u046

| Screen | small-phone 320x640 · en-US | desktop 1440x900 · en-US | small-phone 320x640 · tr-TR | desktop 1440x900 · tr-TR |
|---|---|---|---|---|
| Genetics | PASS | PASS | PASS | PASS |
| Plant chemicals | PASS | PASS | PASS | PASS |

## u046-text-2x

| Screen | small-phone 320x640 · en-US | small-phone 320x640 · tr-TR |
|---|---|---|
| Genetics | PASS | PASS |
| Plant chemicals | PASS | PASS |

## q010-data

| Screen | small-phone 320x640 · en-US | desktop 1440x900 · en-US | small-phone 320x640 · tr-TR | desktop 1440x900 · tr-TR |
|---|---|---|---|---|
| Genetics: synthetic file | PASS | PASS | FAIL | FAIL |
| Plant chemicals: synthetic file | PASS | PASS | PASS | PASS |

## q010-data-text-2x

| Screen | small-phone 320x640 · en-US | small-phone 320x640 · tr-TR |
|---|---|---|
| Genetics: synthetic file | PASS | FAIL |
| Plant chemicals: synthetic file | PASS | PASS |

## FAIL list

- **Genetics: synthetic file** · q010-data · small-phone 320x640 · tr-TR (q010-data_small-phone_tr-TR_Genetics-synthetic-file.png)
  - no_english_on_tr: "GeriGenetik1: 2 2: 1 3: 1 5: 1 7: 1 11: 1 17: 1 X: 1 MT: 1rs9100001, k" (to, file, summary, file, summary); "1: 2 2: 1 3: 1 5: 1 7: 1 11: 1 17: 1 X: 1 MT: 1rs9100001, kromozom 1, " (to, file, summary, file, summary); "ncbi.nlm.nih.gov/snp sitesinde bir gen ara (örneğin GABRB3), sonra Sen" (to, file, summary, file); "dbSNP Summary dosyası yükle" (summary); "GeriGenetikrs9100001, kromozom 1, konum 110001, A, Grs9100002, kromozo" (to, file, summary, file, summary, summary, summary, summary); "rs9100001, kromozom 1, konum 110001, A, Grs9100002, kromozom 1, konum " (to, file, summary, file, summary, summary, summary, summary)
- **Genetics: synthetic file** · q010-data · desktop 1440x900 · tr-TR (q010-data_desktop_tr-TR_Genetics-synthetic-file.png)
  - no_english_on_tr: "GeriGenetikHam DNA dosyanın hangi varyantları içerdiğini gör. Her şey " (to, file, summary, file, summary, summary, summary, summary); "Ham DNA dosyanın hangi varyantları içerdiğini gör. Her şey bu cihazda " (to, file, summary, file, summary, summary, summary, summary); "ncbi.nlm.nih.gov/snp sitesinde bir gen ara (örneğin GABRB3), sonra Sen" (to, file, summary, file); "dbSNP Summary dosyası yükle" (summary); "ftp.ncbi.nlm.nih.gov/pub/clinvar/tab_delimited/ adresinden variant_sum" (summary, summary, summary); "GeriGenetikKromozoma göre1: 2 2: 1 3: 1 5: 1 7: 1 11: 1 17: 1 X: 1 MT:" (to, file, summary, file, summary, summary, summary, summary)
- **Genetics: synthetic file** · q010-data-text-2x · small-phone 320x640 · tr-TR (q010-data-text-2x_small-phone_tr-TR_Genetics-synthetic-file.png)
  - no_english_on_tr: "GeriGenetikrs9100008, kromozom 17, konum 880008, G, Grs9100009, kromoz" (to, file, summary, file); "rs9100008, kromozom 17, konum 880008, G, Grs9100009, kromozom X, konum" (to, file, summary, file); "ncbi.nlm.nih.gov/snp sitesinde bir gen ara (örneğin GABRB3), sonra Sen" (to, file, summary, file); "GeriGenetikrs9100010, kromozom MT, konum 1100010, AÖncekiSonrakiBir ka" (to, file, summary, file, summary); "rs9100010, kromozom MT, konum 1100010, AÖncekiSonrakiBir kaynak paketi" (to, file, summary, file, summary); "dbSNP Summary dosyası yükle" (summary)

## NOT TESTED

| What | Status | Reason |
|---|---|---|
| Real Android phones and tablets | NOT TESTED | not available in this container |
| Real iPhones and iPads (iOS/iPadOS) | NOT TESTED | not available in this container |
| Windows desktop app | NOT TESTED | not available in this container |
| macOS desktop app | NOT TESTED | not available in this container |
| Firefox | NOT TESTED | not available in this container |
| Safari | NOT TESTED | not available in this container |
| Screen readers: TalkBack | NOT TESTED | not available in this container |
| Screen readers: VoiceOver | NOT TESTED | not available in this container |
| Screen readers: NVDA | NOT TESTED | not available in this container |
