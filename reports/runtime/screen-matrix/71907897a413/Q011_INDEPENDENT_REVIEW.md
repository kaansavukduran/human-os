# Q011 independent review

Scope: `git diff 947d48b..0df6043` (9f08c2d, 047b5b4, 7190789, 0df6043). I read the code and the tool myself and did not rely on `Q011_REVIEW.md`. No web or Linux build was made (disk), so the screen matrix was **not** re-run.

## Verdict: APPROVE WITH FOLLOW-UPS

The whole-word fix is correct and costs nothing in the preview's lazy list. The tool's exceptions are exact strings, each tied to one screen and to `tr-TR`. The 2× change cannot turn a missing measurement into a PASS. Three gaps were found and fixed here (F-1, F-2, F-3). Three small items are left as follow-ups.

## 1. The tool's exceptions (`no_english_on_tr`)

- **They are exact and narrow.** Each Q011 entry is `{screen, locale: 'tr-TR', text}`. The text is generated from `IMPORT_KINDS`: `Kod: <code>` and `Bu ad da olur: <English name>` on `Import: guide` and `Import: cancel` only, plus `glucose.capillary;`. The synthetic file name is excepted on preview, summary and Timeline. `englishIn` removes only these substrings. No wildcard, regex or token rule was added.
- **I checked `englishIn` with node** on hand-made labels, using the tool's own code:
  - An English kind title in front of the excepted line still FAILs ("Body weight\nKod: body.weight…" → `body, weight`).
  - English after an excepted string still FAILs ("Bu ad da olur: Body weight (as your meter shows it)" → `your`).
  - The file name alone is removed, and "Show more" after it still FAILs.
  - A `Kod: …` string on the summary screen is not excepted.
- **The exceptions are justified.** Codes and English names are the words a file may use (D-057), shown as data after a Turkish label. The file name is user data.
- **Residual risks, low:**
  - The match is a substring without a right boundary, so `Kod: body.weight_extra` would pass. Its residue has no listed word.
  - About half the entries remove no listed English word, so they currently do nothing: the codes `vital.blood_pressure`, `vital.resting_heart_rate`, `vital.oxygen_saturation`, `vital.respiratory_rate` and `glucose.capillary`; the names "Height", "Blood pressure" and similar; and `glucose.capillary;`. They are harmless and were left in place.
  - `Kod: body.weight · Unit: kg` (an untranslated "Unit") would pass. That is the fixed `EN_WORDS` list ("unit" is not in it), not an exception.
- **One exception hid app behaviour.** `"Body weight"` on `Import: preview` covered the preview quoting the file's English kind on a TR page (finding F-1). It applies to the future-date line as well as the date-only line; `Q011_REVIEW.md` names only the date-only line. F-1 fixes the app, and the exception is removed.
- **The 2× measurement.** `probeLines` cells (guide, Cancel) skip the re-measure on the target. A null measurement gives `NOT_TESTED`, never PASS (`ratio == null`). One weakness: the Cancel cell reused `imp.columnsLines` from the guide cell when its own steps failed before `measureColumns()`. A failed Cancel could then report the guide's ratio (F-3, fixed). The Cancel notice's own text size is not checked at 2×. The guide's columns paragraph stands in for it, and that substitute is declared in the tool.

## 2. The whole-word fix (047b5b4)

- **Correctness.**
  - The no-break space after the code keeps the "·" with it.
  - A word joiner after the slash in a unit keeps "breaths/min" whole.
  - The example gets a zero-width space after each separator. `','` is used in EN and `';'` in TR, so TR's decimal comma "72,4" is not split.
  - `wholeWordScaler` counts U+200B as a gap. No other app text holds U+200B (grep); genetics' annotation pack strips it.
  - `'${value} ${unit}'.trim()`: Dart's `trim` removes U+00A0, so an empty unit or an empty value leaves no stray space. `importShownText` does not alter U+00A0 (`_hiddenMarks` stops at U+009F).
- **Minimum scale.** There is no explicit floor. The shrink is set by width over the widest word, so it does not depend on the person's text size. I measured it with real glyphs: a bundled font registered for the test, at 320 dp.

  | Font | 2× | 3× |
  |---|---|---|
  | Atkinson Hyperlegible Next | 1.72 (×0.86 of body) | 1.73 (×0.58) |
  | OpenDyslexic (widest) | 1.05 (×0.52 of body) | 1.04 (×0.35) |

  At 1× nothing shrinks, in any font. The code lines therefore never draw below the default size at 320 dp. With OpenDyslexic, though, someone who chose 2× or 3× reads the longest codes at about the default size (follow-up FU-1).
- **Accessibility label.** The full text is kept. The kind line's merged label and the example's label are the guide's words, with joiners aside and a no-break space read as a space (new test). Screen readers ignore U+2060 and U+200B. U+2060 was already in dates (U045).
- **Leaks.** None of these texts is selectable: the screen has no `SelectionArea` or `SelectableText`, so the marks cannot be copied into a file. Nothing compares `fileImportKindDetails`, `importExampleShown` or `fileImportLimitRule` with parser input. The parser's test still reads the raw example.
- **Performance.** Preview rows use a plain `Text`. The fix adds only a no-break space to a string per row, built lazily by `SliverList.builder`. `WholeWordText` (a `TextPainter` per word) runs only on the guide's 11 texts, not in the list. The I001 10,000-line test still passes.

