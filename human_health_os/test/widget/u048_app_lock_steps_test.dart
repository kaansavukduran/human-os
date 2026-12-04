// U048 (P001 review P-8): an app lock step that throws leaves nothing
// above the gate and keeps the preferences right.
// (a) Closing the pages (`popUntil`) throws: the gate still covers
//     everything, because it starts a new navigator stack instead of
//     relying on the pop. The throw is injected by a pushed page whose
//     `isFirst` throws once, so `popUntil` throws before it pops anything.
// (b) Detaching the preference store throws: the sealed store of the
//     closed vault stays attached. The next unlock must still adopt the
//     new vault's store, and a later change must be saved to it. The
//     preferences are a real file beside the vault (`<vault>.prefs`, in a
//     temporary folder), not a memory store.
// EN and TR. Synthetic data only; cheap Argon2id; a lock in memory.
import 'dart:async' show unawaited;
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/app/bootstrap.dart';
import 'package:human_health_os/src/app/human_os_app.dart';
import 'package:human_health_os/src/core/capabilities.dart';
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/data/local/sealed_preferences.dart';
import 'package:human_health_os/src/data/local/storage_io.dart'
    show sealedPreferencesBeside;
import 'package:human_health_os/src/domain/ports/storage_status.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f006_vault_gate_test.dart' show cheap, prod, settle;
import 'p001_app_lock_close_test.dart' show ThrowingAppearance;
import 's002_vault_in_use_test.dart' show FakeLock, byKey, existingVault;
import 'u047_gate_waits_for_close_test.dart' show unlock;

/// A SYNTHETIC record page whose `isFirst` throws once [armed]: the app
/// lock's `popUntil` asks it first and so throws before popping anything.
class ThrowingPage extends MaterialPageRoute<void> {
  ThrowingPage()
    : super(
        builder: (_) => const Scaffold(
          key: ValueKey('u048-record-page'),
          body: Center(child: Text('SYNTHETIC record page')),
        ),
      );

  bool armed = false;
  bool threw = false;

  @override
  bool get isFirst {
    if (armed) {
      armed = false;
      threw = true;
      throw StateError('injected: pages');
    }
    return super.isFirst;
  }
}

/// A gate over [raw] whose preferences live in [prefsDir]; [opened]
/// collects what each unlock opened.
Future<VaultGate> gateWithPrefs(
  MemoryLogSink raw,
  FakeLock lock,
  Directory prefsDir,
  List<OpenedVault> opened,
) async {
  final vault = EncryptedVault(
    raw: raw,
    location: 'test vault',
    newKdf: cheap,
    lock: lock,
    preferencesFor: (sink) =>
        sealedPreferencesBeside(File('${prefsDir.path}/vault.log'), sink),
  );
  return VaultGate(
    vault: vault,
    inspection: await vault.inspect(),
    open: (o) {
      opened.add(o);
      return servicesFor(
        prod,
        HostPlatform.linux,
        o.repository,
        reason: StorageReason.saving,
        report: o.report,
        preferences: o.preferences,
      );
    },
    memoryOnly: (reason, {detail}) async {
      final r = inMemoryRepository();
      await r.open();
      return servicesFor(prod, HostPlatform.linux, r, reason: reason);
    },
  );
}

/// Lets real file work finish: real time passes, then a frame, until
/// [done] holds (at most about 5 s).
Future<void> waitFor(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
}

/// Runs [work] (which may wait for real file work) to its end: real time
/// passes and frames are pumped until it is done. Awaiting it inside
/// `runAsync` would never end when it waits for work started outside.
Future<void> drive(WidgetTester tester, Future<void> work) async {
  var done = false;
  Object? error;
  unawaited(
    work.then(
      (_) => done = true,
      onError: (Object e) {
        error = e;
        done = true;
      },
    ),
  );
  await waitFor(tester, () => done);
  expect(done, isTrue, reason: 'the work finished');
  if (error != null) throw error!;
}

/// The app lock by lock-when-hidden; the change that turns it on is saved
/// first (the store may be a file).
Future<void> lockNow(WidgetTester tester, AppearanceController c) async {
  await drive(tester, c.update(c.value.copyWith(lockWhenHidden: true)));
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  await tester.pump();
  await tester.pump(const Duration(seconds: 3));
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pump();
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pump();
}

