# Q012 independent review

Range: baea656..bf2e3b4 (22a2feb, 7671f13, d8028f9, bf2e3b4). Reviewed from the code, the tests and `matrix.json`, not from the implementer's report.

**Verdict: APPROVE WITH FOLLOW-UPS.** The ClinVar fix is correct and its test really fails on the old code. The matrix tool loosens nothing. The scale note now points the right way on every layout. The report's script counts match `matrix.json` exactly. Its by-eye count was off by one, and I corrected it. One open Medium: a truncated `.gz` is read without any warning. That problem existed before Q012, but 22a2feb is what makes it reachable in the native apps.

## Checks run (this worktree, at bf2e3b4 and again after the fixes)

- `dart format --set-exit-if-changed lib test`: 343 files, 0 changed.
- `flutter analyze`: no issues.
- `TZ=UTC flutter test` on the two new Q012 tests, the new review test, every `*genetics*` and `g00*` widget test, `test/domain/clinvar_test.dart` and `u005_settings_test.dart`: 91 passed, 0 failed.
- Old code put back: `genetics_screen.dart` from baea656 and `strings.dart` from 7671f13. With those files, `q012_clinvar_byte_stream_test.dart` fails 4 of 4 and `q012_scale_note_direction_test.dart` fails 2 of 2. With the current code, both pass.
- A separate script on the Dart VM (scratchpad only, not committed) gave these results:
  - A `Stream<Uint8List>` held as a `Stream<List<int>>` throws a `TypeError` at `.transform(Utf8Decoder())`.
  - After `.map<List<int>>`, a full `.gz` decodes. So do a multi-member `.gz` and an empty stream (0 lines).
  - Non-gzip bytes throw a `FormatException`.
  - A truncated `.gz` (cut at half, or with the 8-byte trailer missing) decodes with no error.
- `build/` was deleted after the run. No web build was made.

## Findings

| # | Severity | Where | Finding | Status |
|---|---|---|---|---|
| 1 | Medium (existed before Q012, reachable on native since 22a2feb) | `human_health_os/lib/src/data/local/gzip_stream_io.dart:4-5`, `lib/src/features/genetics/genetics_screen.dart:297-300` | `gzip.decoder` reports nothing when a `.gz` is cut short, for example by an interrupted download. It yields the rows that were decompressed and stops. The page shows "N lines read; M entries match" from part of ClinVar. A variant past the cut then looks like it has no ClinVar entry, which is close to the "missing ≠ zero" invariant. Before 22a2feb the system chooser's path threw on every native build, so this path could not be reached there. A trailer (ISIZE/CRC) check is not a small fix: the decoder accepts multi-member gzip, and a check on the last member alone would wrongly refuse a multi-member file. It needs a design decision (refuse or warn; which words in EN and TR). The same question applies to a truncated plain `.txt`. One option is a check that the file ends with a newline. | **Open**: propose a bounded follow-up FORGE. |
| 2 | Low | `reports/runtime/screen-matrix/7671f135faff/Q012_REVIEW.md:44, 93, 111, 145, 149` | The by-eye row said 36 cells (35 PASS, 1 FAIL) and "the other 538 cells". The 36 kept screenshots show 35 distinct cells: `q012-text-2x … second-file-after-ClinVar` also has its `_after-load` shot, which is not a separate cell in `matrix.json`. The correct figures are 35 cells by eye (34 PASS, 1 FAIL) and 539 cells with only the script's verdict. "At least one from every group" also overstated the coverage: it is every group family in the table, not each of the 96 groups. Script counts were not affected. | **Fixed** in 1c9fb34. |
| 3 | Low (test gap) | `human_health_os/test/widget/q012_clinvar_byte_stream_test.dart` | The new test covered only the success path, .txt and .gz. The error paths had no test with a real `Stream<Uint8List>`. | **Fixed** in 1c9fb34: new `test/widget/q012_review_clinvar_stream_errors_test.dart`, EN/TR, 6 tests. An empty file gives NOT_CLINVAR. A `.gz` that is not gzip gives READ_FAILED. A stream that fails part-way gives READ_FAILED with no partial counts. In every case nothing is counted and `release()` is called once. On the old code the empty-file case would say READ_FAILED, so this test also guards the fix. |
| 4 | Info | `human_health_os/lib/src/domain/genetics/clinvar.dart:147` | `maxClinVarLine` is applied only after `LineSplitter` has built the line. A large file with no newlines would be held in memory as one string. This existed before Q012 and is not a regression. | Open (note). |
| 5 | Info | `human_health_os/lib/src/l10n/strings.dart:1712` | The TR wording "Yukarıdaki yazı boyutu ayarı bağımsızdır." is natural and complete, and it mirrors the EN sentence. "… bundan bağımsızdır" would say what it is independent of, but that is optional. | No change. |

