// P001 (U047 review R-3): the app lock drops the key and gives up the
// single-instance lock even when a step before the close throws. The UI
// steps (close sheets, clear snack bars, detach the preference store, show
// the gate) used to share one `try` with the close: a throw in any of them
// skipped `close()`, and the key stayed in memory until the process ended.
// Now each UI step stands alone and the close runs in `finally`. The
// throw is injected through the appearance controller. EN and TR.
// Synthetic data only; cheap Argon2id; a lock in memory.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/app/human_os_app.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f006_vault_gate_test.dart' show settle;
import 's002_vault_in_use_test.dart'
    show FakeLock, byKey, existingVault, gateWith;
import 'u047_gate_waits_for_close_test.dart' show lockApp, unlock;

/// Throws from the app lock's preference step, or from its wait for the
/// last preference save, once [armed].
class ThrowingAppearance extends AppearanceController {
  ThrowingAppearance(super.store, super.initial, {required this.where});

  final String where;
  bool armed = false;

  @override
  void detachStore() {
    if (armed && where == 'detachStore') {
      throw StateError('injected: detachStore');
    }
    super.detachStore();
  }

  @override
  Future<void> get pendingSaves => armed && where == 'pendingSaves'
      ? Future<void>.error(StateError('injected: pendingSaves'))
      : super.pendingSaves;
}

Future<ThrowingAppearance> startWith(
  WidgetTester tester,
  FakeLock lock,
  LanguageChoice language,
  String where,
) async {
  tester.view.physicalSize = const Size(1280, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final raw = (await tester.runAsync(existingVault))!;
  final c = ThrowingAppearance(
    MemoryAppearanceStore(),
    AppearanceSettings(language: language),
    where: where,
  );
  final g = await tester.runAsync(() => gateWith(raw, lock));
  await tester.pumpWidget(HumanOsApp(gate: g, appearance: c));
  await settle(tester);
  return c;
}

void main() {
  const langs = [
    (LanguageChoice.en, AppLang.en),
    (LanguageChoice.tr, AppLang.tr),
  ];
  for (final (choice, lang) in langs) {
    for (final where in ['detachStore', 'pendingSaves']) {
      testWidgets('${lang.name}: $where throws during the app lock: the '
          'vault still closes (lock given up), the gate shows, and it '
          'unlocks again', (tester) async {
        addTearDown(
          () => tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          ),
        );
        final s = S(lang);
        final lock = FakeLock();
        final c = await startWith(tester, lock, choice, where);
        await unlock(tester);
        expect(lock.heldHere, isTrue);

        c.armed = true;
        await lockApp(tester, c);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        expect(
          lock.heldHere,
          isFalse,
          reason: 'the close ran: key dropped, lock given up',
        );
        expect(lock.current!.released, isTrue);
        expect(byKey('vault-gate-unlock'), findsOneWidget);
        expect(find.text(s.inUseTitle), findsNothing);

        c.armed = false;
        await unlock(tester);
        expect(lock.acquired, 2);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
