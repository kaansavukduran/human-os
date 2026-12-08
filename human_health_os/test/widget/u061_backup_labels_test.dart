// U061: the Your data card's backup labels from each file's head only.
//
// 1. The list read every backup whole and decoded it on the UI isolate to
//    label it (U060 review, finding 2). It now reads at most
//    `backupHeadLimit` bytes of each (`DataFiles.readHead`), never a whole
//    file.
// 2. The labels were kept in the card's state, lost when the card was built
//    anew, and kept by id, time and size only: a file changed in place at
//    the same size and time kept its old label (finding 1). They are now
//    kept per adapter in memory, by the hash of the head as well.
// 3. A readable file that is not a backup was labelled "Could not be read"
//    (finding 3). It is now "Not a backup"; unreadable stays "Could not be
//    read". The development warning and the encrypted build's copy refusal
//    say which.
//
// EN and TR. Synthetic data only.
import 'dart:io' show FileSystemException;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/core/capabilities.dart';
import 'package:human_health_os/src/data/backup/backup_head.dart';
import 'package:human_health_os/src/data/backup/data_files.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f004_labs_test.dart' show interpretive, judged;
import 'f005_your_data_test.dart' show backupMadeElsewhere, message, tapKey;
import 'm002_save_copy_test.dart' show FakeSaveCopy;
import 'u059_backup_copy_test.dart' show byKey, settingsAndBack, start;
import 'u059_review_backup_kind_test.dart' show startEncrypted;
import 'u060_your_data_after_restore_test.dart' show encryptedBackup, kind, put;

/// Counts how often the list is read; some files cannot be read at all.
class CountingFiles extends MemoryDataFiles {
  int lists = 0;
  final Set<String> unreadable = {};

  @override
  Future<List<SavedFile>> backups() {
    lists++;
    return super.backups();
  }

  @override
  Future<String> read(SavedFile file) async {
    if (unreadable.contains(file.name)) {
      throw const FileSystemException('read refused');
    }
    return super.read(file);
  }

  @override
  Future<BackupHead> readHead(SavedFile file) async {
    if (unreadable.contains(file.name)) {
      throw const FileSystemException('read refused');
    }
    return super.readHead(file);
  }
}

/// A backup named for the test's sort order (newest first by stamp).
String nameOf(int i, String kind) =>
    'b${i.toString().padLeft(2, '0')}-$kind-20261007T12${(i ~/ 60).toString().padLeft(2, '0')}${(i % 60).toString().padLeft(2, '0')}Z.hhosbackup.json';