## 3. The open small notes

| Note | Done | Why |
|---|---|---|
| TR rows show the file's English kind name | **Fixed (F-1)** | The parser now looks the kind up before the date checks. A line skipped for its date (no time, future, malformed) names its kind in the page's language. The skip reason and its order are unchanged, and an unknown kind is still quoted as written. Tested in EN and TR. |
| A file name breaks at its hyphen | Not fixed (FU-2) | Joining it (`unbrokenId`) changes the exact text the matrix finds in 3 cells, plus the TR exception for the file name. The tool cannot be re-run here (no web build), and a tool change I cannot run is worse than the note. A name longer than the line still has to break, and a hyphen is a legitimate break point. |
| At 2×, buttons and icons draw smaller than body text | Not fixed (FU-3) | Button labels use `labelLarge` (14) against body 16, so they scale by the same factor. Icons do not scale in Flutter unless `applyTextScaling` is set. Doing that only on this page would break consistency with the rest of the app. It is an app-wide theme decision (`IconThemeData.applyTextScaling`) with layout effects on every page. |

## 4. Test quality (mutations, each restored, `cmp`-checked)

| Mutation | Q011 test | After review |
|---|---|---|
| M1 kind line `WholeWordText` → `Text` | caught | caught |
| M3 U+200B removed from `wholeWordScaler`'s split | **survived** | caught (new size test) |
| M4 example without U+200B (only `unbrokenId`) | **survived** | caught (new size test) |
| M6 example `WholeWordText` → `Text` | caught | caught |
| M7 no-break space before "·" removed | caught | caught |
| M8 slash joiner removed | caught (string, not layout) | caught |
| M9 "2 MB" with a plain space | caught (string, not layout) | caught |
| M10 value and unit with a plain space | caught (string, not layout) | caught |
| M11 parser order reverted (F-1) | (n/a) | caught |

- **Why M3 and M4 survived.** Without the break opportunity, the example shrinks until a whole file line fits. Every word stays whole, so the Q011 test passed while the example was drawn far smaller.
- **Why that was invisible in tests.** The test font draws every glyph one em wide, so no size measured in it means anything. The new test registers a bundled font for the measurement.
- **String-level catches.** M8–M10 are caught because the test searches for the joined string. It does not check where the line breaks, which is a weaker test than the report implies.

## Fixes in this review

- **F-1 (app).** `lib/src/application/heartbeat_import.dart`: `_readRow` looks up the kind first, so a line skipped for its date shows the kind in the page's language.
- **F-2 (tests).** New `test/widget/q011_review_import_test.dart`, EN and TR, 320x640. It checks four things:
  - The example keeps 2× and wraps between parts (real glyphs).
  - Each example part stays on one line at 1×, 2× and 3× (real glyphs).
  - The screen-reader label is the whole guide text.
  - A date-skipped line names its kind here, and an unknown kind stays quoted.
- **F-3 (tool).** `tools/flutter_screen_matrix.mjs`:
  - The Cancel cell clears `imp.columnsLines` before its steps.
  - The now-dead `"Body weight"` preview exception is removed.
  - The `no_english_on_tr` legend now lists the Q011 exceptions, which it had omitted.
  - `node --check` passes. Not run in a browser.

Commit: `d152bc4` (fixes and tests); this report is in the commit after it.

## Checks (after the fixes)

- `dart format --set-exit-if-changed lib test`: 322 files, 0 changed.
- `flutter analyze`: no issues.
- `TZ=UTC flutter test`: 1790 passed, 1 skipped, 0 failed (1778 at 0df6043, as `Q011_REVIEW.md` reports, plus the 12 new review tests).

## Follow-ups

- **FU-1.** In wide reading fonts at 320 dp, a long code is drawn at about the default size even at 2× or 3×. Options: a break opportunity after the code's "." (it reads as a code boundary), or a floor at the person's own size with a break allowed beyond it. Owner or design call (U042 says never break inside a word).
- **FU-2.** Keep a file name whole at its hyphens (`unbrokenId`) together with the matrix's exact matches and the file-name exception, in one run of the tool.
- **FU-3.** An app-wide decision on icons growing with text (`applyTextScaling`).

## Not verified

- **The screen matrix was not re-run** (no web build allowed here). The F-1 change, the removed exception and the Cancel reset are unexercised in Chromium. The next matrix run must show `no_english_on_tr` PASS on the TR preview cells without the `"Body weight"` exception.
- **Screenshots and the by-eye verdicts** in `Q011_REVIEW.md` were not re-checked.
- **"Fails 12 of 12 on the old code"** in `Q011_REVIEW.md` was not reproduced on 947d48b. I checked by mutation instead.
- **Real screen readers** (TalkBack, VoiceOver, NVDA) were not used. Labels were read from the semantics tree only.
- **Real devices, other browsers, native desktop builds, and the encrypted vault** were not used.
- **Fonts.** Glyph-width numbers come from bundled fonts registered under the default family in tests. They are not Chromium's or the platform's default font.
