# U059 independent review

Range aeade8b..787e374 (stricter Q018 check for bare gesture controls and toggles in tiles, "Save a copy" per listed backup, the Your data card's rebuild on cover). Reviewer: an independent agent in its own worktree.

## Verdict
APPROVE AFTER FIX. One real problem was found and fixed: a plain backup could be copied out of an encrypted build without a word. It breaks the storage rule's intent (plain health data leaving a non-development build unlabelled), not an invariant of the record model.

## Claims checked
- Q018 `faults`: bare `GestureDetector` controls with a tap or long press are now walked unless they are inside or around a walked control; their node must carry the action, not be a node around them, and not be the node of a control beside them. A toggle read as a tile must say its state (checked, or toggled for a switch). Mutation 3 repeated: the Settings "wide spacing" `SwitchListTile` turned into a `ListTile` with its `Switch` under `ExcludeSemantics` fails the new walk ("its state is not said") and passes the aeade8b walk (22/22). Reverted. Mutations 1 and 2 were not repeated.
- No `lib` change for the check: true (the only `lib` file changed is `your_data_card.dart`).
- Per-backup copy: `copy-<name>` only where `saveCopyFor` is non-null (phones, or an injected `SaveCopy`); same bytes as read from the adapter; nothing else written; cancel changes nothing; a read failure says `dataFileFailed`. The warning sits above the list only when `!storage.encrypted`. Desktop shows neither. The browser has no list (`restoresChosenFile`), so nothing new there; non-development web keeps nothing.
- Off after a restore: the after-restore case fails on aeade8b (no button at all) and, more to the point, fails when only `|| _restored` is dropped from the copy button (checked by mutation, reverted).
- `ClearOnCover` + `_line`: every field the answer's lines read (`_message`, `_copyable`, `_quietAnswer`, `_restored`) is read only inside the `ValueListenableBuilder`; `_line` is disposed; `_onCovered` returns early when there is nothing to clear. Restore answer stays drawn and quiet.
- Tests on old code: with `lib` put back to aeade8b, all 9 of u059_your_data_rebuild and 6 of u059_backup_copy fail (the after-restore case included); desktop and the words test pass, as expected for guards.

## Findings
1. **High, fixed (03785ee).** On a phone the development and the encrypted build share one app id and one data folder (`HumanHealthOS/backups/`); `FileDataFiles.backups()` lists every `*.hhosbackup.json` there, and the card already expects mismatched kinds in the list (`BACKUP_KIND_MISMATCH` on restore). U059 assumed every backup listed by an encrypted vault is encrypted: no warning, and "Save a copy" copied a plain development backup out of a staging or production build as is. Such a backup is now refused in words ("This backup is not encrypted, so this build does not copy it out. Nothing was copied." / TR) before the save dialog opens; the vault's own encrypted backups copy as kept. Plain data leaves such a build only through its own export, which says so first. New `test/widget/u059_review_backup_kind_test.dart` (EN, TR) fails on the U059 code.
2. **Low, open.** In a development build the one warning above the list says "This file is not encrypted" for every row, also for an encrypted backup sitting in the same folder. Over-warning only; no data exposed.
3. **Low, open (pre-existing, U058).** After a restore "Check" stays enabled and replaces the kept restore answer (the only words on where the previous data file was kept) with its result. U059 disables "Save a copy" after a restore for this reason but not "Check". Disabling copy after a restore loses nothing needed: the files stay and the button is back after the restart the restore asks for.
4. **Low, open (by design).** The stricter "beside" rule now also applies to two ink-response controls merged into one node; none exist in the walked pages, but a future `MergeSemantics` around two buttons will fail the walk.

## Tests
- `dart format` clean, `flutter analyze` clean.
- Targeted: u059 (all three files), q018: pass.
- Full `TZ=UTC flutter test` at 03785ee: 2748 passed, 1 skipped (2746 + 2 new review cases).

## Not verified
- Q018 mutations 1 and 2 (gesture row under a labelled container; beside a button in one `MergeSemantics`).
- Real phones, system save dialogs, screen readers: not run (fake `SaveCopy`, the `Ear` model).
- Whether a staging or production install really keeps a development build's folder on upgrade on every platform (same Android application id and signing key today; iOS not checked). The fix does not depend on it.
