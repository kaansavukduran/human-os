// U059 review: "Save a copy" per listed backup in an encrypted vault.
//
// The encrypted vault's backups are listed from the same folder a
// development build of the same app keeps its plain backups in (one data
// folder per app on a phone; the vault is a different file in it). U059's
// per-backup copy assumed every listed backup of an encrypted vault is
// encrypted and showed no warning there, so a plain development backup
// left in that folder was copied out by a staging or production build
// without a word. Such a backup is now refused in words before the save
// dialog opens (nothing is copied); the vault's own encrypted backups are
// copied as kept. EN and TR. Fails on the U059 code. Synthetic data only.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/app/bootstrap.dart';
import 'package:human_health_os/src/app/human_os_app.dart';
import 'package:human_health_os/src/core/capabilities.dart';
import 'package:human_health_os/src/data/backup/backup_bundle.dart';
import 'package:human_health_os/src/data/backup/data_files.dart';
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/data/local/vault_envelope.dart';
import 'package:human_health_os/src/domain/ports/storage_status.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f005_your_data_test.dart'
    show backupMadeElsewhere, message, settle, tapKey;
import 'f006_vault_gate_test.dart'
    show Disk, LinkedFiles, cheap, createThroughGate, prod;
import 'm002_save_copy_test.dart' show FakeSaveCopy;
import 'u059_backup_copy_test.dart' show settingsAndBack;

/// A production build with a new encrypted vault on a phone, in
/// [language]; returns the vault's data files once it is open.
Future<MemoryDataFiles Function()> startEncrypted(
  WidgetTester tester,
  FakeSaveCopy copy,
  LanguageChoice language,
) async {
  final disk = Disk();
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
        return servicesFor(prod, HostPlatform.android, r, reason: reason);
      },
    );
  });
  final c = AppearanceController(
    MemoryAppearanceStore(),
    AppearanceSettings(language: language),
  );
  await tester.pumpWidget(HumanOsApp(gate: gate, appearance: c));
  await settle(tester);
  await createThroughGate(tester);
  return () => linked!;
}

void main() {
  for (final (choice, lang) in const [
    (LanguageChoice.en, AppLang.en),
    (LanguageChoice.tr, AppLang.tr),
  ]) {
    final s = S(lang);

    testWidgets('${lang.name} phone, encrypted vault: a plain development '
        'backup in the list is not copied out; the vault\'s own is', (
      tester,
    ) async {
      final copy = FakeSaveCopy();
      final files = await startEncrypted(tester, copy, choice);
      final plain = await backupMadeElsewhere(tester);
      expect(stageRestore(plain).encrypted, isFalse);
      files().files['backup/dev.hhosbackup.json'] = plain;
      files().times['backup/dev.hhosbackup.json'] = DateTime.utc(2026, 1, 1);
      // A backup of the vault itself; the list is read again with it.
      await tapKey(tester, 'create-backup');
      await settingsAndBack(tester);
      final own = files().files.keys
          .where((k) => k != 'backup/dev.hhosbackup.json')
          .single
          .substring('backup/'.length);

      await tapKey(tester, 'copy-dev.hhosbackup.json');
      expect(copy.saved, isEmpty, reason: 'nothing plain leaves the app');
      expect(message(tester), s.copyRefusedNotEncrypted);

      await tapKey(tester, 'copy-$own');
      expect(copy.saved.single.fileName, own);
      expect(stageRestore(copy.saved.single.text).encrypted, isTrue);
      expect(message(tester), s.copySaved(own));
    });
  }
}
