# U048 independent review: new navigator per lock, prefs adoption, ClinVar clear

Scope: `git diff fe4b3af..f957fd7` (commits b439bcb, 4e73019, 6f8b38d, f957fd7): `app/human_os_app.dart` (`_lock`, `_vaultOpened`), `features/genetics/genetics_screen.dart` (`_use`, `_revealLoadedNow`, `_chooseClinVar`, `_clear`, the ClinVar note), `l10n/strings.dart` (`clinvarClearedForNewFile`), three new widget tests and `docs/DESIGN.md` "## U048". I read the code and did not rely on the docs. Synthetic data only. Linux test host only (JIT `flutter test`). No web build.

## Verdict

**APPROVE WITH FOLLOW-UPS** (after review fix 5daca71).

The three fixes do what they claim, and each committed test fails when its fix is taken out. Replacing the navigator key is a clean way to drop the closed shell's whole stack. The old `Navigator` and everything under it are unmounted and disposed by the framework, and the new key cannot collide with anything. Prefs adoption can only attach the store of the vault that was just opened. It never touches a development file store. It cannot keep a closed vault's store either, as long as the new session has a vault store. The ClinVar clear is correct. Its "only for this file" guard is sound, but no UI path can reach it, so no test covers it (see U-5). One real defect: the Turkish note broke inside "karşılaştırmak" in OpenDyslexic at 2× text on a 320 dp screen. I fixed it, with a test. The rest are follow-ups.

## Findings

| Id | Severity | Finding | State |
|---|---|---|---|
| U-1 | INFO | **New navigator per lock: disposal.** `_navigator` gets a new `GlobalKey` in the same `setState` that shows the gate. `WidgetsApp` builds `Navigator(key: navigatorKey)`. A changed key gives a new element, so the old `NavigatorState` is deactivated and disposed at the end of that frame. That takes every route, overlay entry, dialog, sheet, route `FocusScopeNode`, and the State objects under them, with their controllers, focus nodes and scroll controllers, through the framework's normal `dispose`. Nothing outside the navigator kept a reference to it: `_navigator` is the only `NavigatorState` key in `lib/`, and there are no `navigatorObservers` or `RouteObserver`. The old key object is dropped and unregistered on unmount. The new key is fresh, so no duplicate-`GlobalKey` error is possible. No `HeroController`-shared or ticker-on-dispose error was reported in the U048 test (a pushed page left in place) or in the full suite, which includes locks with routes popping (`f006s2_app_lock_test`, `u047`, `s002`, `r025`). `takeException()` is null throughout. When `popUntil` succeeds, the popped routes are still animating out when the navigator goes. Their futures were already completed by the pop, and the navigator disposes them. A continuation that pushes a new route after `await showDialog(...)` (a microtask before the next frame) now lands on the old navigator and is discarded. Before U048 it would have stayed above the gate, so this is an improvement. | OK |
| U-2 | INFO | **What survives a lock.** Language, theme, palette, text size, font and lock settings live in `AppearanceController`, which is above `MaterialApp`, so they survive. `AppLockGuard`, `AppLockScope` and `InterfaceScale` sit in `MaterialApp.builder`, above the navigator, and survive as well. The shell's tab and pages never survived a lock: `AppShell` is keyed `ObjectKey(services)` and the unlock brings new services. So the new navigator loses nothing that was kept before. | OK |
| U-3 | LOW | **Snack bars are outside the navigator.** `ScaffoldMessenger` (`_messenger`) is above the navigator and keeps its key. Snack bars go only if the `snack_bars` step (`clearSnackBars`) succeeds. If that step threw, a queued snack bar ("Show on Timeline") would appear on the gate's `Scaffold`, which is the case U048 fixed for pages. The step cannot realistically throw, so the risk is low. Follow-up: retry `clearSnackBars` in the `gate` step, or give the messenger a new key too. A new messenger key would also rebuild the builder subtree (`AppLockGuard`'s timers), so it needs its own test. | Open |
| U-4 | INFO | **Prefs adoption (P-8b) cannot attach a wrong store.** `prefs` is `s.vaultPreferences` of the services just opened, so the store is always that vault's. A new `SealedAppearanceStore` is made per open (`preferencesFor(sink)` in `EncryptedVault`), so `identical(current, prefs)` only guards a repeated callback. `FileAppearanceStore` (the development desktop's plaintext, labelled file) is `persistent` and not sealed, so it is kept, and it is never overwritten by adoption. A development build has no vault, so `prefs` is null there anyway. A non-development web build is memory only and has no `vaultPreferences`. Writes to a closed vault's store cannot leak. `sealPreferences` reads `_key`, which throws `VAULT_LOCKED` after `close()` (the key bytes are zeroed). A change made on the gate while the old store is still attached therefore fails and is shown as a failed save. Nothing plaintext is written, and nothing is sealed under a zeroed key. Before `close()` runs, a change is sealed under the still-valid key of that same vault. Nothing is written before an unlock. Storage rule 2 holds. | OK |
| U-5 | LOW | **One case keeps the closed vault's store.** When the session after a lock has no vault store (`vaultPreferences == null`: "Continue without saving", a memory-only fallback) and the `preferences` step had thrown, `_vaultOpened` adopts nothing. The closed vault's sealed store stays attached, and every change in that session fails to save (it is still kept on screen, and nothing is written). This needs a `detachStore` that throws, which is only possible by injection. Follow-up: in `_vaultOpened`, when `prefs == null` and the store is a `SealedAppearanceStore`, swap in a `MemoryAppearanceStore(value)`. | Open |
| U-6 | INFO | **ClinVar "for this file only" guard.** `_chooseClinVar` captures `index` before its first await and sets `_clinvar` only `if (mounted && identical(_index, index))`. `_use`, `_clear` and the sample all replace or null `_index`, so a late read is dropped after any of them. Every way to change the file (Choose, Sample, Clear) is `onPressed: _busy ? null : …`, and a ClinVar read holds `_busy` until it ends. So no UI path can load a file during a read. The guard is defence in depth, and removing it fails no test (mutation M4 below). Two edges, also unreachable through the UI: a refusal from a late read (`_clinvarRefusal`) is not guarded, and a dropped late read sets no note. Accepted as is. | OK (untested guard) |
| U-7 | INFO | **What is cleared.** `_use` drops the result, its refusal, the label filter and the "listed" filter, and sets the note only when a result existed (`_clinvarCleared || _clinvar != null`). `_clear` drops all of these and the note. A new ClinVar result removes the note. The note shows only while `result == null`. dbSNP stays and is matched against the new index on every build (P001). | OK |
| U-8 | LOW (fixed) | **The Turkish note broke inside a word.** At 320x640 with 2× text, in OpenDyslexic, "karşılaştırmak" was wider than the 288 dp line and broke inside the word. The note was a plain `Text`. Fixed (5daca71): it is now a `WholeWordText` (U042), with the same key, style and live region. New test (`u048_genetics_clinvar_new_file_test.dart`, EN and TR) at 320x640 and 2×, in every `FontChoice` (the test font and the bundled Atkinson Hyperlegible Next, Lexend and OpenDyslexic, all loaded). It checks that the text is complete, has no line limit and was not cut, that every word sits on one line, that the note is within the screen width, and, in a real font, that it fits inside the list's window. Reverting to `Text` fails the TR case. The wording is plain and judges nothing (the existing test also checks this). | Fixed |
| U-9 | INFO | **`_revealLoadedNow`.** It runs only when the line naming the file is outside the window. It makes up to three `ensureVisible` calls with zero duration. These are synchronous `jumpTo`s on the existing layout, with no animation and no extra frame, and they cost three geometry reads. The head is one box at the top of the list, so the offset stays right for the new file. One corner case: if a refusal line (`_refusal`) was shown in the head above the line naming the file, `_use` clears it. The line then moves up by that height, and for one frame it can sit a little off. `_showLoaded` corrects this after the frame. Removing the call fails `u047_review_genetics_long_page_test` (320x640, ClinVar cards loaded). A `jumpTo` ends a fling that is running, which is the right result when a new file replaces the page. | OK |
| U-10 | INFO | **P-6 test.** A per-build map put back in `_dbsnpSection` (`{for (v in file.variants) v.rsid: v}`) makes `u048_genetics_no_walk_per_build_test` fail with 30,500 reads against a limit of 1,000. That matches DESIGN. | OK |
| U-11 | INFO | **DESIGN.** Rows 1 to 4 match the code. Row 3's sentence "The note goes when ClinVar is loaded again or on Clear" is right. U-6 (the guard has no test) and U-8 (fixed) are not mentioned there. I did not change DESIGN. | OK |

