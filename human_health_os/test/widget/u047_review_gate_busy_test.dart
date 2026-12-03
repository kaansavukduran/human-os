// U047 independent review: while the gate waits for the pending close
// after the app lock (S002 R-4), the person sees the gate's busy state,
// the passphrase cannot be changed, Unlock is disabled, and a second press
// or Enter does not start a second unlock: the lock is taken once. Leaving
// the gate while it waits takes nothing. Synthetic data only; cheap
// Argon2id; a lock in memory whose release is held back by the test.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'f006_vault_gate_test.dart' show pass, settle, type;
import 's002_vault_in_use_test.dart' show byKey, existingVault, start;
import 'u047_gate_waits_for_close_test.dart' show SlowLock, lockApp, unlock;

void main() {
  testWidgets('the wait shows the busy state; a second press or Enter does '
      'not unlock twice', (tester) async {
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    final raw = (await tester.runAsync(existingVault))!;
    final lock = SlowLock();
    final c = await start(tester, raw, lock);
    await unlock(tester);
    expect(lock.acquired, 1);

    final hold = lock.hold = Completer<void>();
    await lockApp(tester, c);
    await type(tester, 'gate-passphrase', pass);
    await tester.tap(byKey('gate-unlock'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Busy: the progress line shows and Unlock is disabled.
    expect(byKey('gate-working'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    final button = tester.widget<FilledButton>(byKey('gate-unlock'));
    expect(button.onPressed, isNull);
    // The passphrase cannot be changed while it waits.
    final field = tester.widget<TextField>(byKey('gate-passphrase'));
    expect(field.readOnly, isTrue);

    // A second press and Enter change nothing.
    await tester.tap(byKey('gate-unlock'), warnIfMissed: false);
    await tester.showKeyboard(byKey('gate-passphrase'));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump(const Duration(milliseconds: 300));
    expect(lock.acquired, 1, reason: 'no try while the close runs');

    hold.complete();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await settle(tester);
    expect(byKey('screen-today'), findsOneWidget);
    expect(lock.acquired, 2, reason: 'one unlock, not two');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the gate leaves while it waits: nothing is taken later', (
    tester,
  ) async {
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    final raw = (await tester.runAsync(existingVault))!;
    final lock = SlowLock();
    final c = await start(tester, raw, lock);
    await unlock(tester);

    final hold = lock.hold = Completer<void>();
    await lockApp(tester, c);
    await type(tester, 'gate-passphrase', pass);
    await tester.tap(byKey('gate-unlock'));
    await tester.pump();
    // The whole app goes away while the gate waits.
    await tester.pumpWidget(const SizedBox());
    hold.complete();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(seconds: 6));
    expect(lock.acquired, 1, reason: 'a disposed gate opens nothing');
    expect(tester.takeException(), isNull);
  });
}
