# Q010: independent review

Scope: `git diff 477d3e0..4dda826` (bfac5d2, 418603c, d26c279, 3ca44f9, a93b51d and the report commit 4dda826), read without relying on `Q010_REVIEW.md`. Fixes made in this review are listed with their commits below. No web build, no matrix run, no screenshot taken (disk); the screenshots already in this folder and in `../a93b51d630ed/` were looked at.

## Verdict

**PASS with follow-ups.** The two app fixes are correct and narrowly scoped, their tests fail on the old code and pass on the new (re-checked here, not taken from the report), and the tool's 4 px tolerance is defensible as written. Open item 1 of the report (TR Genetics in unquoted English) is fixed here with the U046 pattern. One more word-break bug in the same variant row was found and fixed. The remaining points below are minor and described, not fixed.

## Findings

### 1. Scroll-into-view (418603c): correct

- **Genetics `_showLoaded`** runs once per file read (`_use`, both a chosen file and the invented sample), never from `build`, so a rebuild, a search keystroke or a page change does not scroll. It is a post-frame callback; every `await` is followed by a `mounted` check or a `context.mounted` check before the context or controller is used, and `_scroll` is disposed in `dispose`. `Scrollable.ensureVisible` is called with the default zero duration (a jump, no animation), and the `keepVisibleAtStart` / `keepVisibleAtEnd` policies leave the list where it is when the line is already in view. `ReadingWidth.builder` builds one `ListView`, so `_scroll.jumpTo` never meets two positions.
- **Plant chemicals** uses one post-frame `ensureVisible(keepVisibleAtEnd)` inside the existing `if (mounted)`; the line follows the load button the person just tapped, so it is always built and never above the window.
- **Re-checked:** with `genetics_screen.dart` and `phyto_screen.dart` put back to 477d3e0, `q010_genetics_loaded_in_view_test.dart` fails 6 of 8 (Genetics 4/4, Plant chemicals at 2× EN and TR) and passes 8/8 on HEAD, as the report says. The tests assert the Flutter layout rect strictly (top ≥ 56, bottom ≤ 640, no tolerance).
- Minor, not fixed:
  - (a) When neither the line nor the buttons are built, `jumpTo(0)` and then `ensureVisible(buttons)` are two jumps one frame apart, so the page's top shows for one frame. This is a small flash, not a loop. No test reaches that branch: the four Genetics cases do not say which branch they take.
  - (b) Giving the Genetics `ListView` an explicit `controller` means it no longer uses the `PrimaryScrollController`. On iOS, tapping the status bar no longer scrolls this one page to the top. A fix without the controller (finding the `ScrollPosition` from a built child) is larger than a review follow-up.
  - (c) If a file name is so long at 2× that the line is taller than the window, the second `ensureVisible` (`keepVisibleAtEnd`) moves its start out of view. This is unlikely, because names are cut to 120 characters.

### 2. `loaded_line_in_view` 4 px tolerance (3ca44f9, a93b51d): defensible as written

The check reads the browser's semantics box (`boundingBox` of the `flt-semantics` node). That box is Flutter's layout box for the paragraph, including the line height's leading below the last glyphs. Flutter web draws text on a canvas, so the DOM has no glyph boxes to compare against. Comparing against "drawn glyph bounds" would need pixel analysis of the screenshot, which would be a new check, not a tweak. Bounds of the risk:

- A whole line cannot hide in 4 px: the smallest line here is titleSmall at 1× (about 20 px), and 2× is about 41 px.
- At 1×, 4 px past the bottom could clip the lowest 1–2 px of descenders or Turkish cedillas (ş, ç) of the last line while the check passes. The line stays readable, so this is not a "line cut off".
- The app logic itself is held to an exact bound by the widget test (`r.bottom <= 640` on the layout rect). The tool's tolerance only absorbs the browser's semantics geometry, which ran 2.2 px past the window where Flutter aligned the box end to the viewport end.
- Suggested, not done: make the tolerance `min(4, 0.1 × line height)`, or keep 4 px and, when it is used, sample the screenshot's last 4 rows for text-coloured pixels.

### 3. "No call" as `WholeWordText` (d26c279): correct, and the same bug remained in the same row (fixed)

