// U059: "Save a copy" per listed backup. Since U058 the Your data card's
// answer goes when anything covers Today, and the "Save a copy" under it
// goes with it (its words say the copy is not encrypted): a backup just
// made could no longer be copied out of the app's private folder on a
// phone (U058 review, finding 3). Each backup in "Backups on this device"
// now has its own "Save a copy", with the same not-encrypted warning words
// in a development build. It uses only the existing copy path (the system
// save dialog, M002): the same bytes as in the app's folder, nothing else
// written; desktops (a folder the person can open) and browsers (no backup
// list; non-development web keeps nothing) offer none. EN and TR. The
// cases fail on the code before U059. Synthetic data only.
import 'dart:io' show FileSystemException;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/app/bootstrap.dart';
import 'package:human_health_os/src/app/human_os_app.dart';
import 'package:human_health_os/src/data/backup/backup_bundle.dart';
import 'package:human_health_os/src/core/capabilities.dart';
import 'package:human_health_os/src/data/backup/data_files.dart';
import 'package:human_health_os/src/data/backup/backup_head.dart';
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/data/local/vault_envelope.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';
import 'package:human_health_os/src/domain/ports/storage_status.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/features/today/save_copy.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f004_labs_test.dart' show interpretive, judged;
import 'f005_your_data_test.dart'
    show backupMadeElsewhere, message, settle, tapKey;
import 'f006_vault_gate_test.dart'
    show Disk, LinkedFiles, cheap, createThroughGate, prod;
import 'f007_measurements_test.dart' show dev;
import 'm002_save_copy_test.dart' show FakeSaveCopy;

/// Backups that cannot be read back (a disk that refuses).
class UnreadableFiles extends MemoryDataFiles {
  bool unreadable = false;

  @override
  Future<String> read(SavedFile file) async {
    if (unreadable) throw const FileSystemException('read refused');
    return super.read(file);
  }

  @override
  Future<BackupHead> readHead(SavedFile file) async {
    if (unreadable) throw const FileSystemException('read refused');
    return super.readHead(file);
  }
}

