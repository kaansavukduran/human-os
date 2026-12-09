// S006 (S005 review, gap low): leaving the rotation after the new recovery
// key was shown writes nothing, and the old recovery key still opens the
// vault: "Back" on the key step, leaving the page from the confirm step,
// and the app lock while the key is on screen. Synthetic data only; cheap
// Argon2id.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/app_services.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/app/bootstrap.dart';
import 'package:human_health_os/src/app/human_os_app.dart';
import 'package:human_health_os/src/core/capabilities.dart';
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/data/local/sealed_preferences.dart';
import 'package:human_health_os/src/domain/ports/storage_status.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart'
    show MemoryAppearanceStore;
import 'package:human_health_os/src/features/vault/vault_gate_screen.dart';
import 'package:human_health_os/src/navigation/app_shell.dart'
    show openSettingsOn;

import 'f006_vault_gate_test.dart'
    show cheap, createThroughGate, pass, prod, settle;
import 'f006s2_app_lock_test.dart' show LockDisk, closeApp;
import 's001_change_passphrase_test.dart'
    show openSettings, recoveryKey, reveal;
import 's005_rotate_key_test.dart'
    show encrypted, fill, openRotate, press, shownKey;

/// The vault [text] opens with [key] (the recovery key) on a copy, so the
/// check itself writes nothing to the vault under test. Returns how many
/// weights it holds.
Future<int> recordsByRecoveryKey(String text, String key, String self) async {
  final copy = EncryptedVault(
    raw: MemoryLogSink()..text = text,
    location: 'copy',
    newKdf: cheap,
  );
  final o = await copy.recover(
    recoveryKey: key,
    newPassphrase: 'Kopya için uzun bir parola',
  );
  expect(o.report.warnings, isEmpty);
  return (await o.repository.records(self)).length;
}

void main() {
  testWidgets('"Back" on the key step, then leaving the page from the '
      'confirm step: nothing written, neither shown key opens the vault, the '
      'old recovery key still does', (tester) async {
    final (raw, _, _, services) = (await tester.runAsync(encrypted))!;
    final before = raw.text;
    await openSettings(tester, services);
    await openRotate(tester);

    await fill(tester, 'rk-current', pass);
    await press(tester, 'rk-continue');
    final first = await shownKey(tester);
    await press(tester, 'rk-back');
    expect(find.byKey(const ValueKey('rk-recovery-key')), findsNothing);
    expect(find.byKey(const ValueKey('rk-current')), findsOneWidget);
    expect(raw.text, before, reason: 'Back writes nothing');

    await fill(tester, 'rk-current', pass);
    await press(tester, 'rk-continue');
    final second = await shownKey(tester);
    expect(second, isNot(first), reason: 'a dropped key is never shown again');
    await press(tester, 'rk-key-written');
    expect(find.byKey(const ValueKey('rk-rotate')), findsOneWidget);
    await tester.pageBack();
    await settle(tester);
    expect(find.byKey(const ValueKey('screen-rotate-key')), findsNothing);
    expect(find.byKey(const ValueKey('screen-settings')), findsOneWidget);
    expect(raw.text, before, reason: 'leaving the page writes nothing');

    await tester.runAsync(() async {
      final self = services.self.id;
      expect(await recordsByRecoveryKey(raw.text!, recoveryKey, self), 1);
      for (final shown in [first, second]) {
        await expectLater(
          recordsByRecoveryKey(raw.text!, shown, self),
          throwsA(anything),
          reason: 'a key shown but never confirmed opens nothing',
        );
      }
    });
    expect(tester.takeException(), isNull);
  });

  testWidgets('the app lock while the new key is on screen: the vault '
      'closes, nothing is written, the old recovery key still opens it', (
    tester,
  ) async {
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    tester.view.physicalSize = const Size(1280, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final disk = LockDisk();
    final opened = <AppServices>[];
    final gate = (await tester.runAsync(() async {
      final vault = EncryptedVault(
        raw: disk.raw,
        location: 'test vault',
        newKdf: cheap,
        preferencesFor: (sink) => SealedAppearanceStore(
          sink: sink,
          read: () async => disk.prefs,
          write: (t) async => disk.prefs = t,
        ),
      );
      return VaultGate(
        vault: vault,
        inspection: await vault.inspect(),
        open: (o) async {
          disk.opened.add(o);
          final s = await servicesFor(
            prod,
            HostPlatform.linux,
            o.repository,
            reason: StorageReason.saving,
            report: o.report,
            preferences: o.preferences,
            changePassphrase: o.changePassphrase,
            rotateKey: o.rotateKey,
          );
          opened.add(s);
          return s;
        },
        memoryOnly: (reason, {detail}) async {
          final r = inMemoryRepository();
          await r.open();
          return servicesFor(prod, HostPlatform.linux, r, reason: reason);
        },
      );
    }))!;
    final c = AppearanceController(MemoryAppearanceStore());
    await tester.pumpWidget(HumanOsApp(gate: gate, appearance: c));
    await settle(tester);
    final oldKey = await createThroughGate(tester);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await settle(tester);
    final services = opened.single;
    expect(services.rotateKey, isNotNull);
    await services.heartbeat.recordWeightKg(
      profileId: services.self.id,
      input: '71,4',
    );
    await c.update(c.value.copyWith(lockWhenHidden: true));
    await tester.pump();

    openSettingsOn(
      tester.state<NavigatorState>(find.byType(Navigator).first),
      null,
      services,
    );
    await settle(tester);
    await openRotate(tester);
    await fill(tester, 'rk-current', pass);
    await press(tester, 'rk-continue');
    final shown = await shownKey(tester);
    final before = disk.raw.text;

    // Hidden for longer than the grace period: the app locks.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await settle(tester);

    expect(find.byKey(const ValueKey('vault-gate-unlock')), findsOneWidget);
    expect(find.byKey(const ValueKey('screen-rotate-key')), findsNothing);
    expect(find.text(shown), findsNothing, reason: 'the key is gone');
    expect(disk.opened.single.sink.isClosed, isTrue);
    expect(disk.raw.text, before, reason: 'the lock writes nothing');

    await tester.runAsync(() async {
      final self = services.self.id;
      expect(await recordsByRecoveryKey(disk.raw.text!, oldKey, self), 1);
      await expectLater(
        recordsByRecoveryKey(disk.raw.text!, shown, self),
        throwsA(anything),
      );
    });
    await closeApp(tester);
  });
}
