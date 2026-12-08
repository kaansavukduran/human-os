# U060 independent review

Range aa3124f..1f4e171 (after a restore "Check" is off too, with a line saying why; each listed backup labelled from its manifest; the development warning names only plain or unreadable rows; an encrypted build refuses a file whose kind cannot be read). Reviewer: an independent agent in its own worktree.

## Verdict
APPROVE. No real problem found in `lib`; nothing in `lib` changed in this review. One guard test added (the copy refusal reads the real file, not the cached label). Three low findings left open.

## Claims checked
- After a restore every answer-setting action on the card is off: `check-`, `restore-` and `copy-` per row (`_busy || _restored`), create backup, both exports, the chosen-file restore, the measurement import; the development import is not shown; `data-save-copy` needs a `_copyable`, which `_run` clears. No other path sets `_message` after a restore (all of `_run`, `_say`, `_copyOut` are reached only from disabled controls). `_onCovered` keeps a restore answer. True.
- `backupsOffAfterRestore` (EN, TR) under the list only when `_restored` and the list is not empty. The restart path stays: `restartToUse`/`restartToUseBrowser` when there is no answer, and the browser `reload-page` button, never disabled. True.
- Mutation: only `|| _restored` dropped from Check: the four after-restore cases fail (EN, TR, plain and failed last move). Reverted.
- Three-way kind from the manifest's `encryption` (`backupEncryptionEnvelope`, `backupEncryptionNone`, anything else or a throw: unknown). A read failure is unknown and not cached. The cache key is id, modified time and size. True.
- Warning: `backupsPlainWarning` only with a plain row, `backupsUnknownWarning` only with an unknown row, nothing when all are encrypted; still gated by `copies && !encrypted` (U059). Encrypted build refuses unknown with `copyRefusedKindUnknown`, plain with `copyRefusedNotEncrypted`. True.
- The copy refusal reads the file itself (`_files!.read(f)` then `_kindOf(text)`), never the cached label. Checked by a new guard test (below) and by a mutation that makes the copy trust the label: the guard fails. Reverted.
- Storage rule: the cache and labels live in memory only; nothing new is written; the browser lists no backups (`backups()` returns empty, `read` throws), so non-development web stays memory only. True.
- Changed f005 "reads its backup once": `FirstReadFails` fails its first read. The list's manifest read now takes that first read (the row shows "Could not be read", not cached), then the test sets `reads = 0`, so the restore's first read fails again, which the message check proves. The restore's catch path runs no reload, so `reads == 1` still catches a second read by the restore. It pins what it pinned.
- Changed u059 warning words: `backupsPlainWarning` for a plain row. Fine.
- Tests on old code: with `your_data_card.dart` put back to aa3124f (strings kept so the file compiles), 13 of 14 u060 cases fail; the words test passes, as expected for a guard.
- Words: EN and TR are plain, no judgement (the test checks the interpretive and judged patterns), Turkish reads naturally and keeps the informal "sen" form of the other strings ("seçtiğin", "veri dosyan"); "Human OS'u" suffix correct.
- Invariants: unknown stays unknown, nothing is guessed; no diagnosis; missing is not zero.

## Findings
1. **Low, open.** The kind is cached by id, modified time and size. A file replaced in place by one of the same size and time keeps its old label (shown by the guard test on the in-memory adapter; on a real file system the modified time changes in nearly every case). Only the label can be stale: an encrypted build's copy reads the real file and refuses a plain one (guard test `u060_review_stale_kind_test.dart`). In a development build a stale "Encrypted" label could hide the plain warning for that row; plain copies are allowed there by design.
2. **Low, open.** Every listed backup is read whole and JSON-decoded on the UI isolate once per new file and once per card mount (the cache lives in the card's state). Backups hold the whole log, so a long history with many backups makes the first list slower; the list (and, after a create backup, the answer) appears only after all reads. A manifest-only read would need a new `DataFiles` method; not done.
3. **Low, open (wording).** A readable file that is not a backup (no manifest kind) is labelled "Could not be read: not known whether encrypted"; strictly it was read but not understood. The consequence (not known, never guessed) is right.

## Tests
- New `test/widget/u060_review_stale_kind_test.dart` (1, guard): an encrypted build, a file labelled Encrypted swapped for a plain one of the same size and time is refused on copy. Passes on 1f4e171; fails when the copy trusts the cached label (mutation, reverted). It does not fail on the U060 code, since nothing was fixed.
- `dart format` clean, `flutter analyze` clean.
- Targeted (UTC): u060 (both files), u059_backup_copy, u059_review_backup_kind, f005_your_data, m002_save_copy: 42 passed.
- Full suite not run: `lib` unchanged by this review; the claimed 2762 passed, 1 skipped was not re-run.

## Not verified
- Full `TZ=UTC flutter test` at 1f4e171.
- Real phones and file systems (modified-time resolution, large backups), system save dialogs, screen readers: not run.
- A mutation that makes the restore read its backup twice (the f005 argument above is from the code and the fake).
