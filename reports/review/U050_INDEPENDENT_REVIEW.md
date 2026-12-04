# U050 independent review

Reviewed: commit `70f02d3` (parent `ddc53f9`), against `docs/DESIGN.md` "U050". The implementer's description was checked against the code, not taken as given.
Review fixes: see the commit that adds this report (same branch).

**Verdict: APPROVE WITH FOLLOW-UPS.** Two Medium findings were fixed here with EN and TR tests that fail on `70f02d3`. Nothing High is open.

## What was run (Linux test host, TZ=UTC)

- `dart format --set-exit-if-changed lib test`: clean.
- `flutter analyze`: no issues.
- Full `TZ=UTC flutter test`. On `70f02d3` plus the first review fixes, the run found 9 failures, all from the stricter code check this review added (see R-2b). They were fixed, the affected files were run again (108 passed), and then the whole suite was run again: see "Final run" at the end.
- No web build or any other build. `build/` and `.dart_tool/flutter_build` were deleted afterwards.

Temporary checks run during the review and then deleted, not committed:

- **Icon theme probe.** `buildHumanOsTheme(iconGrowth: 1 / 2)` with an AppBar action, a bare `IconButton`, a `PopupMenuButton`, a `TextField` prefix icon, an `ExpansionTile`, a `Chip` avatar and a `NavigationBar`. At 2×: the top bar stays 24, the field icon slot, chip (18) and navigation bar (24) stay fixed, **a bare `IconButton` grows to 48** (R-1), `PopupMenuButton` grows to 48 (not used in the app), `ExpansionTile`'s arrow grows to 48 (it sits beside its title, so that is intended).
- **gzip fuzz** (`gunzipStream`): a 3-member file with an empty member, cut at every byte position with chunks of 1, 2, 3, 5, 64 and 4096 bytes: every cut inside a member was `GzipIncompleteError`, every cut at a member boundary decoded. 200 rounds of random 2-member files with one trailer byte (CRC or ISIZE, first or last member) changed, one in three to `1f`, with chunks of 1, 7 and 4096: every one was a `FormatException`, never "incomplete".
- **`_showLoaded` reproduction** (R-4): far down in Genetics (320x640, 2×) after a font change, a text-size change or a window-width change, then a new DNA file; and the q013 scene (DNA + whole and cut ClinVar, far down at the kept line) with every font, EN and TR. The original q013 `jumpTo(0)` reproduced "A RenderViewport exceeded its maximum number of layout cycles" (TR, dyslexic font). The file-read path never did.

Reverts (each restored afterwards):

| Reverted | Result |
|---|---|
| R-1 fix (icon button theme) off | `u050_review_icon_buttons_test.dart`: the theme case and EN and TR at 2× fail (48 instead of 24); 1× passes, as it should |
| `whole_words.dart` back to `70f02d3` | `u050_review_code_floor_test.dart`: all 8 fail (72.4 / 72,4 / a date split across lines; the semantics label holds U+200B) |

## Findings