/// A development build on [platform] in [language], its files in [files].
Future<void> start(
  WidgetTester tester,
  HostPlatform platform,
  MemoryDataFiles files, {
  SaveCopy? copy,
  LanguageChoice language = LanguageChoice.en,
  MemoryLogSink? sink,
}) async {
  tester.view.physicalSize = const Size(1280, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final s = await tester.runAsync(() async {
    final repo = LogRepository(
      sink: sink ?? MemoryLogSink(),
      durability: StorageDurability.localFile,
      location: 'test',
    );
    final report = await repo.open();
    return servicesFor(
      dev,
      platform,
      repo,
      report: report,
      files: files,
      saveCopy: copy,
    );
  });
  final c = AppearanceController(
    MemoryAppearanceStore(),
    AppearanceSettings(language: language),
  );
  await tester.pumpWidget(HumanOsApp(services: s!, appearance: c));
  await settle(tester);
}

/// A production build with an encrypted vault on a phone.
/// Returns the vault's data files once it is open.
Future<MemoryDataFiles Function()> startEncrypted(
  WidgetTester tester,
  Disk disk,
  SaveCopy copy,
) async {
  MemoryDataFiles? linked;
  tester.view.physicalSize = const Size(1280, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final gate = await tester.runAsync(() async {
    final vault = EncryptedVault(
      raw: disk.raw,
      location: 'test vault',
      newKdf: cheap,
      derive: deriveInline,
      filesFor: (sink) => linked = LinkedFiles(disk.raw, sink),
    );
    return VaultGate(
      vault: vault,
      inspection: await vault.inspect(),
      open: (o) => servicesFor(
        prod,
        HostPlatform.android,
        o.repository,
        reason: StorageReason.saving,
        report: o.report,
        files: o.files,
        saveCopy: copy,
      ),
      memoryOnly: (reason, {detail}) async {
        final r = inMemoryRepository();
        await r.open();
        return servicesFor(
          prod,
          HostPlatform.android,
          r,
          reason: reason,
          detail: detail,
        );
      },
    );
  });
  await tester.pumpWidget(HumanOsApp(gate: gate));
  await settle(tester);
  return () => linked!;
}

/// Opens Settings over Today and goes Back: the card's answer and the
/// "Save a copy" under it go (U058).
Future<void> settingsAndBack(WidgetTester tester) async {
  await tapKey(tester, 'open-settings');
  expect(find.byKey(const ValueKey('screen-settings')), findsOneWidget);
  Navigator.of(tester.element(find.byKey(const ValueKey('screen-settings'))))
      .pop();
  await settle(tester);
}

Finder byKey(String key) => find.byKey(ValueKey(key));

void main() {
  for (final (choice, lang) in const [
    (LanguageChoice.en, AppLang.en),
    (LanguageChoice.tr, AppLang.tr),
  ]) {
    final s = S(lang);
    final name = lang.name;

    testWidgets('$name phone: a backup, Settings and Back: the copy under the '
        'answer went, the listed backup has its own, with the same warning', (
      tester,
    ) async {
      final copy = FakeSaveCopy();
      final files = MemoryDataFiles();
      await start(
        tester,
        HostPlatform.android,
        files,
        copy: copy,
        language: choice,
      );
      expect(byKey('backups-copy-warning'), findsNothing, reason: 'no list');
      await tapKey(tester, 'create-backup');
      expect(message(tester), '${s.savedInApp} ${s.copyNotEncrypted}');
      final file = files.files.keys.single;
      final backup = file.substring('backup/'.length);

      await settingsAndBack(tester);
      expect(byKey('data-message'), findsNothing, reason: 'the answer went');
      expect(byKey('data-save-copy'), findsNothing, reason: 'with its copy');
      // Since U060 the warning names the rows marked not encrypted only.
      expect(
        tester.widget<Text>(byKey('backups-copy-warning')).data,
        s.backupsPlainWarning,
      );
      final button = byKey('copy-$backup');
      expect(
        find.descendant(of: button, matching: find.text(s.saveCopy)),
        findsOneWidget,
      );

      await tapKey(tester, 'copy-$backup');
      expect(copy.saved.single.fileName, backup);
      expect(copy.saved.single.text, files.files[file]);
      expect(copy.saved.single.mimeType, 'application/json');
      expect(message(tester), s.copySaved(backup));
      expect(files.files.keys, [file], reason: 'nothing else written');
    });

    testWidgets('$name phone: a cancelled dialog changes nothing; a backup '
        'that cannot be read says so', (tester) async {
      final copy = FakeSaveCopy(accept: false);
      final files = UnreadableFiles();
      await start(
        tester,
        HostPlatform.ios,
        files,
        copy: copy,
        language: choice,
      );
      await tapKey(tester, 'create-backup');
      await settingsAndBack(tester);
      final backup = files.files.keys.single.substring('backup/'.length);
      await tapKey(tester, 'copy-$backup');
      expect(copy.saved, isEmpty);
      expect(byKey('data-message'), findsNothing, reason: 'nothing said');

      files.unreadable = true;
      await tapKey(tester, 'copy-$backup');
      expect(copy.saved, isEmpty);
      expect(message(tester), s.dataFileFailed('FileSystemException'));
    });
  }

  testWidgets('phone: after a restore a listed backup cannot be copied (its '
      'answer, the only word on the previous data file, stays)', (
    tester,
  ) async {
    final copy = FakeSaveCopy();
    final sink = MemoryLogSink();
    final files = MemoryDataFiles();
    files.files['backup/b.hhosbackup.json'] = await backupMadeElsewhere(tester);
    files.times['backup/b.hhosbackup.json'] = DateTime.utc(2026, 10, 7);
    await start(tester, HostPlatform.android, files, copy: copy, sink: sink);
    files.vaultText = sink.text;
    final button = byKey('copy-b.hhosbackup.json');
    expect(tester.widget<TextButton>(button).onPressed, isNotNull);
    await tapKey(tester, 'restore-b.hhosbackup.json');
    await tapKey(tester, 'confirm-restore');
    final words = message(tester);
    expect(words, contains('The previous data file was kept at'));
    expect(tester.widget<TextButton>(button).onPressed, isNull);
    expect(message(tester), words);
  });

  testWidgets('desktop: a listed backup offers no copy and no warning (its '
      'place is a folder the person can open)', (tester) async {
    final files = MemoryDataFiles();
    await start(tester, HostPlatform.linux, files);
    await tapKey(tester, 'create-backup');
    final backup = files.files.keys.single.substring('backup/'.length);
    expect(byKey('check-$backup'), findsOneWidget);
    expect(byKey('copy-$backup'), findsNothing);
    expect(byKey('backups-copy-warning'), findsNothing);
  });

  testWidgets('phone, encrypted vault: the copy is the encrypted backup as '
      'kept, with no not-encrypted warning', (tester) async {
    final copy = FakeSaveCopy();
    final disk = Disk();
    final files = await startEncrypted(tester, disk, copy);
    await createThroughGate(tester);
    await tapKey(tester, 'create-backup');
    expect(message(tester), S(AppLang.en).savedInApp);
    await settingsAndBack(tester);
    final row = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('copy-'),
    );
    expect(row, findsOneWidget);
    expect(byKey('backups-copy-warning'), findsNothing);
    final key = (tester.widget(row).key! as ValueKey<String>).value;
    await tapKey(tester, key);
    final saved = copy.saved.single;
    expect(saved.fileName, key.substring('copy-'.length));
    expect(saved.text, files().files.values.single, reason: 'as kept');
    expect(stageRestore(saved.text).encrypted, isTrue);
  });

  test('the words judge nothing', () {
    for (final lang in AppLang.values) {
      final s = S(lang);
      for (final w in [s.saveCopy, s.copyNotEncrypted, s.copySaved('x')]) {
        expect(interpretive.hasMatch(w), isFalse, reason: w);
        expect(judged.hasMatch(w), isFalse, reason: w);
      }
    }
  });
}
