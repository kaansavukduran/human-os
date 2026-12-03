# U047 independent review: vault close, gate wait, whole file name, Genetics jump

Scope: `git diff d7dfa25..13cedd3` (commits 7e8b542, 822bef9, 419e558, a06273a, 13cedd3): `bootstrap.dart` (`closeVaultOf`, `VaultGate.pendingClose`), `human_os_app.dart` (`_lock`), `vault_gate_screen.dart` (`_afterPendingClose`, `pendingCloseWait`), `strings.dart` (`unbrokenFileName`), `measurement_import_screen.dart`, `timeline_screen.dart`, `genetics_screen.dart`, `tools/flutter_screen_matrix.mjs`, four test files, `docs/DESIGN.md` "## U047". I read the code and did not rely on the docs. Synthetic data only. Linux test host only.

## Verdict

**APPROVE WITH FOLLOW-UPS** (after review fix d9c7230).

Points 1 to 3 hold. `closeVaultOf` zeroes the key and gives up the lock even when `repo.close()` throws. The pending-close Future completes exactly once and never fails. The gate's wait is bounded, shows the busy state and cannot submit twice. `unbrokenFileName` is used for display only. Point 4 (Genetics) did not hold as committed. On a long page it laid out the whole page in one frame, tripped a framework layout assertion and left the line it should show out of view (R-1). I replaced the mechanism with a bounded one and added tests. The remaining findings are small, and most of them predate U047.

## Findings

| Id | Severity | Finding | State |
|---|---|---|---|
| R-1 | HIGH (fixed) | **The Genetics "lay out everything for one frame" fix fails on a long page.** a06273a set the list's cache extent to `pixels + 2 × viewport` for one frame. That cache reaches the page top, and it reaches as far again below the window. The variants are paged (50 per page), so genome size alone does not grow the page. With a ClinVar file loaded, though, the page holds up to 200 ClinVar cards, 200 dbSNP cards and 100 UniProt cards, and it gets long. Measured at 320x640 with 400 synthetic ClinVar entries (page about 85,000 dp): the extended frame laid out about **2,040 paragraphs** (about 57 normally) and took 188 to 304 ms on the debug test host. It also threw **"A RenderViewport exceeded its maximum number of layout cycles"**, and at the end the line naming the new file was **not in view**. Fixed (d9c7230): the page is a `CustomScrollView`. Its head (intro, buttons, the reading and refusal lines, the line naming the file) is one `SliverToBoxAdapter` that is always built and laid out, and everything after it stays lazy. `_showLoaded` brings the buttons to the top and the line into view through synchronous `ensureVisible` jumps, so no frame comes between them. After the fix, the same scenario lays out at most about 78 paragraphs per frame, throws no exception, and every painted frame shows the old place or the final target. The test is `test/widget/u047_review_genetics_long_page_test.dart` (1× and 2× text). It fails on the a06273a version (layout-cycle assertion, line not found) and also on the d7dfa25 version (line not found at the end). The original `u047_genetics_no_top_frame_test.dart` still passes, and it still fails on d7dfa25 (it records painted frames at px 136 and 168, near the page top). | Fixed |
| R-2 | LOW | **Each Genetics rebuild costs O(variants), unrelated to the jump.** `_dbsnpSection` and `_clinvarSection` each build a `Map` of every variant on every build. With 600,000 synthetic variants, an ordinary rebuild frame took 370 to 650 ms on the debug host (each search keystroke pays the same cost). This predates U047. The a06273a version added two extra rebuilds per load; d9c7230 adds none. Follow-up: build the rsID index once per file, as R007 did for UniProt. | Open, pre-existing |
| R-3 | LOW | **The key is not dropped if a UI step of the app lock throws.** In `_lock`, `popUntil`, `clearSnackBars`, `detachStore` and `setState` run inside the same `try` that later calls `close()`. If one of them throws, `close()` is skipped: the key stays in memory and the lock stays held until the process ends. The `finally` still completes `pendingClose`, so the gate goes on and meets "in use". None of these steps is expected to throw, and this predates U047 (7e8b542 covers a throwing `repo.close()`, not this path). Follow-up: call `close()` in its own `try` after the UI steps, or in the `finally`. | Open, pre-existing |
| R-4 | LOW | **"Try again" shows no progress during its wait.** `_retryInUse` waits up to 5 s for the pending close behind a disabled button only, with no progress line (`_checking` does not show `gate-working`). Unlock, Create, Recover and "Start a new vault" do show the busy line. This happens only when an Unlock had already timed out. Follow-up: show the same progress line. | Open |
| R-5 | LOW | **"Continue without saving" also waits.** `_memoryOnly` goes through `_run`, so it waits up to 5 s for the pending close even though it takes no lock. It is harmless and shows the busy state, but the wait is not needed. | Open |
| R-6 | INFO | **Two sessions.** In-process, no: `FileVaultLock._held` refuses a second `acquire` while this process holds the lock, and `release` (removing it from `_held`, unlocking, closing the file) runs in the same per-path queue as `acquire`. So a new acquire cannot slip between them, and closing the old file descriptor cannot drop the new POSIX lock. On a file system without locks (`_Unenforced`), a session opened after the 5 s bound could overlap an old write still in flight. Before U047 that overlap could start at once, so U047 narrows it. | Accepted |
| R-7 | INFO | **pendingClose.** It is completed only in `_lock`'s `finally`, exactly once, and never with an error. A close that hangs is cut off by `timeout(pendingCloseWait)`. A gate disposed during the wait returns on `!mounted` and takes nothing (tested). The future is kept by the replaced `VaultGate` object after a later unlock and is never awaited again. The next app lock makes a new gate with its own completer. | OK |
| R-8 | INFO | **The `_busy` guard in `_run` is redundant.** Removing it does not change behaviour, because the Unlock button is disabled and the field is read-only while busy (mutation survived; the new test asserts the behaviour itself). Kept as defence in depth. | OK |
| R-9 | INFO | **unbrokenFileName is display only.** It has three call sites: the import "File: …" line, the summary sentence and the Timeline detail line. Provenance gets `_fileName`, which `importFileName` cleans of C0/C1 controls and direction marks before anything else sees it. Mutating provenance to the joined name fails the test. Nothing reaches storage, exports, backups or comparisons. Pre-existing and outside U047: the Timeline shows `sourceId` as stored, without cleaning it again (a record from an older backup is not re-cleaned), and `_hiddenMarks` does not include U+061C (Arabic letter mark) or U+2028/U+2029. Possible follow-up. | OK; small pre-existing note |
| R-10 | INFO | **joinTolerant (tool).** It builds a regular expression from the exact text and allows only U+2060/U+200B between characters, U+00A0 for a space and U+2011 for a hyphen. Checked in node: it matches the joined and the plain name, and it does not match `…-measurement.csv` or `q011x…`, nor "From the file “other.csv”". It can only remove the exact synthetic name, so it cannot hide another mismatch. `noJoin` now also maps U+2011 to a hyphen, which is tolerant only. `node --check` passes. The tool was not run (no web build). | OK |
| R-11 | INFO | **Busy wording during the wait.** The gate shows "Working on the key. This takes a moment." while it waits for the close. This is acceptable, though strictly it is not deriving yet. | OK |