`WholeWordText` sits in a `Flexible`, so its `LayoutBuilder` gets a bounded width. The test checks every word's glyph tops, and it is sound. However, the **rsID** in the same `Row` (an `Expanded` half) was still a plain `Text`. A 12-character rsID (real ids reach that length) broke inside the word at 320 dp and 2× (3 line tops in the test font). **Fixed in 653a704**: the rsID is a `WholeWordText` too. The EN/TR test added to `q010_genetics_no_call_whole_test.dart` fails on the old line (2/2) and passes now. Caveat: the test font is not the browser's. A 9-character id fits in the real font (screenshot), and a 12-character one is about 170 px against the 138 px half, so the real font breaks it too. This was not seen in a browser.

### 4. Tool cells (bfac5d2): no bug found in what was read

- The synthetic files are generated at run time, say SYNTHETIC in their headers and use invented ids, so no real data is involved.
- `englishIn` removes the file's own strings as whole tokens only, in the synthetic cells only.
- `disclose` closes an open disclosure first, so the change it reads is the cell's own (`false → true`).
- The `derived_numbers_shown` judging-word lists are reasonable.
- Not read line by line: the palette-note and Derived navigation helpers. Their verdicts rest on the report's 492-cell run, which was not re-run here.

### 5. Invariants (CLAUDE.md)

- No storage, vault or persistence path is touched.
- No dependency is added and no secret is added.
- Synthetic data only.
- Derived shows numbers "worked out, not measured" without judging words (model output ≠ observed fact, the app never diagnoses).
- Missing ≠ zero is untouched: "no call" stays a word, not a value.

## Fixed in this review

| Commit | What |
|---|---|
| a6d1766 | Report open item 1, done with the U046 pattern. See the details under the table. |
| 653a704 | The rsID in a variant row is a `WholeWordText` (finding 3), with an EN/TR test. |
| (this file's commit) | This review. |

Details of a6d1766:

- **Constants** in `lib/src/l10n/strings.dart`, beside `usdaCsvButton`: `dbsnpSendToPath`, `dbsnpSummaryFormat`, `uniprotReviewed`, `uniprotDownload`, `uniprotFormatTsv`, `uniprotGeneNames`, `uniprotProteinNames`, `uniprotFunction`, `uniprotEntry`, `clinvarSummaryGz` and `clinvarSummaryTxt`. Each one is quoted verbatim in EN and TR.
- **Turkish glosses**: each label is followed by a Turkish gloss, for example `"Send to > File > Format: Summary > Create File" (Gönder > Dosya > Biçim: Özet > Dosya oluştur)`, `"Download" (İndir) düğmesini seç` and `"Gene Names" (gen adları)`.
- **Our own words in Turkish**: "dbSNP özet dosyası yükle", and the dbSNP, UniProt and ClinVar refusals.
- **ClinVar web note**: the note shown on web builds (`clinvarHowWeb`) named `variant_summary.txt(.gz)` unquoted. It is one of the matrix's "summary" hits, missing from the report's list, and it is now quoted too.
- **Tool**: `EN_ON_TR_EXCEPTIONS` gains 9 exact quoted strings for `Genetics: synthetic file` / `tr-TR` only. They are documented next to the USDA entry, and the `no_english_on_tr` description is updated.
- **Not excepted**: the refusal texts, because no cell reaches them. If a cell reaches the dbSNP refusal, `"Format: Summary"` will need its own entry.
- **Checked**: the tool's own `englishIn` (run in Node on the TR strings dumped from the app) returns no hits for every text the page shows with a file loaded. Without the new entries it returns the report's words (to, file, summary).
- **Test**: `test/widget/q010_genetics_outside_labels_test.dart` covers the label/gloss pairs, the tool's list kept in step with the constants, and EN/TR on the loaded page. In TR, once the excepted strings are taken out, no English word remains.

## Checks

At 653a704 (app code identical to this commit):

- `dart format` (307 files, 0 changed)
- `flutter analyze` (no issues)
- `TZ=UTC flutter test`: 1651 passed, 1 skipped, 0 failed. That is the report's 1646 plus 5 new: 3 in `q010_genetics_outside_labels_test.dart` and 2 long-rsID cases.

## Not verified

- No matrix re-run and no browser: the TR Genetics cells were not re-measured in Chromium. That `no_english_on_tr` now passes there is inferred from the tool's function run on the app's strings, not observed.
- The new glosses were not read by a native Turkish speaker, and the outside sites' current labels were not checked live (NCBI and UniProt may have renamed menus since).
- Screen readers, real devices, Firefox and Safari were not tried.
- The jumpTo(0) branch of `_showLoaded` (finding 1a) has no direct test.
- Other English left in TR Genetics outside this item: ClinVar's own labels in quotes without a gloss in `clinvarCapped` ("Benign", "Likely benign"). They are not on the matrix's word list, so they were left as they are.
