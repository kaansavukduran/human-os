# Q015 independent review

Scope: commits `f6196a6..1dcf1b4` (`git diff f6196a6 1dcf1b4 -- . ':!reports'`): `68df128`, `aa56bcc`, `1313486`, `3b66299`, `6b9616e`, `786fc8b`, plus the reports `reports/runtime/screen-matrix/f6196a6925a9/Q015_REVIEW.md` and `Q015_FU1_RERUN.md` and the "Q015" section of `docs/DESIGN.md`. Linux test host, the test font and the bundled fonts, and Chromium (`/opt/pw-browsers/chromium`) for `flutter test --platform chrome`. Only synthetic strings and file names were used.

## Verdict

**APPROVE WITH FOLLOW-UPS.** The two web fixes, the English "y" rule, the two-size file-name line and the import page's scroll view per step work as described. No app defect was found. One Medium test gap was found and fixed: the FU-1 tests did not notice a file name drawn smaller than it needs to be. A loose guard on the "weaker check" lines was tightened, and stale test comments were corrected. The remaining points are Low or Info, listed below.

## Findings

| # | Severity | Area | Finding | Status |
|---|---|---|---|---|
| F-1 | Medium | Tests (FU-1) | `q015_file_name_sizes_test.dart` checked that the name is at 0.8 or more and not larger than the words, but not that it is no smaller than it has to be. Mutation probes passed all 16 tests: (a) every name always at the 0.8 floor, and (b) every name 5 % smaller than needed. So the reason the line exists (the name as large as the line allows) was not guarded. | Fixed, `08a9a81`: a name smaller than the words must not fit whole on the line (less the quotes or colon glued to it) at 2 % more than its size. Both mutations now fail |
| F-2 | Low | Tests (FU-1) | The weaker check, prose only ≥ the floor, is used when a prose word is wider than the line at the person's size. The `tearDownAll` guard allowed up to one line in ten (15 of 152). Measured: 150 of 152 strict. The 2 weak lines are both TR Genetics at 2× in the test font ("dosyasından", 353.6 px on a 288 px line), so they are justified. | Fixed, `08a9a81`: at most 2 lines may take the weaker check |
| F-3 | Low | Tests (docs) | The header comments of `q015_import_summary_top_test.dart` still described the superseded tries ("It now looks again on the next frames", "it is now brought into view"). | Fixed, `08a9a81` |
| F-4 | Low | Two-size line | `_fileNameParts` (like the older `fileNameWords`) treats any prose word that equals one space-separated part of the name as part of the name. A name such as `ve x.csv` would draw the TR word "ve" in "“İçe aktarıldı” ve “…”" at the name's size. Names are passed with no-break spaces (`unbrokenFileName`), so the name itself is always one piece. Only the coincidence of a prose word equal to a name part is affected, and the effect is cosmetic (≥ 0.8). | Left: rare and cosmetic; the same rule existed before Q015 |
| F-5 | Low | Hyphenation | "A 'y' after a consonant counts as the vowel before a break, never as the vowel after one" is documented, but the "never after" half is not guarded. A mutation that also lets a consonant + "y" start a syllable passed `q015_y_syllable_test` and `u051_word_floor_test`. The current code is correct. | Left: guard only if more English rules are added |
| F-6 | Info | Web fix 1 | The new `if (text.length < 2) continue;` in `_Measure.onLine` is behaviour-neutral in every test (a mutation that removes it passed on the VM and in Chromium). It is still correct, because one character cannot break, and it avoids asking for offset 3 past a one-letter part. | Left |
| F-7 | Info | Import page | When a step changes, the focused button (Add, Cancel) leaves the tree with its old scroll view, so keyboard focus returns to the route scope. This is the same as before Q015, where the step's children were replaced too. The notice and the summary are live regions and are announced. | Left: not a regression; a later change could move focus to the notice or summary |
| F-8 | Info | Semantics | The screen-reader label of a file-name line is the caller's text, which may contain the word joiners (U+2060) of `unbrokenFileName`. This has been so since U051 and Q015 does not change it. Real screen readers were not available. | Left |

## Checked, no defect

1. **Mixed-size line.**
   - *Baseline*: probe on "From the file “SYNTHETIC_…_version12.csv”" at 2× in a 288 px line. Every glyph on each line shares one baseline (22.0, 50.0, 80.0 px). The paragraph aligns runs of two sizes on the alphabetic baseline.
   - *Line height*: a line that holds only the smaller name is shorter (26 px against 32 px). This is expected and inside the matrix's `text_scaled_2x` (run D ×1.74–×1.95).
   - *Sizes*: the name span's `fontSize` is `size × nameScale` under the paragraph's linear scaler, so it draws at `size × nameFactor`. The measuring and drawing paths use the same merged style.
   - *Wrapping*: when the name needs no smaller size, the one-size path is used. On one line the text is left unchanged; on more lines the name is held together with word joiners, and `_breakable` strips them again where it must break.
   - *Semantics*: `Text.rich(semanticsLabel: data)`. A mutation that removed it failed 14 tests.
   - *Copying*: no `SelectableText` or `SelectionArea` wraps a `WholeWordText`.
