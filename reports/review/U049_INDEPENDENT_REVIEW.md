# U049 independent review

Reviewed: commit `c3ce0a3` (parent `3def2e4`), against `docs/DESIGN.md` "U049" and `LORE/DECISIONS.md` D-058.
Review fix: `33371de`.

**Verdict: APPROVE WITH FOLLOW-UPS.** One Medium finding was fixed here, with a test. Nothing High is open.

## What was run (Linux test host, TZ=UTC)

- `dart format --set-exit-if-changed lib test`: clean.
- `flutter analyze`: no issues.
- U049 tests, plus the ClinVar, genetics, app-lock, gate and vault widget tests (`test/domain/{clinvar,g006_clinvar_yield,u049_clinvar_cut_file}_test.dart` and every `test/widget/*` whose name has clinvar, genet, lock, vault, gate or u049): 173 passed, after the fix.
- No build. `build/` was deleted afterwards.

Temporary checks run during the review and then deleted, not committed:

- **gzip fuzz.** Python-made files: an FNAME header, BGZF-like members (FEXTRA, a 28-byte empty last member), every header flag including FHCRC, gzip data nested inside a stored (level 0) and a level-9 member so that `1f 8b 08` shows up inside compressed data, and a small multi-member file with empty members.
  - Whole files decoded byte-exact with random chunk sizes from 1 byte to 70 000 bytes.
  - Cuts: about 230 per file (the first and last 40 bytes plus random points), and every byte position in the small file. All were refused with `GzipIncompleteError` except cuts exactly at a member boundary, which decode to a correct prefix. No cut produced a `FormatException`.
- **Speed.** 148 MB of text, 40 MB gzip, 64 KB chunks, JIT test VM. `gzip.decoder` alone took 313–418 ms; `gunzipStream` took 359–428 ms. With UTF-8 decoding and line splitting, `ClinVarLineSplitter` took about 1.2 s against about 1.0 s for `LineSplitter`.
- **Splitter fuzz.** 400 random strings (ş, ğ, İ, an emoji, `\t`, `\n`, `\r`, `\r\n`) were cut into random 1–7-byte chunks and passed through `Utf8Decoder` and `ClinVarLineSplitter`. The output matched `LineSplitter` exactly, and `endedInsideLine` was right every time.

Reverts (each restored afterwards):

| Reverted | Result |
|---|---|
| `gzip_stream_io.dart` back to `3def2e4` | 6 domain tests and 4 widget tests fail |
| Only the member-start split removed (sentinel kept) | The multi-member tests fail. The fuzz shows whole BGZF-like and multi-member files losing data, and cut files accepted |
| Only the new messenger key on lock removed | Both U-3 widget tests fail (a snack bar is left) |
| Only the U-5 `else if` disabled | Both U-5 widget tests fail (the store is still `SealedAppearanceStore`) |

## Findings

| # | Severity | Where | Finding | Status |
|---|---|---|---|---|
| R-1 | Medium | `human_health_os/lib/src/domain/genetics/clinvar.dart:243,272,279,330-334` (after the fix) | A plain text cut inside its header line, after the `RS# (dbSNP)` column, or just before the header's line break, has no data row. `last` stayed null, so the field-count check never ran, and the file was read as "1 line read, 0 matches": missing shown as zero. The same text inside a `.gz` is already caught by the gzip check, so this only affects `.txt`. | **Fixed** (`33371de`). A text that ends inside its header line is refused as `INCOMPLETE`. Test: `u049_clinvar_cut_file_test.dart` "a file cut inside or right at the end of its header line…" fails on `c3ce0a3` and passes now. DESIGN U049 row 2 got one sentence about it. |
| R-2 | Low (theoretical) | `human_health_os/lib/src/data/local/gzip_stream_io.dart:39,47` | A cut can still be accepted if the last member's header has FEXTRA and is cut so that exactly 10 bytes of the extra field remain. The sentinel's 10-byte header is then read as that extra field, the sentinel's deflate data and trailer complete the member, and the output ends with the sentinel text. The review confirmed this with a crafted file: a whole member, then `1f 8b 08 04 … 0a 00`, was accepted and the second member was lost. It needs XLEN − (extra bytes before the cut) = 10 exactly. BGZF uses XLEN = 6, and ClinVar's `variant_summary.txt.gz` is a single member with no FEXTRA, so a real download cannot hit this. FNAME, FCOMMENT and FHCRC cuts were all refused. | Open, documented. A longer sentinel does not help, because XLEN can be up to 65 535. |
| R-3 | Low | `gzip_stream_io.dart:37-43` | If the file ends in `1f` or `1f 8b` (kept back as a possible member start), those bytes are added inside the `try`. A real CRC or length error in the last member is then reported as `INCOMPLETE` ("download it again") instead of "could not be read". Both refuse the file and use nothing from it. | Open, acceptable. |
| R-4 | Info | `human_health_os/test/widget/u049_clinvar_cut_file_test.dart:54` | "a .gz cut at half" also passes on the old gzip reader: the half-decoded text ends mid-row, so the plain-text last-line check refuses it. The `.gz` path is still covered by the 8-byte-trailer widget case and the domain tests, which fail on the old code. | No change needed. |
| R-5 | Info | `human_health_os/lib/src/domain/genetics/clinvar.dart:330-334` | The field-count check compares against `col.length`. Duplicate or blank header names make `col` smaller, so the check gets more lenient, never stricter. A whole file whose last row has fewer fields than the header and no final line break would be refused; ClinVar does not write such rows. | Acceptable. |