void main() {
  for (final (choice, lang) in const [
    (LanguageChoice.en, AppLang.en),
    (LanguageChoice.tr, AppLang.tr),
  ]) {
    final s = S(lang);
    final name = lang.name;

    testWidgets('$name development phone: a readable file that is not a '
        'backup says so; an unreadable one still could not be read', (
      tester,
    ) async {
      final files = CountingFiles();
      put(files, 'text.hhosbackup.json', 'some notes, not a backup', 9);
      put(files, 'other.hhosbackup.json', '{"manifest": {"a": 1}}', 8);
      put(files, 'held.hhosbackup.json', await backupMadeElsewhere(tester), 7);
      files.unreadable.add('held.hhosbackup.json');
      await start(
        tester,
        HostPlatform.android,
        files,
        copy: FakeSaveCopy(),
        language: choice,
      );
      expect(kind(tester, 'text.hhosbackup.json'), s.backupKindNotABackup);
      expect(kind(tester, 'other.hhosbackup.json'), s.backupKindNotABackup);
      expect(kind(tester, 'held.hhosbackup.json'), s.backupKindUnknown);
      expect(
        tester.widget<Text>(byKey('backups-copy-warning')).data,
        '${s.backupsUnknownWarning} ${s.backupsNotABackupWarning}',
      );

      // Only files that are not backups: only their warning.
      files.unreadable.clear();
      files.files.remove('backup/held.hhosbackup.json');
      await settingsAndBack(tester);
      await tapKey(tester, 'create-backup');
      expect(
        tester.widget<Text>(byKey('backups-copy-warning')).data,
        '${s.backupsPlainWarning} ${s.backupsNotABackupWarning}',
      );
    });

    testWidgets('$name phone, encrypted vault: a file that is not a backup '
        'is labelled so and refused in its own words', (tester) async {
      final copy = FakeSaveCopy();
      final files = await startEncrypted(tester, copy, choice);
      put(files(), 'notes.hhosbackup.json', 'not a backup', 9);
      await tapKey(tester, 'create-backup');
      await settingsAndBack(tester);
      expect(kind(tester, 'notes.hhosbackup.json'), s.backupKindNotABackup);
      expect(byKey('backups-copy-warning'), findsNothing);
      await tapKey(tester, 'copy-notes.hhosbackup.json');
      expect(copy.saved, isEmpty);
      expect(message(tester), s.copyRefusedNotABackup);
    });

    testWidgets('$name: a file changed in place at the same size and time '
        'loses its old label', (tester) async {
      final files = CountingFiles();
      final plain = await backupMadeElsewhere(tester);
      final enc = await encryptedBackup(tester);
      final width = enc.length > plain.length ? enc.length : plain.length;
      const swap = 'swap.hhosbackup.json';
      put(files, swap, plain.padRight(width), 9);
      await start(
        tester,
        HostPlatform.android,
        files,
        copy: FakeSaveCopy(),
        language: choice,
      );
      expect(kind(tester, swap), s.backupKindPlain);

      // Same id, time and size; another manifest.
      put(files, swap, enc.padRight(width), 9);
      await tapKey(tester, 'create-backup');
      expect(kind(tester, swap), s.backupKindEncrypted);
      put(files, swap, 'x'.padRight(width), 9);
      await settingsAndBack(tester);
      await tapKey(tester, 'create-backup');
      expect(kind(tester, swap), s.backupKindNotABackup);
    });
  }

  testWidgets('50 large backups: labelled from at most backupHeadLimit '
      'bytes each, no file read whole, no file decoded', (tester) async {
    final s = S(AppLang.en);
    final files = CountingFiles();
    final plain = await backupMadeElsewhere(tester);
    final enc = await encryptedBackup(tester);
    const size = 256 * 1024;
    for (var i = 0; i < 50; i++) {
      final text = i.isEven ? plain : enc;
      // Trailing white space: each file is still one JSON document.
      put(files, nameOf(i, i.isEven ? 'plain' : 'enc'), text.padRight(size), 7);
    }
    await start(tester, HostPlatform.android, files, copy: FakeSaveCopy());

    expect(files.lists, greaterThan(0));
    expect(files.wholeReads, 0, reason: 'the list reads no file whole');
    expect(files.headBytesRead, hasLength(50));
    for (final e in files.headBytesRead.entries) {
      expect(
        e.value,
        lessThanOrEqualTo(files.lists * backupHeadLimit),
        reason: e.key,
      );
    }
    final total = files.headBytesRead.values.fold<int>(0, (a, b) => a + b);
    expect(total, lessThan(50 * size ~/ 8));
    for (var i = 0; i < 50; i++) {
      final n = nameOf(i, i.isEven ? 'plain' : 'enc');
      expect(
        kind(tester, n),
        i.isEven ? s.backupKindPlain : s.backupKindEncrypted,
        reason: n,
      );
    }
  });

  testWidgets('kinds are kept across a card built anew: none worked out '
      'again, still no file read whole', (tester) async {
    final s = S(AppLang.en);
    final files = CountingFiles();
    put(files, 'p.hhosbackup.json', await backupMadeElsewhere(tester), 7);
    put(files, 'e.hhosbackup.json', await encryptedBackup(tester), 8);
    put(files, 'n.hhosbackup.json', 'not a backup', 9);
    await start(tester, HostPlatform.android, files, copy: FakeSaveCopy());
    final cache = BackupKindCache.of(files);
    final worked = cache.worked;
    expect(worked, 3);

    // The whole app is taken down and started again on the same files.
    await tester.pumpWidget(const SizedBox());
    expect(byKey('your-data-card'), findsNothing);
    await start(tester, HostPlatform.android, files, copy: FakeSaveCopy());
    expect(byKey('your-data-card'), findsOneWidget);
    expect(cache.worked, worked, reason: 'kept, not worked out again');
    expect(files.wholeReads, 0);
    expect(kind(tester, 'p.hhosbackup.json'), s.backupKindPlain);
    expect(kind(tester, 'e.hhosbackup.json'), s.backupKindEncrypted);
    expect(kind(tester, 'n.hhosbackup.json'), s.backupKindNotABackup);
  });

  test('the new words judge nothing, in EN and TR', () {
    for (final lang in AppLang.values) {
      final s = S(lang);
      for (final w in [
        s.backupKindNotABackup,
        s.backupsNotABackupWarning,
        s.copyRefusedNotABackup,
      ]) {
        expect(w, isNotEmpty);
        expect(interpretive.hasMatch(w), isFalse, reason: w);
        expect(judged.hasMatch(w), isFalse, reason: w);
      }
    }
    final en = S(AppLang.en);
    final tr = S(AppLang.tr);
    expect(tr.backupKindNotABackup, isNot(en.backupKindNotABackup));
    expect(tr.backupsNotABackupWarning, isNot(en.backupsNotABackupWarning));
    expect(tr.copyRefusedNotABackup, isNot(en.copyRefusedNotABackup));
    expect(en.backupsNotABackupWarning, contains(en.backupKindNotABackup));
    expect(tr.backupsNotABackupWarning, contains(tr.backupKindNotABackup));
  });
}
