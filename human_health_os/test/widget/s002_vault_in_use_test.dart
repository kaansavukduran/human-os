// S002 (G-40, D-056): the vault gate when the vault is open in another
// Human OS window. Plain words in EN and TR, whole at 320x640 with 1× and
// 2× text, no unlock and no other way in, only "Try again"; the lock is
// held while the vault is open and given up by the app lock and when the
// app closes. Synthetic data only; cheap Argon2id; a lock in memory (the
// file lock itself is tested in test/data/s002_vault_lock_test.dart).
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/app/bootstrap.dart';
import 'package:human_health_os/src/app/human_os_app.dart';
import 'package:human_health_os/src/core/capabilities.dart';
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/data/local/vault_lock.dart';
import 'package:human_health_os/src/domain/ports/storage_status.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f006_vault_gate_test.dart'
    show cheap, createThroughGate, pass, prod, settle, tapKey, type;

/// A lock in memory: [other] stands for another window holding it.
class FakeLock implements VaultLock {
  bool other = false;
  HeldFake? current;
  int acquired = 0;

  bool get heldHere => current != null && !current!.released;

  @override
  bool get heldByThisProcess => heldHere;

  @override
  Future<bool> heldElsewhere() async => other || heldHere;

  @override
  Future<HeldVaultLock> acquire() async {
    if (other || heldHere) throw const VaultInUse();
    acquired++;
    return current = HeldFake();
  }
}

class HeldFake implements HeldVaultLock {
  @override
  bool released = false;

  @override
  bool get enforced => true;

  @override
  Future<void> release() async {
    released = true;
  }
}

Future<VaultGate> gateWith(
  MemoryLogSink raw,
  FakeLock lock, {
  Future<String> Function(DateTime now)? setAsideStore,
}) async {
  final vault = EncryptedVault(
    raw: raw,
    location: 'test vault',
    newKdf: cheap,
    lock: lock,
    setAsideStore: setAsideStore,
  );
  return VaultGate(
    vault: vault,
    inspection: await vault.inspect(),
    open: (o) => servicesFor(
      prod,
      HostPlatform.linux,
      o.repository,
      reason: StorageReason.saving,
      report: o.report,
    ),
    memoryOnly: (reason, {detail}) async {
      final r = inMemoryRepository();
      await r.open();
      return servicesFor(prod, HostPlatform.linux, r, reason: reason);
    },
  );
}