void main() {
  const langs = [
    (LanguageChoice.en, AppLang.en),
    (LanguageChoice.tr, AppLang.tr),
  ];
  for (final (choice, lang) in langs) {
    testWidgets('${lang.name}: closing the pages throws during the app lock: '
        'no record page stays above the gate, the vault closes, and it '
        'unlocks and locks again', (tester) async {
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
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
      final opened = <OpenedVault>[];
      final dir = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('u048_pages_'),
      ))!;
      addTearDown(() => dir.deleteSync(recursive: true));
      final g = await tester.runAsync(
        () => gateWithPrefs(raw, lock, dir, opened),
      );
      await tester.pumpWidget(HumanOsApp(gate: g, appearance: c));
      await settle(tester);
      await unlock(tester);

      // A record page above the shell.
      final page = ThrowingPage();
      Navigator.of(
        tester.element(byKey('screen-today')),
        rootNavigator: true,
      ).push(page);
      await tester.pumpAndSettle();
      expect(byKey('u048-record-page'), findsOneWidget);

      page.armed = true;
      await lockNow(tester, c);
      expect(page.threw, isTrue, reason: 'the injected throw happened');
      expect(
        lock.heldHere,
        isFalse,
        reason: 'the close ran: key dropped, lock given up',
      );
      // Nothing of the closed shell is left, on stage or off.
      expect(
        find.byKey(const ValueKey('u048-record-page'), skipOffstage: false),
        findsNothing,
      );
      expect(
        find.text('SYNTHETIC record page', skipOffstage: false),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('screen-today'), skipOffstage: false),
        findsNothing,
      );
      // The gate is what is on screen and what takes a tap.
      expect(byKey('vault-gate-unlock').hitTestable(), findsOneWidget);
      expect(find.text(s.inUseTitle), findsNothing);
      expect(tester.takeException(), isNull);

      // It unlocks again, and a second lock (nothing throws) still works.
      await unlock(tester);
      expect(lock.acquired, 2);
      await lockNow(tester, c);
      expect(byKey('vault-gate-unlock').hitTestable(), findsOneWidget);
      expect(lock.heldHere, isFalse);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('${lang.name}: detaching the file-backed preference store '
        'throws during the app lock: the next unlock adopts the new vault\'s '
        'preferences and a later change is saved to them', (tester) async {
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
        () => Directory.systemTemp.createTemp('u048_prefs_'),
      ))!;
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/vault.log.prefs');
      final g = await tester.runAsync(
        () => gateWithPrefs(raw, lock, dir, opened),
      );
      await tester.pumpWidget(HumanOsApp(gate: g, appearance: c));
      await settle(tester);

      // First unlock: the vault's store is adopted and this session's
      // choices are sealed into the file.
      await unlock(tester);
      final first = opened.single.preferences!;
      await waitFor(tester, () => identical(c.store, first));
      expect(identical(c.store, first), isTrue);
      await drive(tester, c.pendingSaves);
      expect(file.existsSync(), isTrue);

      c.armed = true;
      await lockNow(tester, c);
      expect(lock.heldHere, isFalse, reason: 'the vault closed');
      expect(byKey('vault-gate-unlock'), findsOneWidget);
      c.armed = false;

      // Second unlock: the new vault's store replaces the closed one.
      await unlock(tester);
      expect(opened, hasLength(2));
      final second = opened.last.preferences!;
      await waitFor(tester, () => identical(c.store, second));
      expect(
        identical(c.store, second),
        isTrue,
        reason: 'the closed vault\'s store must not stay attached',
      );
      await drive(tester, c.pendingSaves);
      expect(c.value.lockWhenHidden, isTrue, reason: 'read from the file');

      // A later change is saved, sealed under the open vault's key.
      await drive(tester, c.update(c.value.copyWith(highContrast: true)));
      expect(c.saveFailed, isFalse);
      final reader = sealedPreferencesBeside(
        File('${dir.path}/vault.log'),
        opened.last.sink,
      );
      late AppearanceSettings saved;
      await drive(tester, reader.load().then((v) => saved = v));
      expect(reader.state, SealedPreferencesState.readable);
      expect(saved.highContrast, isTrue);
      expect(saved.language, choice);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
