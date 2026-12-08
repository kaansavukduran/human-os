// U060: the Your data card after a restore, and each listed backup's kind.
//
// 1. After a restore the card's answer is the only place that says where
//    the previous data file was kept, or that a failed restore put it
//    back. "Check" stayed on and replaced it with its own result (U059
//    review, finding 3). Every action on the card that sets the answer is
//    now off until the restart the restore asks for, with a line saying
//    why. The restart prompt itself (the words; in the browser the reload
//    button, f005s2) stays.
// 2. In a development build the one warning above the list said "This
//    file is not encrypted" for every row, also for an encrypted backup in
//    the same folder (U059 review, finding 2). Each row now says its kind
//    from its manifest, and the warning names only the rows marked not
//    encrypted; a backup that cannot be read says so and is never guessed
//    to be either kind (missing ≠ zero).
//
// EN and TR. The cases fail on the code before U060. Synthetic data only.
import 'dart:convert' show jsonDecode;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/core/capabilities.dart';
import 'package:human_health_os/src/data/backup/backup_bundle.dart';
import 'package:human_health_os/src/data/backup/data_files.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f004_labs_test.dart' show interpretive, judged;
import 'f005_your_data_test.dart'
    show SwitchFails, backupMadeElsewhere, message, tapKey;
import 'm002_save_copy_test.dart' show FakeSaveCopy;
import 'u059_backup_copy_test.dart'
    show UnreadableFiles, byKey, settingsAndBack, start;
import 'u059_review_backup_kind_test.dart' show startEncrypted;

/// A backup whose manifest says it is encrypted (a synthetic envelope).
Future<String> encryptedBackup(WidgetTester tester) async {
  final plain = await backupMadeElsewhere(tester);
  final log = (jsonDecode(plain) as Map)['payload'] as String;
  return createEncryptedBackupBundle(
    envelopeText: 'SYNTHETIC-ENVELOPE',
    innerLogText: log,
    appVersion: 'x',
    sourceRevision: 'x',
    createdAt: DateTime.utc(2026, 10, 8),
  );
}

void put(MemoryDataFiles files, String name, String text, int day) {
  files.files['backup/$name'] = text;
  files.times['backup/$name'] = DateTime.utc(2026, 10, day);
}

bool enabled(WidgetTester tester, String key) =>
    tester.widget<ButtonStyleButton>(byKey(key)).onPressed != null;

String kind(WidgetTester tester, String name) =>
    tester.widget<Text>(byKey('kind-$name')).data!;

