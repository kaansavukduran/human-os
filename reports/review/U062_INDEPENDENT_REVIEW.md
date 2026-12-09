# U062 independent review: everyday screens UI pass

Reviewed: 7e794e6..14034ee (4 commits: theme targets, Settings grouping and words, older tests, audit report). Reviewer fixes follow as "U062 review:" commits.

## Verdict
PASS with fixes. The theme change does what it says on every desktop platform and the desktop browser, nothing overflows, the new Settings section is a proper heading with its two switches, and invariants and storage are untouched. Three things were wrong or left inconsistent and are fixed here: the audit's claim about Compact spacing, the "memory only" wording left elsewhere after the gate button changed, and two of the six left defects (D13, D14) that were cheap and safe.

## Checks, with evidence
| Check | Result | Evidence |
|---|---|---|
| 48 px targets on Linux, Windows, macOS | Holds | `u062` D1 test passes; with `materialTapTargetSize: padded` removed it fails on all three variants (run by the reviewer) |
| Desktop browser | Holds | Development web build at 14034ee in headless Chromium, Flutter semantics on: no button, checkbox or switch under 48 px on Today or Settings at 360x800 (EN, TR) or 1440x900, except the extended rail items (44, D13) and nodes cut by the viewport edge. No console error, no overflow message |
| Compact spacing "still tightens them" (audit, D1) | **Not true** | Material 3 gives `IconButton` and `Checkbox` `VisualDensity.standard` by default, whatever the theme says (Flutter's own M3 defaults). Measured: Back button and tile checkbox 48x48 with Compact on Linux. This is the better result for a 48 px rule, but the report was wrong; it is corrected and pinned by a test |
| Overflow after the theme change | None | Scratch sweep (not committed) on Linux: Today and Settings scrolled top to bottom at 360x800 and 1440x900, 1x and 2x text, EN and TR, comfortable and compact (16 runs): no exception. On Android and iOS `padded` was already Flutter's default, so the existing small-screen overflow tests already covered this layout; the change makes desktop match it. Number pad keys are fixed 64x48 boxes; the wide rail is scrollable |
| "Not now: use it without saving anything" | True in every flavour | Only staging, production and portable builds show the gate (development builds have no vault). The button opens `inMemoryRepository()` with no `DataFiles`, no sealed preferences and no backup maker (`bootstrap.dart`); the appearance store is memory only outside development (`appearance_store_io.dart`, web always memory); the vault is not opened, locked or written (`takesLock: false`). With no `DataFiles`, Your data and the summary's "Save a copy" offer nothing to write. Same on every step that offers it: create, unlock, key lost, unreadable |
| Wording consistency | **Was inconsistent**, fixed | After the button changed, the notice shown right after it still said "You chose to keep this session in memory only", About said "you chose memory only", and the unreadable-file text told the reader to "keep this session in memory only" (a button that no longer exists by that name). All four, EN and TR, now use the button's words |
| Turkish | Natural | "Hareket ve Aion", "hiçbir şey kaydetmeden kullan", "Muayene ve hesaplamalar için", "kaynak kodu sürümü", "eksiksiz ve değişmemiş mi" read naturally; no jargon left in the changed strings |
| Settings "Motion and Aion" | Good | One heading (`header: true`, own node), two switches under it, no heading on a heading; focus and reading order follow the column (Font, its spacing switch, then the new heading, Less motion, Show Aion). Screenshot at 360 TR confirms |
| New and changed tests | Assert behaviour | D1 test fails without the fix (shown above); D2 checks heading semantics and vertical order; D3 checks the subtitle inside the switch. The old tests only follow new strings; no assertion was dropped |
| Invariants, storage, dependencies | Untouched | The diff changes labels, one Settings grouping and the theme's target size only; no repository, vault, record or dependency file touched |

## Fixed in this review
1. Wording: "memory only" replaced in the session notices (normal and locked vault kept), the About storage line and the unreadable-file body, EN and TR (`strings.dart`, `capabilities.dart`); `f001_contract_test.dart` follows; a new test checks all three texts in both languages.
2. D13: extended rail items 44 → 48 high (2 px destination padding, extended rail only; Material offsets the indicator by it); Interface scale slider in a 48 px box, so its whole height takes touches and the track stays centred. Test: rail labels 48 apart, slider 48 high.
3. D14: the 12-character rule is now the first passphrase field's help text, under the field it is about and inside its semantics node (read with it), as Change passphrase already does. Test checks its position and that its node is a child of the field's node.
4. Compact claim: test pins that Compact keeps icon buttons and checkboxes at 48x48 on desktop; the audit's D1 line is corrected.

## Left, and the reasons
- D9 (TR bottom bar wrap), D10 (discovery counter), D12 (Measurements as a plain section): agree; owner decisions or layout changes.
- D11 (restore preview "checksum" lines): agree it needs its own pass with the screen matrix; the help text and preview now use different words for the same check until then.
- Automatic fallbacks (unreadable or newer data) still say "New entries are kept in memory only". Not tied to the button; same jargon as D5, worth the D11 wording pass.
- The vault gate's unlock step was not screenshotted by the author or the reviewer (no vault on web); its strings and code were read.

## Tests
`dart format` clean, `flutter analyze`: no issues. Full `flutter test`: 2923 passed, 1 skipped, 0 failed. Author's count was 2919 passed, 1 skipped; the review adds 4 tests. `run_gate.py` not run (Forge close).