## Mutation checks (each restored afterwards)

| Mutation | Caught by |
|---|---|
| `closeVaultOf` without `try/finally` | `u047_close_vault_test` (throwing-close case fails) |
| `_afterPendingClose` returns at once | `u047_gate_waits_for_close_test`, `u047_review_gate_busy_test` (5 of 6 fail) |
| No timeout (`await pending`) | the bounded-wait cases (2 fail) |
| `pendingClose` completed before `close()` runs | 5 of 6 gate tests fail |
| No `!mounted` check after the wait in `_run` | `u047_review_gate_busy_test` (disposed gate) |
| No `_busy` guard in `_run` | survives (R-8; other layers prevent the double submit) |
| `unbrokenFileName` returns the name unchanged | `u047_import_file_name_whole_test` (5 fail) |
| Provenance gets the joined name | `u047_import_file_name_whole_test` (2 fail) |
| No `Expanded` on the Genetics reading line | `u047_genetics_no_top_frame_test` (2× text: RenderFlex overflow) |
| Genetics as in a06273a (cache extent) | `u047_review_genetics_long_page_test` (layout cycles, line not in view) |
| Genetics as in d7dfa25 | `u047_genetics_no_top_frame_test` (top frames painted) |

## Fixes

- d9c7230: the Genetics page head is always built and laid out (`CustomScrollView`), and `_showLoaded` jumps once with no whole-page layout. It adds `test/widget/u047_review_genetics_long_page_test.dart` and `test/widget/u047_review_gate_busy_test.dart` (busy line, Unlock disabled, read-only passphrase, a second press or Enter does not unlock twice, a disposed gate takes nothing). The `docs/DESIGN.md` U047 row 4 now describes the new mechanism.

## Gates run

- `dart format --output=none --set-exit-if-changed lib test`: 0 changed.
- `flutter analyze`: no issues.
- `TZ=UTC flutter test` (full): **1809 passed, 1 skipped, 0 failed.**

## Not verified

- Timings come from the debug (JIT) test host, not a release build or a device. Release frames are faster, but the ratios stand.
- Phones, the browser, a screen reader. `CustomScrollView` does not report a semantic child count as `ListView` did, so a screen reader may no longer announce "item x of y" on the Genetics page. Not checked with a real reader.
- The screen matrix with the joined file name, and any web build (disk).
- A real second window, a slow disk or a network share without locks for the bounded wait (R-6).
- That `repo.close()` can throw in practice. The test injects a throwing repository; today's `LogRepository.close` cannot throw.