## Areas checked with no finding

**1. Cut-off gzip detection.**
- Whole files are never refused. After the last member, the sentinel goes in its own `add`, so a new member starts there; the fuzz confirmed this at every chunk size.
- A file that itself ends with the sentinel text is fine, because only the last 53 bytes of output are compared, and for a whole file those always come from the sentinel.
- Cut inside deflate data: the sentinel bytes become garbage (`1f` at a block boundary is the reserved BTYPE 3) or simply leave the stream unfinished.
- Cut inside the trailer: the CRC or ISIZE does not match, which gives a `FormatException`, mapped to `INCOMPLETE`.
- Cut inside the header: R-2 aside, these are refused.
- A cut exactly at a member boundary is accepted. That is documented and cannot be told apart from a whole file.
- A malicious file can at most get a partial read of the user's own file, if it ends with the sentinel text in a crafted way. No out-of-bounds read: `_EndCheck` slices are bounds-safe.
- Memory: nothing is buffered whole. Memory per chunk is the output of one input chunk, plus 53 held bytes, plus at most 2 bytes kept back.
- Member-start scan: it is correct across chunk boundaries (`1f` or `1f 8b` kept back) and at chunk ends (`p + 2 < end`). It only ever adds a split point and never merges data. A false match costs one extra `addSlice`, about once per 16 MB of random data. The cost is one `indexOf(0x1f)` pass, which is small (see speed above).

**2. Plain `.txt` last-line check.**
- A whole file without a final line break whose last row has every field is read.
- CRLF: `\r` is a line break, so it is never counted as part of a field.
- A trailing empty line emits nothing and does not set `endedInsideLine`.

**3. `ClinVarLineSplitter`.**
- The cap is checked before any `substring`, so `heldChars` never goes above `maxClinVarLine`.
- `\r\n` split across chunks and empty chunks between `\r` and `\n` are handled.
- Multi-byte UTF-8 split across chunks is handled by `Utf8Decoder` before the splitter. The fuzz shows the output is identical to `LineSplitter`.
- The `identical()` sentinel cannot collide with a real line.

**4. U-3.**
- Only three call sites use the messenger (`your_data_card.dart`, `measurements_card.dart`, `medications_screen.dart`). All are under the navigator, so they resolve to the new inner messenger.
- Nothing above `AppLockGuard` shows snack bars. `MaterialApp` still has its own outer messenger, which is harmless.
- The guard's `State` keeps its type and position, so its timers are not touched. It rebuilds on every app build anyway, so the key change adds no new `didUpdateWidget` path.
- Snack bars work in the new shell (tested).
- `debugAppLockStepFault` is called only inside `assert`, so it is removed in release builds. The variable still exists there but nothing calls it.

**5. U-5.**
- The swap targets only a `SealedAppearanceStore` when there are no vault preferences, and replaces it with an in-memory store. No file store is created, so staging, production and portable builds write no plaintext. The test also checks that no file is new or changed.
- A development desktop's plaintext store is not sealed and stays as it was, which is allowed in development builds.
- A later unlock still attaches the vault store: the memory store is not `persistent`, so the existing `adopt` branch is taken. Checked by reading the code; no extra test.

**6. Wording.**
- EN: "This file looks incomplete; the download may have been interrupted. Nothing from it was used. Download it again and load the new copy."
- TR: "Bu dosya eksik görünüyor; indirme yarıda kesilmiş olabilir. Dosyadan hiçbir şey kullanılmadı. Dosyayı yeniden indir ve yeni kopyayı yükle."
- Both are plain and natural, judge nothing, and show no partial count, which fits "missing is not zero". The text is drawn whole (WholeWordText), and that is tested at 320x640 with 2× text.

## Still open

- R-2 (theoretical FEXTRA cut) and R-3 (misclassification).
- Not verified here, as in DESIGN U049: a real interrupted download of the full ClinVar file, timing on a device or in a release (AOT) build, the web build, and a real screen reader.
