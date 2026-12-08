// S002 (G-33 second slice): Settings > Rotate the key, while the encrypted
// vault is open. The current passphrase is checked first, a new recovery
// key is shown once and two of its groups typed back, then every record is
// sealed again. EN and TR at 320x640 with 1x and 2x text: every line whole;
// no judging colours; what a screen reader hears (Ear). Shown only where an
// encrypted vault is open. Synthetic data only; cheap Argon2id.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/app_services.dart';
import 'package:human_health_os/src/app/bootstrap.dart';
import 'package:human_health_os/src/config/app_config.dart';
import 'package:human_health_os/src/core/capabilities.dart';
import 'package:human_health_os/src/data/crypto/recovery_key.dart';
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';
import 'package:human_health_os/src/domain/ports/storage_status.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f006_vault_gate_test.dart' show cheap, dev, pass, prod, settle;
import 's001_change_passphrase_test.dart'
    show expectWhole, openSettings, recoveryKey, reveal;
import 'said_again.dart';
import 'u051_word_floor_test.dart' show findWritten;

const _screen = 'screen-rotate-key';

/// An open encrypted vault on a memory sink with one weight, and the app's
/// services for it.
Future<(MemoryLogSink, EncryptedVault, OpenedVault, AppServices)>
encrypted() async {
  final raw = MemoryLogSink();
  final vault = EncryptedVault(raw: raw, location: 'test vault', newKdf: cheap);
  final o = await vault.create(passphrase: pass, recoveryKey: recoveryKey);
  final services = await servicesFor(
    prod,
    HostPlatform.linux,
    o.repository,
    reason: StorageReason.saving,
    report: o.report,
    changePassphrase: o.changePassphrase,
    rotateKey: o.rotateKey,
  );
  await services.heartbeat.recordWeightKg(
    profileId: services.self.id,
    input: '71,4',
  );
  return (raw, vault, o, services);
}

Future<void> openRotate(WidgetTester tester) async {
  await tester.tap(
    await reveal(tester, 'screen-settings', 'settings-rotate-key'),
  );
  await settle(tester);
  expect(find.byKey(const ValueKey(_screen)), findsOneWidget);
}

Future<void> fill(WidgetTester tester, String key, String text) async {
  await tester.enterText(await reveal(tester, _screen, key), text);
  await tester.pump();
}

Future<void> press(WidgetTester tester, String key) async {
  await tester.tap(await reveal(tester, _screen, key));
  await settle(tester);
  await settle(tester);
}

/// The two group numbers asked for, from the fields on screen.
List<int> askedGroups(WidgetTester tester) => [
  for (final e
      in find
          .byWidgetPredicate(
            (w) =>
                w.key is ValueKey<String> &&
                (w.key! as ValueKey<String>).value.startsWith(
                  'rk-confirm-group-',
                ),
          )
          .evaluate())
    int.parse(
      (e.widget.key! as ValueKey<String>).value.substring(
        'rk-confirm-group-'.length,
      ),
    ),
];

Future<String> shownKey(WidgetTester tester) async => tester
    .widget<SelectableText>(await reveal(tester, _screen, 'rk-recovery-key'))
    .data!;

/// [key]'s text is drawn whole, in the page's ordinary text colour.
Future<void> expectPlain(WidgetTester tester, String key, String text) async {
  final f = await reveal(tester, _screen, key);
  expect(
    find.descendant(of: f, matching: findWritten(text), matchRoot: true),
    findsOneWidget,
  );
  expectWhole(tester, f);
  final rich = tester.widget<RichText>(
    find.descendant(of: f, matching: find.byType(RichText)).first,
  );
  final scheme = Theme.of(tester.element(f)).colorScheme;
  expect(rich.text.style?.color, isNot(scheme.error), reason: 'no judging');
}

