# U063 independent review

Range reviewed: 32f4da8..71aa7c7 (5 commits). Review commits on top: 191167b, 217b368, and this report.
Verdict: **PASS after two fixes.** One fix is a wording overclaim. The other is a blocking gate problem: the new integration file would have failed the closing Linux integration gate. Both are fixed and checked again. Nothing that needs an owner decision is left open.

## Checks

### 1. Wording (`lib/src/l10n/strings.dart`, EN and TR)
- **Restore check.** In code (`backup_bundle.dart` `stageRestore`), the check is `sha256(payload) == manifest.payloadSha256` and the payload byte count matches. The digest covers the **payload only**. The manifest's creation date and app version are outside it, and the preview prints them right next to the claim. So "the file is whole and not damaged" overclaimed slightly: a damaged date or version in the manifest passes the check. **Fixed (191167b):** the wording now says the *content* is whole and not damaged. EN: "Its content is whole and not damaged; its version and records were checked", "the backup's content is whole and not damaged". TR: "İçeriği eksiksiz ve bozulmamış; sürümü ve kayıtları kontrol edildi", "yedeğin içeriği eksiksiz ve bozulmamış". The same change applies to the browser help text and the note on exports. The encrypted line used to say the content was whole and then that "the content itself is verified" on restore, which read as a contradiction. It now says "What it holds is verified when you restore it…" (TR: "İçinde ne olduğu … doğrulanır"). The phrase does not underclaim: the digest is unkeyed, so "not damaged" (accidental damage) is the honest scope, and the other checks are still named (version, records, vault id and counts in `_checkContent`).
- **`DIGEST_MISMATCH` refusal.** The refusal is thrown in `stageRestore`, before any write, in both restore and development import. The tests confirm that nothing was written (`files.vaultText`/`files.sink.text` and `disk.raw.text` unchanged). "Part of the file is missing or was changed after it was made" is true; a changed digest field also counts as "changed". "Nothing was changed" is true.
- **Fallback notices (`vaultUnreadable`).** These come from two places: `_openChoice` (bootstrap: the open throws, so `inMemoryRepository()` is used) and the gate's "Not now" on the unreadable step (`memoryOnly`, which never touches the vault file and takes no lock). In development builds the unreadable dev log is also replaced by memory. On the web, non-development builds never reach this reason: they are `profilePolicy`, memory only. Development web falls back the same way. In every build flavour, new entries go only to the memory store and the existing file is not opened for writing. "Not saved: they last only until Human OS closes" is true, and "Human OS" also covers the web tab. The capability line ("left untouched") agrees.
- **Remaining terms.** No user-visible "checksum" or "sağlama toplamı" is left. The `BackupError` message 'The backup content does not match its checksum' is an internal error message; the UI maps the code to `backupError`. The two remaining "memory"/"bellek" strings (decryption happens in memory before anything is written; the lock drops the key from memory) describe where the work happens, not a fallback, so they are correct. One small inconsistency is left: other notices say "until the app closes" / "uygulama kapanana kadar", while these two say "Human OS". Both are clear, and the report explains why "Human OS" was chosen.
- **Turkish.** The new Turkish reads naturally. "Yazdıkların kaydedilmez" matches the existing "yazdıkların … kalır" notices.

### 2. Measurements card
- The layout is a `Card` with `Space.card` (20) padding, `semanticContainer: false` and a header node, like the other cards. The theme card margin is `EdgeInsets.zero`, so `box.maxWidth + 2 * Space.card` equals the old section width exactly.
- A scratch sweep (not committed) checked widths 320, 360, 411, 600, 1024 and 1440 at text scales 1.0, 1.1, 1.15, 1.3, 1.5 and 2.0, with a saved blood pressure reading. Results: 36 of 36 passed, no exception or overflow, every tile inside the card's padding, and the column count equal to `tileColumns(old section width, scale)` in every case. For example, at 320 the count is 2 at scales 1.0 and 1.1 and 1 from 1.15; at 1440 it is 4, 4, 3, 3, 3 and 2.
- U019, U051 and the new U063 widget tests pass.

### 3. Linux integration test (gate unlock screenshots)
- The test uses only synthetic data: a made-up passphrase and a vault with no records. `HHOS_DATA_DIR` and `HOME` point to a temporary folder, and screenshots go only to `$HHOS_SCREENSHOT_DIR` or a printed temporary folder. It asserts that the vault bytes are unchanged after the 8 gate launches, and that the lock is released.
- **Blocking, fixed (217b368).** The closing gate runs `flutter test integration_test -d linux` on the whole directory (receipts EV-TEST-F007-0524/0537/0576). With the new `*_test.dart` file there, `heartbeat_test.dart` failed to start ("Error waiting for a debug connection … Unable to start the app on the device"). This was reproduced twice, once with the gate's exact argv. When run alone, `heartbeat_test` passed 13. The file is now named `u063_gate_unlock_screenshot.dart`. Flutter only collects `*_test.dart` from a directory but runs any file named explicitly. After the rename: the explicit run gives 1 passed and 8 screenshots; the directory run gives 13 passed.
- **Fixed (217b368).** The temporary vault was deleted only when the test succeeded. A leftover `/tmp/hhos-it-u063-*` from an earlier failed run, before this review, showed that. It is now deleted in a `tearDown`.
- Screenshots checked: EN light 1440×900 and TR dark 360×800. Each shows the title with the lock icon, the intro, the passphrase field with the show button, Unlock and both text buttons. Nothing is clipped; at 360 TR the text buttons wrap onto two centred lines.
- CI (`.github/workflows/ci.yml`) runs only `flutter test`, which reads `test/`, so it does not pick up the new file. `check_f001_scope.py` lists `integration_test` as frozen, but only for the historic F001 baseline.

### 4. D9 ("Geçmiş")
I agree with keeping "Zaman çizelgesi". `S.history` is already "Geçmiş" on the weight card, and many lines say "geçmişte kalır" about a record's own history (for example, deleted or withdrawn records "geçmişte kalır; görmek için bunu aç"). A "Geçmiş" tab would make those lines point to the wrong place. Changing the word is for the owner to decide.

### 5. Tests, invariants, storage, dependencies
- The changed tests (`f005*`) still check the same behaviour with the new words: the error code, the preview and that no write happened, so no coverage was lost. The U063 widget test now also checks, in EN and TR, that every check line says "content is whole" and never "file is whole".
- The diff touches no storage, vault, record model or invariant. `pubspec.yaml` and `pubspec.lock` are unchanged.

## Results
- `dart format`: no changes. `flutter analyze`: no issues.
- Full `flutter test` (after both fixes): 2927 passed, 1 skipped, 0 failed, the same count as U063 (the new checks were added inside an existing test).
- Linux integration: the directory gate command passed 13; the screenshot harness, run explicitly, passed 1 with 8 PNGs.
- `run_gate.py` was not run; it belongs to the Forge close.

## Open
- Minor and optional: "until Human OS closes" (new) and "until the app closes" (older notices) could be unified.
- The report's "left" items (D9 word, D10, error and recovery steps not screenshotted) are unchanged.
