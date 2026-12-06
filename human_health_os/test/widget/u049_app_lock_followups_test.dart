// U049 (U048 review U-3 and U-5).
// (a) U-3: clearing the snack bars throws during the app lock. Before
//     U049 the messenger kept its snack bars, and a queued one ("Show on
//     Timeline") appeared on the gate and, after the next unlock, on the
//     new shell. The messenger now goes with the closed shell, so no snack
//     bar is left anywhere. The throw is injected through the debug-only
//     `debugAppLockStepFault`.
// (b) U-5: detaching the preference store throws during the app lock, and
//     the next session is memory only ("Continue without saving"). Before
//     U049 the closed vault's sealed store stayed attached and every change
//     failed to save. The session now keeps choices in a memory store:
//     changes are kept, the sealed file is not touched, and no other file
//     (no plaintext) is written.
// EN and TR. Synthetic data only; cheap Argon2id; a lock in memory.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/human_os_app.dart';
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/sealed_preferences.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';

import '../data/open_handles.dart';
import 'f006_vault_gate_test.dart' show settle, tapKey;
import 'p001_app_lock_close_test.dart' show ThrowingAppearance;
import 's002_vault_in_use_test.dart' show FakeLock, byKey, existingVault;
import 'u047_gate_waits_for_close_test.dart' show unlock;
import 'u048_app_lock_steps_test.dart'
    show drive, gateWithPrefs, lockNow, waitFor;

/// Every file under [dir] with its bytes.
Map<String, List<int>> filesIn(Directory dir) => {
  for (final f in dir.listSync(recursive: true).whereType<File>())
    f.path: f.readAsBytesSync(),
};

void main() {
  const langs = [
    (LanguageChoice.en, AppLang.en),
    (LanguageChoice.tr, AppLang.tr),
  ];
  for (final (choice, lang) in langs) {
    testWidgets('${lang.name}: clearing the snack bars throws during the '
        'app lock: no snack bar shows on the gate or after the next '
        'unlock', (tester) async {
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      addTearDown(() => debugAppLockStepFault = null);
      tester.view.physicalSize = const Size(1280, 2600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final s = S(lang);
      final lock = FakeLock();
      final raw = (await tester.runAsync(existingVault))!;
      final c = AppearanceController(
        MemoryAppearanceStore(),
        AppearanceSettings(language: choice),
      );
      final dir = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('u049_snack_'),
      ))!;
      addTearDown(() => dir.deleteSync(recursive: true));
      final opened = <OpenedVault>[];
      final g = await tester.runAsync(
        () => gateWithPrefs(raw, lock, dir, opened),
      );
      await tester.pumpWidget(HumanOsApp(gate: g, appearance: c));
      await settle(tester);
      await unlock(tester);

      // A snack bar with an action, as "Show on Timeline" is, that stays
      // longer than the test runs.
      var acted = 0;
      ScaffoldMessenger.of(tester.element(byKey('screen-today'))).showSnackBar(
        SnackBar(
          content: const Text('SYNTHETIC saved'),
          duration: const Duration(minutes: 10),
          action: SnackBarAction(
            label: 'SYNTHETIC show',
            onPressed: () => acted++,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('SYNTHETIC saved'), findsOneWidget);

      var threw = false;
      debugAppLockStepFault = (step) {
        if (step == 'snack_bars') {
          threw = true;
          throw StateError('injected: snack_bars');
        }
      };
      await lockNow(tester, c);
      await tester.pumpAndSettle();
      expect(threw, isTrue, reason: 'the injected throw happened');
      expect(lock.heldHere, isFalse, reason: 'the vault closed');
      expect(byKey('vault-gate-unlock').hitTestable(), findsOneWidget);
      expect(find.byType(SnackBar, skipOffstage: false), findsNothing);
      expect(find.text('SYNTHETIC saved', skipOffstage: false), findsNothing);
      expect(find.text(s.inUseTitle), findsNothing);
      debugAppLockStepFault = null;

      // Nor on the new shell after the next unlock.
      await unlock(tester);
      await tester.pumpAndSettle();
      // The new shell adopts the new vault's preferences file: real file
      // work, which runs only while real time passes. Let it finish, so no
      // read or write of it is left open when the test ends (W001: on
      // Windows an open file cannot be deleted).
      expect(opened, hasLength(2));
      final second = opened.last.preferences!;
      await waitFor(
        tester,
        () =>
            identical(c.store, second) &&
            second.state != SealedPreferencesState.unknown,
      );
      expect(
        identical(c.store, second),
        isTrue,
        reason: "the second vault's store was adopted",
      );
      expect(second.state, SealedPreferencesState.readable);
      await drive(tester, c.pendingSaves);
      expect(find.byType(SnackBar, skipOffstage: false), findsNothing);
      expect(find.text('SYNTHETIC show', skipOffstage: false), findsNothing);
      expect(acted, 0);

      // A snack bar shown in the new shell still works.
      ScaffoldMessenger.of(tester.element(byKey('screen-today')))
          .showSnackBar(const SnackBar(content: Text('SYNTHETIC again')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('SYNTHETIC again'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      expect(
        openHandlesUnder(dir) ?? const <String>[],
        isEmpty,
        reason: 'no file of the folder is left open',
      );
    });

    testWidgets('${lang.name}: detaching the preference store throws during '
        'the app lock, then "Continue without saving": the session keeps '
        'choices in memory, saves do not fail, and nothing is written', (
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
      final lock = FakeLock();
      final raw = (await tester.runAsync(existingVault))!;
      final c = ThrowingAppearance(
        MemoryAppearanceStore(),
        AppearanceSettings(language: choice),
        where: 'detachStore',
      );
      final opened = <OpenedVault>[];
      final dir = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('u049_prefs_'),
      ))!;
      addTearDown(() => dir.deleteSync(recursive: true));
      final g = await tester.runAsync(
        () => gateWithPrefs(raw, lock, dir, opened),
      );
      await tester.pumpWidget(HumanOsApp(gate: g, appearance: c));
      await settle(tester);

      await unlock(tester);
      final sealed = opened.single.preferences!;
      await waitFor(tester, () => identical(c.store, sealed));
      await drive(tester, c.pendingSaves);

      c.armed = true;
      await lockNow(tester, c);
      c.armed = false;
      expect(lock.heldHere, isFalse, reason: 'the vault closed');
      expect(
        identical(c.store, sealed),
        isTrue,
        reason: 'the injected detach failure left the closed store attached',
      );
      final before = (await tester.runAsync(() async => filesIn(dir)))!;
      expect(before, isNotEmpty, reason: 'the sealed preferences file');

      // "Continue without saving": a memory-only session.
      await tapKey(tester, 'gate-memory-only');
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await settle(tester);
      expect(byKey('screen-today'), findsOneWidget);
      expect(c.store, isA<MemoryAppearanceStore>());
      expect(c.store, isNot(isA<SealedAppearanceStore>()));
      expect(c.store.persistent, isFalse);

      await drive(tester, c.update(c.value.copyWith(highContrast: true)));
      expect(c.saveFailed, isFalse, reason: 'kept for this session');
      expect(c.value.highContrast, isTrue);
      expect(c.value.language, choice);
      final after = (await tester.runAsync(() async => filesIn(dir)))!;
      expect(after.keys, before.keys, reason: 'no new file');
      for (final k in before.keys) {
        expect(after[k], before[k], reason: 'the sealed file is unchanged');
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      expect(
        openHandlesUnder(dir) ?? const <String>[],
        isEmpty,
        reason: 'no file of the folder is left open',
      );
    });
  }
}
