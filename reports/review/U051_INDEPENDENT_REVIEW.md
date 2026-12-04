# U051 independent review

Scope: commit `9a189b9` against `bfd842b` (`git diff bfd842b 9a189b9`), with `docs/DESIGN.md` § U051. Linux test host, test font and bundled fonts only. Synthetic strings only.

## Verdict

**APPROVE WITH FOLLOW-UPS.** The floor rule, the tile and button changes, the file-name rule, the theme font fix and the bounded Genetics re-check work as described. One Medium defect was found and fixed: a hyphen was added inside a code. The remaining points are Low and are listed below.

## Findings

| # | Severity | Area | Finding | Status |
|---|---|---|---|---|
| F-1 | Medium | Hyphenation | A letters-only part of a code was hyphenated as if it were a word. `wholeWordLayout` added break points to a code first and then ran `_hyphenate` over the result, split at those break points. `isCodeWord("phytochem.")` is false, so at the floor, 50 px wide, "See phytochem.nal.usda.gov now" was drawn as `phyto-⏎chem.​nal.​…`, with a hyphen that is not in the address. `wholeCodeLayout` did the same to a file name's letters-only part ("Kayittiklerimizden." in a 60 px line) whenever a prose word beside it was also too wide. This broke DESIGN U051 rows 1 and 3 ("a code … is not hyphenated", "never a hyphen that is not in the name"). | Fixed, `86f0922` |
| F-2 | Low | Performance | `fit()` kept looking for a smaller size down to 80 steps, even below the floor. Its caller then raises the result to the floor anyway. | Fixed, `86f0922`: the loop stops below `least` and returns the same result |
| F-3 | Low | Performance | `_lines` measures the rest of a word again for every line it cuts, so the cost is O(n²) in the word's length. One 9 000-letter word with no spaces took about 1.1 s in one layout. A normal paragraph costs about 2× the cost before U051 (300 words: 9 ms against 4 ms) because of the extra line-breaker layout per word (`onLine`). No free prose that a person types goes through `WholeWordText` today. The one user-supplied string, a file name, is a code and is not hyphenated. | Left: no real input reaches it. If notes ever use `WholeWordText`, measure the caret offsets once per word |
| F-4 | Low | Top bar | Above the half-window cap the title has no lower size limit: the loop may shrink it to 0.97⁸⁰ ≈ 0.09×. The screen-reader label stays as written and the page stays usable, and the exception is documented. A very long title in a short landscape window could still become unreadably small. | Left: a product choice. Suggest a lower limit (e.g. the 1× size) with the bar allowed past half the window there |
| F-5 | Low | Hyphenation quality | English breaks follow the consonant-before-vowel rule only: "Rea-ding", "avai-lable". The last-resort letter break gives "stren-gths". "Mithat" would be "Mi-that" (the `th` rule applied to Turkish). The output is readable, and DESIGN already describes the rule as Turkish and English rules only. | Left: as designed |
| F-6 | Low | Older tests | `expectFittingScale` (u042) and the q010 no-call check accept a hyphenated word whose width is ≥ 0.97 of the line, which allows for the line breaker. A word that fits by less than 3 % could be broken unnoticed. `expectReadableWords` has no such slack. | Left: justified by the OpenDyslexic case in DESIGN row 1 |
| F-7 | Info | RTL | The hyphen is added at the logical end of a line. In an RTL script it would show on the left side, and the vowel rule does not apply, so such words break between letters. The app ships EN and TR only. | Left |

## Checked, no defect

- **Older tests not loosened.** I mutated the code and ran the 23 changed test files against each mutation:
  - Breaking a word wider than half the line (it fits): 33 failures. Older tests caught it too: u041, u042, u043, u046, u048, u049.
  - Floor at 0.6 instead of 0.8 in `wholeWordLayout`: 42 failures, including q010, q013, q014, u041, u042, u043, u046, u048 and u049.
  - Drawing at the floor with hyphens where shrinking to ≥ 0.8 suffices: 10 failures (u041, u042, u043, u048, u049, u051).
  - Screen-reader label = the drawn text (`WholeWordText`): 4 failures, all in u051 tests. The older tests never read semantics and still don't.
  - The same for the status chip and the top bar: 4 failures, all in u051 tests.

  A first mutation that only changed the `onLine` check was a no-op: `_lines` keeps a fitting word whole anyway. No check was dropped. `asWritten` and `findWritten` remove only the added `-\n` and U+200B.
- **Turkish letters.** İ, I, ı, ş, ğ, ç, ö and ü are handled correctly. Dart lowercases "İ" to a single "i", so it counts as a vowel: "İs-tan-bul", "Öğ-ret-men", "Çİ-ÇEK-LER". These are kept as a regression test.
- **Numbers, dates and units.** A 20-digit number, `2026-12-04T10:00`, `72.4 kg` and `mmol/L` get no hyphen. They are codes: break points only, or whole.
- **Copied text and semantics.** No `SelectableText` or `SelectionArea` wraps a `WholeWordText`. The semantics label is the text as written (`WholeWordText`, status chip, top bar). `WholeLabelField`'s visible label is under `ExcludeSemantics`.
- **1× identity.** When the longest word fits, `fit >= own` returns the person's own `TextScaler` and the text unchanged. Intended pixel changes: titles in a chosen font (theme fix), and a word the line breaker would have broken (OpenDyslexic).
- **Layout.** `LayoutBuilder` depends only on its constraints, and the top bar is measured in `WrappingTitleBar.of` before build: no layout cycle. The Genetics `_showLoaded` re-check is limited to 3 frames, and each runs only while the line is out of the window.
- **Empty and blank strings** return the person's own size and the text unchanged.
- **Matrix icon cap.** The screenshots use `deviceScaleFactor: 1`. The recorded `iconEnd` values are 18, 19 and 37 px, so 44 px is above the largest one seen. Not run (no receipt), as DESIGN says.
- **CLAUDE.md invariants.** No storage, vault or dependency change; no secrets. File names in tests are SYNTHETIC. The break points in a file name are for display only, and the provenance keeps the plain name.

## Fixed

- `86f0922`: `whole_words.dart` handles codes and prose words one word at a time (`_eachWord`), so a code only ever gets break points. `fit(least:)` stops the size search below the floor. New `test/widget/u051_review_test.dart` (4 tests): Turkish capitals, a site address in prose, a file name beside a hyphenated word, and the floor search result. The two code tests failed before the fix.

## Test counts

| Run | Result |
|---|---|
| `dart format --set-exit-if-changed .` | 0 changed |
| `flutter analyze` | No issues found |
| `TZ=UTC flutter test` at `9a189b9` | 2061 passed, 1 skipped |
| `TZ=UTC flutter test` at `86f0922` | 2065 passed, 1 skipped |

Not verified: real devices, web and release builds, a real screen reader, the screen matrix.