void main() {
  for (final (choice, lang) in const [
    (LanguageChoice.en, AppLang.en),
    (LanguageChoice.tr, AppLang.tr),
  ]) {
    final s = S(lang);
    final name = lang.name;

    for (final fails in [false, true]) {
      final what = fails ? 'a restore whose last move fails' : 'a restore';
      testWidgets('$name: after $what, Check and every other answer-setting '
          'action is off, with a line saying why; the answer stays', (
        tester,
      ) async {
        final sink = MemoryLogSink();
        final MemoryDataFiles files = fails ? SwitchFails() : MemoryDataFiles();
        put(files, 'a.hhosbackup.json', await backupMadeElsewhere(tester), 7);
        put(files, 'b.hhosbackup.json', await backupMadeElsewhere(tester), 6);
        await start(
          tester,
          HostPlatform.android,
          files,
          copy: FakeSaveCopy(),
          language: choice,
          sink: sink,
        );
        files.vaultText = sink.text;
        expect(byKey('backups-off-after-restore'), findsNothing);
        expect(enabled(tester, 'check-a.hhosbackup.json'), isTrue);

        await tapKey(tester, 'restore-a.hhosbackup.json');
        await tapKey(tester, 'confirm-restore');
        final words = message(tester);

        for (final b in ['a', 'b']) {
          for (final action in ['check', 'restore', 'copy']) {
            expect(
              enabled(tester, '$action-$b.hhosbackup.json'),
              isFalse,
              reason: '$action $b',
            );
          }
        }
        for (final key in [
          'create-backup',
          'export-json',
          'import-measurements',
        ]) {
          expect(enabled(tester, key), isFalse, reason: key);
        }
        expect(byKey('data-save-copy'), findsNothing);
        expect(
          tester.widget<Text>(byKey('backups-off-after-restore')).data,
          s.backupsOffAfterRestore,
        );

        // A tap on Check does nothing; Settings and Back keep it too.
        await tapKey(tester, 'check-b.hhosbackup.json');
        expect(message(tester), words);
        await settingsAndBack(tester);
        expect(message(tester), words);
        expect(enabled(tester, 'check-b.hhosbackup.json'), isFalse);
      });
    }

    testWidgets('$name development phone: each backup says its kind; the '
        'warning names only the rows marked not encrypted', (tester) async {
      final files = MemoryDataFiles();
      put(files, 'plain.hhosbackup.json', await backupMadeElsewhere(tester), 7);
      put(files, 'enc.hhosbackup.json', await encryptedBackup(tester), 8);
      await start(
        tester,
        HostPlatform.android,
        files,
        copy: FakeSaveCopy(),
        language: choice,
      );
      expect(kind(tester, 'plain.hhosbackup.json'), s.backupKindPlain);
      expect(kind(tester, 'enc.hhosbackup.json'), s.backupKindEncrypted);
      expect(
        tester.widget<Text>(byKey('backups-copy-warning')).data,
        s.backupsPlainWarning,
      );
    });

    testWidgets('$name development phone: only encrypted backups listed: no '
        'not-encrypted warning', (tester) async {
      final files = MemoryDataFiles();
      put(files, 'enc.hhosbackup.json', await encryptedBackup(tester), 8);
      await start(
        tester,
        HostPlatform.android,
        files,
        copy: FakeSaveCopy(),
        language: choice,
      );
      expect(kind(tester, 'enc.hhosbackup.json'), s.backupKindEncrypted);
      expect(byKey('backups-copy-warning'), findsNothing);
    });

    testWidgets('$name development phone: a backup that cannot be read, or '
        'is not a backup, says so; no kind is guessed', (tester) async {
      final files = UnreadableFiles();
      put(files, 'odd.hhosbackup.json', 'not a backup', 9);
      await start(
        tester,
        HostPlatform.android,
        files,
        copy: FakeSaveCopy(),
        language: choice,
      );
      // Read, and not a backup: said so since U061 (was "could not be
      // read").
      expect(kind(tester, 'odd.hhosbackup.json'), s.backupKindNotABackup);
      expect(
        tester.widget<Text>(byKey('backups-copy-warning')).data,
        s.backupsNotABackupWarning,
      );

      // A disk that refuses every read: the plain backup just made is
      // unknown, not plain and not encrypted.
      files.unreadable = true;
      await tapKey(tester, 'create-backup');
      final made = files.files.keys
          .where((k) => k != 'backup/odd.hhosbackup.json')
          .single
          .substring('backup/'.length);
      expect(kind(tester, made), s.backupKindUnknown);
      expect(
        tester.widget<Text>(byKey('backups-copy-warning')).data,
        s.backupsUnknownWarning,
      );

      // Readable again: it says it is not encrypted, the warning both.
      files.unreadable = false;
      await tapKey(tester, 'create-backup');
      expect(kind(tester, made), s.backupKindPlain);
      expect(
        tester.widget<Text>(byKey('backups-copy-warning')).data,
        '${s.backupsPlainWarning} ${s.backupsNotABackupWarning}',
      );
    });

    testWidgets('$name phone, encrypted vault: a listed file whose kind '
        'cannot be read is refused in those words, not called plain', (
      tester,
    ) async {
      final copy = FakeSaveCopy();
      final files = await startEncrypted(tester, copy, choice);
      // A backup manifest naming an encryption this app does not know (since
      // U061 a manifest without the backup format is "not a backup").
      put(
        files(),
        'odd.hhosbackup.json',
        '{"manifest": {"format": "hhos-backup", "encryption": "other"}}',
        9,
      );
      await tapKey(tester, 'create-backup');
      await settingsAndBack(tester);
      expect(kind(tester, 'odd.hhosbackup.json'), s.backupKindUnknown);
      expect(byKey('backups-copy-warning'), findsNothing);
      await tapKey(tester, 'copy-odd.hhosbackup.json');
      expect(copy.saved, isEmpty);
      expect(message(tester), s.copyRefusedKindUnknown);
    });
  }

  testWidgets('desktop development build: rows say their kind; no copy and '
      'no warning (U059 gating)', (tester) async {
    final s = S(AppLang.en);
    final files = MemoryDataFiles();
    put(files, 'plain.hhosbackup.json', await backupMadeElsewhere(tester), 7);
    await start(tester, HostPlatform.linux, files);
    expect(kind(tester, 'plain.hhosbackup.json'), s.backupKindPlain);
    expect(byKey('copy-plain.hhosbackup.json'), findsNothing);
    expect(byKey('backups-copy-warning'), findsNothing);
  });

  test('the words judge nothing, in EN and TR', () {
    for (final lang in AppLang.values) {
      final s = S(lang);
      for (final w in [
        s.backupsOffAfterRestore,
        s.backupKindEncrypted,
        s.backupKindPlain,
        s.backupKindUnknown,
        s.backupsPlainWarning,
        s.backupsUnknownWarning,
        s.copyRefusedKindUnknown,
      ]) {
        expect(w, isNotEmpty);
        expect(interpretive.hasMatch(w), isFalse, reason: w);
        expect(judged.hasMatch(w), isFalse, reason: w);
      }
    }
    expect(
      S(AppLang.tr).backupsOffAfterRestore,
      isNot(S(AppLang.en).backupsOffAfterRestore),
    );
  });
}