2. **Import page.**
   - *Scroll view*: one view per step through `KeyedSubtree(ValueKey(_view))`. `_view` changes only through `_toStep` (reading, preview, guide after Cancel or a refused file, done).
   - *Position kept*: saving, a failed save (stays on its preview), the filter chips and appearance changes keep the person's position.
   - *`primary: false`*: the same as before, because the old view had its own controller and was not primary either.
   - *Back navigation*: no `PopScope`, so the route pops as before.
   - *Order*: a fresh guide still starts with the introduction. A guide with a notice puts the notice first, then "Choose a file", then the introduction.
   - *Mutations*: one shared scroll view failed `q015_import_summary_top_test` (5 failures). Introduction before the notice failed the 2× Cancel tests.
3. **Tests not loosened.**
   - *Helpers*: `expectCodeShown` now reads the code's own size, which is needed for two sizes and is no weaker. `findWritten` ignores U+2060 only.
   - *u042*: the first-run test scrolls only when the title is not built. The fault is real (5 December, day of the year % 6 == 2) and the checks are unchanged.
   - *Mutation probes*, each killed:
     - prose at the floor;
     - glued room ignored (killed by u051 too);
     - no word joiners in the one-size multi-line path;
     - the name not held together in the mixed path;
     - "y" rule removed;
     - the two import mutations above;
     - after F-1, the two "name too small" mutations.
4. **Web fixes, VM vs browser.**
   - *Chromium*: reverting fix 1 (offset 2) fails the TR "a word on a line of its own" test, and reverting fix 2 (`toLowerCase`) fails the TR capital-word test.
   - *VM*: both reverts pass on the VM, as the report says.
   - *Turkish casing*: `_isVowel` no longer lowercases. `_capitalVowels` holds both İ and I, and ı and i are in `_vowels`. The remaining `toLowerCase` in `_breakPoints` (the `ch/sh/th…` check) compares with ASCII letters only, and "İ" lowercased to two code units there simply does not match.
   - *"y" rule*: a Turkish "y" after a consonant does not occur in native words, so Turkish breaks are unchanged.
5. **1× pixel identity.**
   - *Probe*: `fileNameLayout` against the pre-Q015 `wholeCodeLayout(isCode: fileNameWords)` at 1×, for every font × EN/TR × 5 names × 5 lines × widths 248/288/600. 486 of 600 are identical, scaler and text.
   - *The 114 that differ*: all are the intended two-size case, a name that does not fit whole at 1× (the test font, OpenDyslexic, one Lexend name at 248 px). There the words now stay at 1× and only the name is smaller.
   - *One-size path*: no case differs (the names already held their joiners).
   - *Matrix*: the 1× heights per line in the matrix are unchanged (25.4, 21.2, 16.9 px).
6. **CLAUDE.md invariants.** No change to storage, vault, records, provenance, strings or dependencies (no `pubspec` change). No secrets or model IDs. Every file name is SYNTHETIC. The matrix JSON names only scratchpad build paths.

## Fixes

- `08a9a81`: test-only changes in `human_health_os/test/widget/q015_file_name_sizes_test.dart` (F-1, F-2) and `human_health_os/test/widget/q015_import_summary_top_test.dart` (F-3). No app code changed.

## Commands and counts

In `human_health_os` (Flutter from `/opt/toolchains/flutter/bin`):

| Run | At `1dcf1b4` | At `08a9a81` |
|---|---|---|
| `dart format --set-exit-if-changed .` | 385 files, 0 changed | 385 files, 0 changed |
| `flutter analyze` | No issues | No issues |
| `TZ=UTC flutter test` | 2097 passed, 1 skipped | 2097 passed, 1 skipped |
| `flutter test --platform chrome` (`q015_web_words`, `q015_y_syllable`) | 6 passed | 6 passed |

## Not reached

- A Chromium run that also included `u051_word_floor_test.dart` hit the 30-minute background limit and was stopped. The two Q015 web files were then run alone (6 passed). U051's own tests were run on the VM only.

- Real devices, Firefox and Safari, and screen readers (TalkBack, VoiceOver, NVDA) were not available. The two sizes and their label were read in widget tests only.
- The screen matrix was not re-run. The reviewer's fixes change tests only.
