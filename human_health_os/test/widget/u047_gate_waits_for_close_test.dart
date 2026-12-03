// U047 (S002 R-4): after the app lock the gate shows Unlock at once while
// the vault closes behind it (a write in flight finishes, then the
// single-instance lock is given up). An Unlock pressed inside that window
// used to meet this process's own lock and show "Open in another window".
// Now the gate waits for the pending close, for at most
// `pendingCloseWait`; after that the honest in-use step with "Try again"
// still applies. EN and TR. Synthetic data only; cheap Argon2id; a lock in
// memory whose release is held back by the test.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/data/local/vault_lock.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/features/vault/vault_gate_screen.dart'
    show pendingCloseWait;
import 'package:human_health_os/src/l10n/strings.dart';

import 'f006_vault_gate_test.dart' show pass, settle, tapKey, type;
import 's002_vault_in_use_test.dart'
    show FakeLock, HeldFake, byKey, existingVault, start;

/// A lock whose release waits for [hold] while it is set: the close of
/// the locked session is still running.
class SlowLock extends FakeLock {
  Completer<void>? hold;

  @override
  Future<HeldVaultLock> acquire() async {
    if (other || heldHere) throw const VaultInUse();
    acquired++;
    return current = HeldSlow(this);
  }
}

class HeldSlow extends HeldFake {
  HeldSlow(this.owner);

  final SlowLock owner;

  @override
  Future<void> release() async {
    final h = owner.hold;
    if (h != null) await h.future;
    released = true;
  }
}

/// Unlocks through the gate and waits for Today.
Future<void> unlock(WidgetTester tester) async {
  await type(tester, 'gate-passphrase', pass);
  await tapKey(tester, 'gate-unlock');
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await settle(tester);
  expect(byKey('screen-today'), findsOneWidget);
}

/// The app lock by lock-when-hidden; the gate is on screen afterwards
/// while the close may still be running.
Future<void> lockApp(WidgetTester tester, AppearanceController c) async {
  await c.update(c.value.copyWith(lockWhenHidden: true));
  await tester.pump();
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  await tester.pump();
  await tester.pump(const Duration(seconds: 3));
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pump();
  await tester.pump();
  expect(byKey('vault-gate-unlock'), findsOneWidget);
}

void main() {
  const langs = [
    (LanguageChoice.en, AppLang.en),
    (LanguageChoice.tr, AppLang.tr),
  ];

  for (final (choice, lang) in langs) {
    group('U047 ${lang.name}: Unlock right after the app lock', () {
      testWidgets('waits for the pending close, then opens; never "Open in '
          'another window"', (tester) async {
        addTearDown(
          () => tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          ),
        );
        final s = S(lang);
        final raw = (await tester.runAsync(existingVault))!;
        final lock = SlowLock();
        final c = await start(tester, raw, lock, language: choice);
        await unlock(tester);
        expect(lock.acquired, 1);

        // The close is held back: the lock is still this process's own.
        final hold = lock.hold = Completer<void>();
        await lockApp(tester, c);
        expect(lock.heldHere, isTrue);

        await type(tester, 'gate-passphrase', pass);
        await tester.tap(byKey('gate-unlock'));
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(byKey('vault-gate-inUse'), findsNothing);
        expect(find.text(s.inUseTitle), findsNothing);
        expect(byKey('vault-gate-unlock'), findsOneWidget);
        expect(lock.acquired, 1, reason: 'no try while the close runs');

        // The close finishes: the unlock goes on by itself.
        hold.complete();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await settle(tester);
        expect(find.text(s.inUseTitle), findsNothing);
        expect(byKey('screen-today'), findsOneWidget);
        expect(lock.acquired, 2);
        expect(lock.heldHere, isTrue);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });

      testWidgets('a close that does not finish: the wait is bounded, then '
          'the in-use step with "Try again" shows; it opens once the lock '
          'is free', (tester) async {
        addTearDown(
          () => tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          ),
        );
        final s = S(lang);
        final raw = (await tester.runAsync(existingVault))!;
        final lock = SlowLock();
        final c = await start(tester, raw, lock, language: choice);
        await unlock(tester);

        final hold = lock.hold = Completer<void>();
        await lockApp(tester, c);
        await type(tester, 'gate-passphrase', pass);
        await tester.tap(byKey('gate-unlock'));
        await tester.pump();
        // Just short of the bound: still waiting.
        await tester.pump(pendingCloseWait - const Duration(milliseconds: 100));
        expect(byKey('vault-gate-unlock'), findsOneWidget);
        expect(byKey('vault-gate-inUse'), findsNothing);
        // Past it: the honest step, never an endless wait.
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pump();
        expect(byKey('vault-gate-inUse'), findsOneWidget);
        expect(find.text(s.inUseTitle), findsOneWidget);
        expect(byKey('gate-try-again'), findsOneWidget);
        expect(lock.acquired, 1);

        // The close finishes later: "Try again" leads to Unlock and opens.
        hold.complete();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tapKey(tester, 'gate-try-again');
        expect(byKey('vault-gate-unlock'), findsOneWidget);
        await unlock(tester);
        expect(lock.acquired, 2);
        await tester.pumpWidget(const SizedBox());
      });
    });
  }
}