## Mutation checks (each restored afterwards)

| # | Mutation | Result |
|---|---|---|
| M1 | `_navigator = GlobalKey<NavigatorState>()` removed from the `gate` step | `u048_app_lock_steps_test` fails (EN, TR) |
| M2 | Adoption back to `!current.persistent` only | `u048_app_lock_steps_test` fails (EN, TR) |
| M3 | `_use` no longer drops `_clinvar`, refusal and filters | `u048_genetics_clinvar_new_file_test` fails |
| M4 | `identical(_index, index)` guard removed | **survives** `u048_genetics_clinvar_new_file_test` and `g001_genetics_test` (U-6: unreachable through the UI) |
| M5 | `_revealLoadedNow()` call removed from `_use` | `u047_review_genetics_long_page_test` fails |
| M6 | Note flag never set (`_clinvarCleared = false`) | `u048_genetics_clinvar_new_file_test` fails |
| M7 | Per-build rsID map back in `_dbsnpSection` | `u048_genetics_no_walk_per_build_test` fails (30,500 > 1,000) |
| M8 | Note back to a plain `Text` (after 5daca71) | the new 320x640 2× test fails (TR) |

## Review fixes

- 5daca71: the ClinVar note is a `WholeWordText`. New test: 320x640, 2× text, EN and TR, every font choice.

## Checks

- `dart format --set-exit-if-changed lib test`: no changes.
- `flutter analyze`: no issues.
- `TZ=UTC flutter test` (full suite, at 5daca71): 1842 passed, 1 skipped, 0 failed ("All tests passed!").

## Not verified

- A device, a release build or a real window: all checks were on the Linux JIT test host.
- The web build (not built: disk).
- A real screen reader announcing the note (live region), and a screen reader's focus after the navigator is replaced.
- The system font at 2×. Only the test font and the three bundled fonts were measured. A platform font that is wider than OpenDyslexic is still covered by `WholeWordText`, but it was not measured.
- U-3 and U-5 by injection: they were found by reading the code. No test was written for them.
- `HeroController` hand-over and route disposal while a popped page is still animating were checked only in that no exception was reported in tests, not by reading the framework's debug checks for every route type.