void main() {
  group('S002 where the entry is shown', () {
    testWidgets('an open encrypted vault: shown under the passphrase, with '
        'one plain line about older copies', (tester) async {
      final (_, _, _, services) = (await tester.runAsync(encrypted))!;
      expect(services.rotateKey, isNotNull);
      await openSettings(tester, services);
      final f = await reveal(tester, 'screen-settings', 'settings-rotate-key');
      expect(
        find.descendant(of: f, matching: find.text('Rotate the key')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: f,
          matching: findWritten(const S(AppLang.en).rotateKeyEntryHint),
        ),
        findsOneWidget,
      );
      expect(tester.getSize(f).height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
    });

    testWidgets('development build and memory-only session: not shown, even '
        'if a rotation were handed in', (tester) async {
      final (_, _, o, _) = (await tester.runAsync(encrypted))!;
      final services = await tester.runAsync(() async {
        final repo = LogRepository(
          sink: MemoryLogSink(),
          durability: StorageDurability.localFile,
          location: 'dev log',
        );
        await repo.open();
        return servicesFor(
          dev,
          HostPlatform.linux,
          repo,
          changePassphrase: o.changePassphrase,
          rotateKey: o.rotateKey,
        );
      });
      expect(services!.rotateKey, isNull);
      final memory = await tester.runAsync(() async {
        final repo = inMemoryRepository();
        await repo.open();
        return servicesFor(
          prod,
          HostPlatform.web,
          repo,
          rotateKey: o.rotateKey,
        );
      });
      expect(memory!.rotateKey, isNull);
      await openSettings(tester, services);
      await reveal(tester, 'screen-settings', 'set-lock-hidden');
      expect(find.byKey(const ValueKey('settings-rotate-key')), findsNothing);
    });
  });

  test(
    'the app start: offered after the vault gate opens the vault (real '
    'files); the rotation keeps the records and the sealed display '
    'preferences; not in a memory-only session or a development build',
    () async {
      final dir = await Directory.systemTemp.createTemp('hhos-s002r-');
      addTearDown(() => dir.delete(recursive: true));
      final env = {'HHOS_DATA_DIR': dir.path, 'HOME': dir.path};
      const staging = AppConfig(
        profile: BuildProfile.staging,
        version: '0.1.0+1',
        sourceRevision: 'test',
      );
      final startup = await startApp(staging, HostPlatform.linux, env: env);
      final gate = startup.gate!;
      final opened = await gate.vault.create(
        passphrase: pass,
        recoveryKey: recoveryKey,
      );
      final services = await gate.open(opened);
      expect(services.rotateKey, isNotNull);
      await opened.preferences!.save(
        const AppearanceSettings(language: LanguageChoice.tr),
      );
      await services.heartbeat.recordWeightKg(
        profileId: services.self.id,
        input: '71,4',
      );
      final vaultFile = File(opened.repository.description.location);
      final before = await vaultFile.readAsString();
      final key = newRecoveryKey();
      await services.rotateKey!.rotate(current: pass, recoveryKey: key);
      expect(await vaultFile.readAsString(), isNot(before));
      expect(
        dir.listSync().where((e) => e.path.endsWith('.tmp')),
        isEmpty,
        reason: 'no temporary file left',
      );
      await services.closeVault!();
      final again = await gate.vault.unlock(pass);
      expect(await again.repository.records(services.self.id), hasLength(1));
      expect(again.report.warnings, isEmpty);
      expect(
        (await again.preferences!.load()).language,
        LanguageChoice.tr,
        reason: 'sealed again under the new key',
      );
      again.sink.close();
      await again.sink.lockReleased;
      final byKey = await gate.vault.recover(
        recoveryKey: key,
        newPassphrase: 'Başka uzun bir parola',
      );
      expect(await byKey.repository.records(services.self.id), hasLength(1));
      byKey.sink.close();
      await byKey.sink.lockReleased;
      final memory = await gate.memoryOnly(StorageReason.sessionOnly);
      expect(memory.rotateKey, isNull);

      final devStart = await startApp(dev, HostPlatform.linux, env: env);
      expect(devStart.services!.rotateKey, isNull);
    },
  );

  for (final (language, lang) in [
    (LanguageChoice.en, AppLang.en),
    (LanguageChoice.tr, AppLang.tr),
  ]) {
    final s = S(lang);
    for (final scale in [1.0, 2.0]) {
      testWidgets('${lang.name} 320x640 ${scale}x: the passphrase is checked, '
          'the new key shown and checked, every record sealed again; every '
          'line whole and plain', (tester) async {
        final (raw, vault, _, services) = (await tester.runAsync(encrypted))!;
        await openSettings(
          tester,
          services,
          language: language,
          textScale: scale,
        );
        await openRotate(tester);
        await expectPlain(tester, 'rk-intro', s.rotateKeyIntro);

        // Empty, then wrong: nothing written, the field emptied.
        await press(tester, 'rk-continue');
        expect(find.text(s.changePassCurrentEmpty), findsOneWidget);
        final before = raw.text;
        await fill(tester, 'rk-current', 'Bu doğru parola değil');
        await press(tester, 'rk-continue');
        final wrong = find.text(s.changePassWrongCurrent);
        expect(wrong, findsOneWidget);
        expectWhole(tester, wrong);
        expect(raw.text, before);
        expect(find.byKey(const ValueKey('rk-recovery-key')), findsNothing);

        // Right: a new recovery key, shown once.
        await fill(tester, 'rk-current', pass);
        await press(tester, 'rk-continue');
        final key = await shownKey(tester);
        expect(normalizeRecoveryKey(key), key);
        expect(key, isNot(recoveryKey));
        expect(raw.text, before, reason: 'nothing written yet');
        await expectPlain(tester, 'rk-key-body', s.rotateKeyNewBody);
        await press(tester, 'rk-key-written');

        // A wrong group: said, nothing written; then the right ones.
        final groups = askedGroups(tester);
        expect(groups, hasLength(2));
        final parts = key.split('-');
        await fill(tester, 'rk-confirm-group-${groups[0]}', 'ZZZZ');
        await fill(
          tester,
          'rk-confirm-group-${groups[1]}',
          parts[groups[1] - 1],
        );
        await press(tester, 'rk-rotate');
        expect(find.text(s.confirmGroupWrong(groups[0])), findsOneWidget);
        expect(raw.text, before);
        await fill(
          tester,
          'rk-confirm-group-${groups[0]}',
          parts[groups[0] - 1].toLowerCase(),
        );
        await press(tester, 'rk-rotate');
        await settle(tester);

        await expectPlain(tester, 'rk-done-title', s.rotateKeyDoneTitle);
        await expectPlain(tester, 'rk-done-body', s.rotateKeyDoneBody);
        await expectPlain(tester, 'rk-older-copies', s.rotateKeyOlderCopies);
        expect(find.byKey(const ValueKey('rk-recovery-key')), findsNothing);
        expect(raw.text, isNot(before));

        await tester.runAsync(() async {
          final again = await vault.unlock(pass);
          expect(again.report.warnings, isEmpty);
          expect(
            await again.repository.records(services.self.id),
            hasLength(1),
          );
          await expectLater(
            vault.recover(
              recoveryKey: recoveryKey,
              newPassphrase: 'Başka uzun bir parola',
            ),
            throwsA(anything),
          );
          final byNew = await vault.recover(
            recoveryKey: key,
            newPassphrase: 'Başka uzun bir parola',
          );
          expect(
            await byNew.repository.records(services.self.id),
            hasLength(1),
          );
        });

        final done = await reveal(tester, _screen, 'rk-done');
        expect(tester.getSize(done).height, greaterThanOrEqualTo(48));
        await tester.tap(done);
        await settle(tester);
        expect(find.byKey(const ValueKey('screen-settings')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('${lang.name}: a refusal once the session stopped writing is '
        'said once by the screen reader, again on a second try, in plain '
        'colours; the outcome is said once (Ear)', (tester) async {
      final semantics = tester.ensureSemantics();
      announcing(tester, false);
      final (raw, _, o, services) = (await tester.runAsync(encrypted))!;
      await openSettings(tester, services, language: language);
      await openRotate(tester);
      final ear = Ear(tester);
      await fill(tester, 'rk-current', pass);
      await press(tester, 'rk-continue');
      final key = await shownKey(tester);
      await press(tester, 'rk-key-written');
      final parts = key.split('-');
      for (final g in askedGroups(tester)) {
        await fill(tester, 'rk-confirm-group-$g', parts[g - 1]);
      }
      ear.said();

      // The import switch (or a restore) stopped this session's writes.
      o.repository.lock('VAULT_REPLACED');
      final before = raw.text;
      await press(tester, 'rk-rotate');
      final refusal = s.rotateKeyRefused('VAULT_REPLACED');
      expectSaidOnce(ear.said(), refusal, viaAnnounce: false, why: 'refused');
      await expectPlain(tester, 'rk-message', refusal);
      expect(raw.text, before);
      await press(tester, 'rk-rotate');
      expectSaidOnce(
        ear.said(),
        refusal,
        viaAnnounce: false,
        why: 'refused again',
      );
      semantics.dispose();
    });

    testWidgets('${lang.name}: the done title is said once; the page is '
        'headed in the language chosen, no English left in TR (Ear)', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      announcing(tester, false);
      final (_, _, _, services) = (await tester.runAsync(encrypted))!;
      await openSettings(tester, services, language: language);
      await openRotate(tester);
      if (lang == AppLang.tr) {
        for (final en in ['Rotate the key', 'Continue', 'Current passphrase']) {
          expect(find.text(en), findsNothing, reason: en);
        }
        expect(find.byTooltip(s.showPassphrase), findsOneWidget);
      }
      final ear = Ear(tester);
      await fill(tester, 'rk-current', pass);
      await press(tester, 'rk-continue');
      final heading = tester.getSemantics(
        await reveal(tester, _screen, 'rk-key-title'),
      );
      expect(heading.label, contains(s.rotateKeyNewTitle));
      expect(heading.flagsCollection.isHeader, isTrue);
      final key = await shownKey(tester);
      await press(tester, 'rk-key-written');
      final parts = key.split('-');
      for (final g in askedGroups(tester)) {
        await fill(tester, 'rk-confirm-group-$g', parts[g - 1]);
      }
      ear.said();
      await press(tester, 'rk-rotate');
      await settle(tester);
      expectSaidOnce(
        ear.said(),
        s.rotateKeyDoneTitle,
        viaAnnounce: false,
        why: 'done',
      );
      semantics.dispose();
    });
  }
}