## Per commit

### 22a2feb: ClinVar from the chooser's byte stream (`genetics_screen.dart:288-296`)

- **Correctness.** Dart generics are covariant, so a `Stream<Uint8List>` can be held as a `Stream<List<int>>`. `transform` then checks its argument against `StreamTransformer<Uint8List, …>`, and `Utf8Decoder` and `gzip.decoder` fail that check. `.map<List<int>>((c) => c)` creates a real `Stream<List<int>>`. This covers both `openRead` and the `Stream.fromFuture(read())` fallback, which has the same problem. `transform`/`openRead` has no other use in `lib/`, so no other site has this bug.
- **Memory.** `map` passes chunks one at a time. Decoding stays streamed: gzip, then UTF-8, then lines. `readClinVar` keeps only the matches. The whole file is never held.
- **Error paths.**
  - Cancel: `picked == null` returns, and the outer `finally` resets busy.
  - Empty file: NOT_CLINVAR.
  - Corrupt `.gz` or a stream error: READ_FAILED.
  - `release()` runs in the inner `finally` on every path once a file was picked.
  - Truncated `.gz`: see finding 1.
- **Test.** Not tautological. It asserts that the picker's stream is a `Stream<Uint8List>` at run time, and it fails 4 of 4 on baea656's screen.
- **Privacy and vault.** The genetics files and `gzip_stream_*` contain no file writes, `print`s or preferences. The ClinVar result stays in memory, and the vault rules are unchanged. The test data is SYNTHETIC: invented rsIDs and generated content.

### 7671f13: q012 matrix cells (`tools/flutter_screen_matrix.mjs`)

- **Nothing loosened.**
  - The only change to an existing structure is `EN_ON_TR_EXCEPTIONS` going from `.map` to `.flatMap` (`:779`). The nine Q010-review entries for `Genetics: synthetic file` stay exactly as they were, and the same nine are added for the two `Q012_IDS` and no other screen.
  - `SYNTHETIC_FILE_TEXT` is set only for the two Q012 IDs (`:718`), with whole-token removal.
  - None of its strings is in `EN_WORDS`, so the removal hides no app word. "SYNTHETIC condition A" does not remove "conditions".
- **New checks.** They are strict:
  - `clinvar_loaded` needs the counts line, 3 of 3 cards, and no card for the second-file row or for the row that matches neither file.
  - `no_stale_clinvar` also fails on the second file's own ClinVar gene, which would catch a silent re-match.
  - `clinvar_note_whole` checks the box inside the window and inside the reading column.
- **Debug pass.** `no_flutter_overflow` and `no_flutter_exceptions` are NOT_TESTED when the debug build does not reach the cell (`:3032`). In `matrix.json` they are PASS in all 12 q012 cells, which supports the report's claim that the debug cells reached the counts.
- **Synthetic data only.** The files are built in memory and handed to `setFiles` as buffers. Nothing is committed.

### d8028f9: scale note "above" / "Yukarıdaki"

- Settings is one `Column` inside `ReadingWidth.builder` (`settings_screen.dart:100`) at every width. There is no two-column or reordered layout.
- "Text size" (`:230`) comes before Language and then Interface scale (`:256`) on narrow, tablet and desktop alike. "Above" is therefore right on every layout.
- No other copy of the old wording remains in the code.
- The test checks the drawn order (title top < note top) and the word. It runs at the default surface only, but the layout does not depend on width.

### bf2e3b4: report

Against `7671f135faff/matrix.json`:

- **Header.** `git_head` 7671f13…, `working_tree_dirty: false`, 96 groups, 574 cells, 574 PASS, 0 FAIL, 0 PASS_WITH_NOT_TESTED.
- **q012 cells.** 12, all PASS.
- **Per-check table.** Every number matches, including touch_targets 396 + 178 not applicable, no_english_on_tr 281, text_scaled_2x 172, and clinvar_* 6 each.
- **Re-run.** `d8028f9bd576/matrix.json` has `git_head` d8028f9…, a clean tree, 36 groups and 60 cells, all PASS, all of them Settings screens.
- **Fabricated PASS.** None found.
- **By eye vs script.** The two are kept in separate rows. Only the off-by-one in finding 2 was wrong.

## Commits from this review

- 1c9fb34: the stream error-path test and the by-eye count correction in Q012_REVIEW.md.
- The commit holding this file.

## Open

1. Finding 1: a truncated ClinVar file, `.gz` or `.txt`, is read in part without a warning. It needs its own FORGE with an EN/TR message and a test.
2. Finding 4: a line-length cap before splitting (low priority).
3. The native ClinVar path is covered by widget tests only. No device or desktop app run was possible here; the report already lists this under "Not reached".