Future<AppearanceController> start(
  WidgetTester tester,
  MemoryLogSink raw,
  FakeLock lock, {
  LanguageChoice language = LanguageChoice.en,
  Size size = const Size(1280, 2600),
  double textScale = 1.0,
  Future<String> Function(DateTime now)? setAsideStore,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final c = AppearanceController(
    MemoryAppearanceStore(),
    AppearanceSettings(language: language),
  );
  final g = await tester.runAsync(
    () => gateWith(raw, lock, setAsideStore: setAsideStore),
  );
  await tester.pumpWidget(HumanOsApp(gate: g, appearance: c));
  await settle(tester);
  return c;
}

/// A vault that exists and is locked (no window has it open).
Future<MemoryLogSink> existingVault() async {
  final raw = MemoryLogSink();
  final o =
      await EncryptedVault(
        raw: raw,
        location: 'test vault',
        newKdf: cheap,
      ).create(
        passphrase: pass,
        recoveryKey: 'ABCD-EFGH-IJKL-MNOP-QRST-UVWX-YZ23-4567',
      );
  await o.repository.close();
  o.sink.close();
  return raw;
}

Finder byKey(String k) => find.byKey(ValueKey(k));

void expectWhole(WidgetTester tester, Finder text) {
  final p = tester.renderObject<RenderParagraph>(
    find.descendant(of: text, matching: find.byType(RichText)).first,
  );
  expect(p.didExceedMaxLines, isFalse, reason: 'cut: ${p.text.toPlainText()}');
  final box = tester.getRect(text);
  final screen = tester.getRect(find.byType(Scaffold).first);
  expect(box.left >= screen.left && box.right <= screen.right, isTrue);
}

/// Scrolls the gate until [key] is in view.
Future<Finder> reveal(WidgetTester tester, String key) async {
  final f = byKey(key);
  await tester.scrollUntilVisible(
    f,
    60,
    scrollable: find
        .descendant(
          of: find.byKey(const ValueKey('vault-gate-inUse')),
          matching: find.byType(Scrollable),
        )
        .first,
    maxScrolls: 200,
  );
  await tester.pump();
  return f;
}

void main() {
  const langs = [
    (LanguageChoice.en, AppLang.en),
    (LanguageChoice.tr, AppLang.tr),
  ];

  group('S002 the gate when another window has the vault open', () {
    for (final (choice, lang) in langs) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('${lang.name} 320x640 ${scale}x: plain words, whole, no '
            'unlock; "Try again" moves on once the other window closed', (
          tester,
        ) async {
          final raw = (await tester.runAsync(existingVault))!;
          final lock = FakeLock()..other = true;
          await start(
            tester,
            raw,
            lock,
            language: choice,
            size: const Size(320, 640),
            textScale: scale,
          );
          final s = S(lang);
          expect(byKey('vault-gate-inUse'), findsOneWidget);
          expect(tester.takeException(), isNull);
          // Nothing that opens the vault, and no other way in.
          for (final k in [
            'gate-passphrase',
            'gate-unlock',
            'gate-use-recovery',
            'gate-memory-only',
            'gate-start-new',
            'gate-error',
          ]) {
            expect(byKey(k), findsNothing, reason: k);
          }
          final title = find.text(s.inUseTitle);
          expect(title, findsOneWidget);
          expectWhole(tester, title);
          expect(
            tester
                .getSemantics(title)
                .getSemanticsData()
                .flagsCollection
                .isHeader,
            isTrue,
          );
          final body = byKey('gate-in-use-body');
          expect(tester.widget<Text>(body).data, s.inUseBody);
          expectWhole(tester, body);
          // Neutral: the page's usual text colour, never the error colour.
          final ctx = tester.element(body);
          final scheme = Theme.of(ctx).colorScheme;
          final shown = tester.renderObject<RenderParagraph>(
            find.descendant(of: body, matching: find.byType(RichText)).first,
          );
          expect(shown.text.style?.color, isNot(scheme.error));

          // Still open elsewhere: a calm note, still no unlock.
          await tester.tap(await reveal(tester, 'gate-try-again'));
          await settle(tester);
          expect(byKey('vault-gate-inUse'), findsOneWidget);
          final still = await reveal(tester, 'gate-in-use-still');
          expect(tester.widget<Text>(still).data, s.inUseStill);
          expectWhole(tester, still);
          final stillShown = tester.renderObject<RenderParagraph>(
            find.descendant(of: still, matching: find.byType(RichText)).first,
          );
          expect(stillShown.text.style?.color, isNot(scheme.error));
          final button = await reveal(tester, 'gate-try-again');
          expectWhole(
            tester,
            find.descendant(of: button, matching: find.text(s.tryAgain)),
          );
          expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
          expect(byKey('gate-unlock'), findsNothing);

          // The other window closed: "Try again" leads to the unlock step.
          lock.other = false;
          await tester.tap(button);
          await settle(tester);
          expect(byKey('vault-gate-unlock'), findsOneWidget);
          expect(byKey('gate-in-use-still'), findsNothing);
          expect(tester.takeException(), isNull);
          expect(lock.acquired, 0, reason: 'nothing opened yet');
        });
      }
    }

    testWidgets('the other window opens the vault after this gate showed '
        'unlock: unlocking leads to the in-use step, nothing derived or '
        'written', (tester) async {
      final raw = (await tester.runAsync(existingVault))!;
      final before = raw.text;
      final lock = FakeLock();
      await start(tester, raw, lock);
      expect(byKey('vault-gate-unlock'), findsOneWidget);
      lock.other = true;
      await type(tester, 'gate-passphrase', pass);
      await tapKey(tester, 'gate-unlock');
      expect(byKey('vault-gate-inUse'), findsOneWidget);
      expect(byKey('gate-passphrase'), findsNothing);
      expect(raw.text, before);
      lock.other = false;
      await tapKey(tester, 'gate-try-again');
      expect(byKey('vault-gate-unlock'), findsOneWidget);
      await type(tester, 'gate-passphrase', pass);
      await tapKey(tester, 'gate-unlock');
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await settle(tester);
      expect(byKey('screen-today'), findsOneWidget);
      expect(lock.heldHere, isTrue);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      expect(lock.heldHere, isFalse, reason: 'released when the app closes');
    });
  });

  testWidgets('review: "start a new vault" never moves a vault another '
      'window opened after this gate was shown; it leads to the in-use '
      'step', (tester) async {
    final raw = (await tester.runAsync(existingVault))!;
    final before = raw.text;
    final lock = FakeLock();
    var movedAside = 0;
    await start(
      tester,
      raw,
      lock,
      setAsideStore: (now) async {
        movedAside++;
        return 'test vault.locked';
      },
    );
    await tapKey(tester, 'gate-use-recovery');
    await tapKey(tester, 'gate-lost-both');
    expect(byKey('vault-gate-keyLost'), findsOneWidget);
    // Another window unlocks the vault now.
    lock.other = true;
    await tapKey(tester, 'gate-start-new');
    await tapKey(tester, 'confirm-start-new');
    await settle(tester);
    expect(byKey('vault-gate-inUse'), findsOneWidget);
    expect(movedAside, 0);
    expect(raw.text, before);
    expect(lock.heldHere, isFalse);
    // Once it is closed, setting aside works and gives the lock up again.
    lock.other = false;
    await tapKey(tester, 'gate-try-again');
    expect(byKey('vault-gate-unlock'), findsOneWidget);
    await tapKey(tester, 'gate-use-recovery');
    await tapKey(tester, 'gate-lost-both');
    await tapKey(tester, 'gate-start-new');
    await tapKey(tester, 'confirm-start-new');
    await settle(tester);
    expect(movedAside, 1);
    expect(byKey('vault-gate-create'), findsOneWidget);
    expect(lock.acquired, 1);
    expect(lock.heldHere, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  group('S002 the lock follows the open vault', () {
    testWidgets('held after create; released by the app lock; held again '
        'after unlock; released when the app closes', (tester) async {
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      final raw = MemoryLogSink();
      final lock = FakeLock();
      final c = await start(tester, raw, lock);
      await createThroughGate(tester);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await settle(tester);
      expect(byKey('screen-today'), findsOneWidget);
      expect(lock.heldHere, isTrue);
      expect(lock.acquired, 1);
      final first = lock.current!;

      await c.update(c.value.copyWith(lockWhenHidden: true));
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await settle(tester);
      expect(byKey('vault-gate-unlock'), findsOneWidget);
      expect(first.released, isTrue, reason: 'the app lock gives it up');
      expect(lock.heldHere, isFalse);

      await type(tester, 'gate-passphrase', pass);
      await tapKey(tester, 'gate-unlock');
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await settle(tester);
      expect(byKey('screen-today'), findsOneWidget);
      expect(lock.acquired, 2);
      expect(lock.heldHere, isTrue);

      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      expect(lock.heldHere, isFalse);
    });

    testWidgets('a wrong passphrase gives the lock up at once', (tester) async {
      final raw = (await tester.runAsync(existingVault))!;
      final lock = FakeLock();
      await start(tester, raw, lock);
      await type(tester, 'gate-passphrase', 'not the right passphrase');
      await tapKey(tester, 'gate-unlock');
      expect(byKey('gate-error'), findsOneWidget);
      expect(lock.acquired, 1);
      expect(lock.heldHere, isFalse);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