| # | Severity | Where | Finding | Status |
|---|---|---|---|---|
| R-1 | Medium | `human_health_os/lib/src/presentation/theme/human_os_theme.dart:349-355` (after the fix) | DESIGN U050 says icon buttons stay fixed. They did not. In Material 3, `IconButton.themeStyleOf` takes `IconTheme.of(context).size` when it is not 24, so the grown default icon size (`iconTheme.size = 24 × growth`) made every icon button outside the top bar 48 dp at 2×: Settings' order arrows, the measurement sheet's trend and "about" buttons, and anything else outside an `AppBar` (the top bar sets its own icon theme, and fields and the snack bar close icon set their own size). | **Fixed.** When icons grow, the theme sets `iconButtonTheme: IconButton.styleFrom(iconSize: 24)`; at 1× it is `null` as before. Test: `test/widget/u050_review_icon_buttons_test.dart` (theme case, then the real app, Settings' order arrows, EN and TR, 320x640, 1× and 2×). |
| R-2 | Medium | `human_health_os/lib/src/presentation/widgets/whole_words.dart:98-110,126-158` (after the fix) | Once one code was too wide at the 0.8 floor, **every** code in the text got break points, so the greedy line breaker could split a short code that fits on the next line: `72.` / `4`, `72,` / `4`, `2025-` / `11-30`, and in the real app `Code: body.weight` broke inside `body.weight` when the NBSP-joined `body.weight ·` was too wide. This is the Q011 bug coming back. | **Fixed.** Only a code wider than the line gets break points; inside it, it breaks first at its no-break spaces and after `,` `;`, and only a part that is still too wide breaks inside. Every other code (or part) is held whole: it keeps its word joiners, and a `-` or `/` gets one (the example's `mg/dL` broke at its slash under the line breaker's own rules). Tests: `u050_review_code_floor_test.dart` (EN/TR, every width from 170 to 340 dp); `expectCodeShown` in `u050_code_floor_test.dart` now also fails when a code breaks although it fits a line (R-2b). |
| R-2b | Low (tests) | `human_health_os/test/widget/u050_code_floor_test.dart:97-111`, `q011_import_whole_words_test.dart:98-115` | The relaxed tests (q011, q010, i002 ×2, u046, i001) still guard the original bugs at 1× (no break before the floor) but allowed a break inside any code at the floor, so they could not see R-2. | **Tightened.** `expectCodeShown` requires the broken code to be wider than its line. q011's "the `·` stays with the code" check now applies unless code and `·` together are wider than the line. i001's search that ignores break marks is a test helper only; nothing in the app searches drawn text, and no drawn code text is selectable or copyable. |
| R-3 | Low | `human_health_os/lib/src/presentation/widgets/whole_words.dart:283` | The break marks (U+200B) were part of the semantics label of a broken code (rsID row, kind line, example, ISO bullet; the derived IDs already had their own label). Screen readers usually skip U+200B, but a reader's text, braille or web DOM could show it. | **Fixed.** When the drawn text differs, `Text.semanticsLabel` is the text as given (the same label as before U050). Test: `u050_review_code_floor_test.dart` (EN/TR). |
| R-4 | Low (open risk from U050) | `human_health_os/lib/src/features/genetics/genetics_screen.dart:120-162` | `_showLoaded` / `_revealLoadedNow` move far up after a new file. The failure mode is real: a single `jumpTo(0)` far down, after rows were laid out in another font, makes `RenderSliverList` correct one row per layout pass and can exceed the viewport's debug-only cycle limit (reproduced here for the q013 test's own jump). The file-read path did **not** reproduce it in any of 22 scenes (4 fonts × EN/TR × q013 scene, plus font, text-size and width changes far down). Its moves land on the head's line (not 0) in the frame before the new list. | **Not reproduced; no app change.** Guard test added: `u050_review_show_loaded_test.dart` (EN/TR, every font, a file read far down after each font change: no layout error, the page moves up). The q013 test's step-wise scroll is a sound test-side workaround for a test-only jump. |
| R-5 | Info | `gzip_stream_io.dart:38-48` | R-3 of U049 is classified right: a length or CRC failure on the file's own kept-back bytes is now a `FormatException`; a cut that ends in `1f` or `1f 8b` (inside data, inside a trailer, or as the next member's start) still reads "incomplete", because the prefix of a valid file can never fail the decoder on its own bytes, and only the added end member can fail. Multi-member files decode. The U049 fuzz properties held in the full suite and in the fuzz above. | Correct. |
| R-6 | Info | `text_icon.dart`, theme, `human_os_app.dart:306-314` | 1× is unchanged: `iconGrowth` is clamped to 1 for any scale ≤ 1, so `grows` is false and every new theme field is `null` (as before); `TextIcon` draws `size × 1` with `applyTextScaling: false`, which was the default. The one visible change below 2×: the chip tick no longer shrinks below 18 dp at text sizes under 1×, and stops at 36 dp above 2× (it grew without limit before). That follows the design. `PopupMenuButton` would also grow (`iconSize: iconTheme.size`); the app has none. | Acceptable; noted for whoever adds a popup menu. |
| R-7 | Info | `whole_words.dart` `isCodeWord` | Words such as `and/or`, `e.g.` and `T.C.` count as codes. They only break when they alone are wider than the line, which they never are at the floor; prose words are never broken. | Acceptable. |

## Answers to the review questions

1. **Icons.** Icons beside text scale with the text up to 2× (theme default size, button icons, `TextIcon`), and stop at 2× at 3× text. 1× is pixel-identical (R-6). No overflow at 320 dp at 2× or 3× in the suite or the U050 tests (Today tool row, Genetics button, import row, Settings order rows). Keeping icon buttons, navigation, field icons and back/close fixed is sound (fixed-size targets and chrome). It was not what the code did for icon buttons until R-1. The theme override is otherwise safe: AppBar, NavigationBar/Rail, InputDecorator, Chip, SnackBar and IconButton (after R-1) all set their own size. `ListTile` and `ExpansionTile` icons grow as intended.
2. **Code floor.** The text is never drawn below 0.8 for a code; only a prose word wider than the line at the floor can draw it smaller (U042). Prose words never break. After R-2, a code breaks only when it is wider than the line. Screen readers get the text as given (R-3). Search and copy use clean data (nothing searches or copies drawn text). The relaxed tests now guard both the original Q011/Q010 bug and R-2.
3. **R-3.** See R-5: right for length mismatch, CRC mismatch, true cut, cut inside the held `1f 8b`, and multi-member files. No regression in the U049 properties.
4. **Open risk.** See R-4: not reproduced through `_showLoaded`. A guard test was added.

## Still open

- R-4 stays a theoretical risk for any future code that jumps far up in a lazy list right after a font, text-size or width change. `ensureVisible` on the always-built head, as here, avoided it in every scene tried.
- Not verified: real devices, a real screen reader with broken codes, web and release builds (not built).

## Final run

With every review fix: `dart format --set-exit-if-changed lib test` clean, `flutter analyze` no issues, full `TZ=UTC flutter test` **2016 passed, 1 skipped, 0 failed**. Linux test host only.
