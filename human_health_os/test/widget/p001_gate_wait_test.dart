// P001 (U047 review R-4, R-5): the vault gate right after the app lock,
// while the locked session's close is still running.
// R-4: "Try again" on the in-use step waits for that close (at most
// `pendingCloseWait`) and now shows the same busy line as Unlock while it
// waits, instead of a disabled button alone.
// R-5: "Continue without saving" takes no lock, so it no longer waits for
// the close: the memory-only session opens at once while the old vault
// finishes closing behind it. EN and TR. Synthetic data only; cheap
// Argon2id; a lock in memory whose release the test holds back.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/features/vault/vault_gate_screen.dart'
    show pendingCloseWait;
import 'package:human_health_os/src/l10n/strings.dart';

import 'f006_vault_gate_test.dart' show pass, type;
import 's002_vault_in_use_test.dart' show byKey, existingVault, start;
import 'u047_gate_waits_for_close_test.dart' show SlowLock, lockApp, unlock;

void main() {
  const langs = [
    (LanguageChoice.en, AppLang.en),
    (LanguageChoice.tr, AppLang.tr),
  ];

  for (final (choice, lang) in langs) {
    group('P001 ${lang.name}: the gate during a pending close', () {
      testWidgets('R-4: "Try again" shows the busy line while it waits for '
          'the close, then goes on to Unlock', (tester) async {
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

        // The close is held back past the Unlock's bounded wait: the
        // in-use step with "Try again".
        final hold = lock.hold = Completer<void>();
        await lockApp(tester, c);
        await type(tester, 'gate-passphrase', pass);
        await tester.tap(byKey('gate-unlock'));
        await tester.pump();
        await tester.pump(pendingCloseWait + const Duration(milliseconds: 100));
        await tester.pump();
        expect(byKey('vault-gate-inUse'), findsOneWidget);
        expect(byKey('gate-working'), findsNothing);

        // "Try again" while the close still runs: the busy line, in the
        // page's language, and the button cannot be pressed twice.
        await tester.tap(byKey('gate-try-again'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(byKey('gate-working'), findsOneWidget);
        expect(find.text(s.derivingKey), findsOneWidget);
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
        expect(
          tester.widget<FilledButton>(byKey('gate-try-again')).onPressed,
          isNull,
        );

        // The close finishes: on to Unlock, the busy line gone.
        hold.complete();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(byKey('vault-gate-unlock'), findsOneWidget);
        expect(byKey('gate-working'), findsNothing);
        await unlock(tester);
        expect(lock.acquired, 2);
        await tester.pumpWidget(const SizedBox());
      });

      testWidgets('R-5: "Continue without saving" opens at once, without '
          'waiting for the close; the close still finishes behind it', (
        tester,
      ) async {
        addTearDown(
          () => tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          ),
        );
        final raw = (await tester.runAsync(existingVault))!;
        final lock = SlowLock();
        final c = await start(tester, raw, lock, language: choice);
        await unlock(tester);

        final hold = lock.hold = Completer<void>();
        await lockApp(tester, c);
        final memory = byKey('gate-memory-only');
        await tester.ensureVisible(memory);
        await tester.tap(memory);
        // Well inside the bound: real time for the memory store to open,
        // and less than a second of the gate's clock.
        for (var i = 0; i < 4; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(byKey('screen-today'), findsOneWidget);
        expect(
          lock.heldHere,
          isTrue,
          reason: 'the old close is still running: nothing waited for it',
        );
        expect(lock.acquired, 1, reason: 'the memory session took no lock');

        hold.complete();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        expect(lock.heldHere, isFalse);
        expect(byKey('screen-today'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    });
  }
}
