// U052 (S003 review L-5, mutation M20): the app lock waits for a pending
// preferences save, but only up to `storageCloseWait` (5 s). A save that
// never returns must not keep the vault open: after the wait the vault is
// closed anyway, its key is dropped and the single-instance lock is given
// up; the gate is on screen from the start. EN and TR at 320x640, 1× and
// 2× text. The hang is a never-completing future; cheap Argon2id;
// synthetic data only.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/app_lock.dart' show appLockHiddenGrace;
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 's002_vault_in_use_test.dart' show FakeLock, byKey;
import 's003_hanging_save_test.dart' show hangingVault, startOn;
import 'u047_gate_waits_for_close_test.dart' show unlock;

/// A preferences store whose saves wait for [gate].
class HangingAppearanceStore implements AppearanceStore {
  final gate = Completer<void>();
  int saves = 0;

  @override
  bool get persistent => true;

  @override
  Future<AppearanceSettings> load() async => const AppearanceSettings();

  @override
  Future<void> save(AppearanceSettings settings) async {
    saves++;
    await gate.future;
  }
}

void main() {
  const langs = [
    (LanguageChoice.en, AppLang.en),
    (LanguageChoice.tr, AppLang.tr),
  ];
  for (final (choice, lang) in langs) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('${lang.name} 320x640 $scale×: the app lock while a '
          'preferences save hangs closes the vault after at most '
          '${storageCloseWait.inSeconds} s', (tester) async {
        addTearDown(
          () => tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          ),
        );
        final raw = (await tester.runAsync(hangingVault))!;
        final lock = FakeLock();
        final opened = <OpenedVault>[];
        final c = await startOn(tester, raw, lock, opened, language: choice);
        await unlock(tester);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await tester.pump();
        await c.update(c.value.copyWith(lockWhenHidden: true));
        await tester.pump();
        final vault = opened.single;
        expect(lock.heldHere, isTrue);

        // A preferences save that never returns.
        final store = HangingAppearanceStore();
        c.store = store;
        unawaited(
          c.update(
            c.value.copyWith(
              moreMeasurementsOpen: !c.value.moreMeasurementsOpen,
            ),
          ),
        );
        await tester.pump();
        expect(store.saves, 1);

        // Hidden past the grace period: the lock starts and the gate shows.
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        await tester.pump(appLockHiddenGrace);
        await tester.pump();
        expect(byKey('vault-gate-unlock'), findsOneWidget);

        // It waits for the save first ...
        await tester.pump(storageCloseWait - const Duration(milliseconds: 300));
        expect(vault.repository.isClosed, isFalse);
        expect(lock.heldHere, isTrue);

        // ... but not longer than the bound: closed, key dropped, lock
        // given up, while the save still hangs.
        await tester.pump(const Duration(milliseconds: 600));
        expect(store.gate.isCompleted, isFalse);
        expect(vault.repository.isClosed, isTrue);
        expect(vault.sink.isClosed, isTrue, reason: 'the key is dropped');
        expect(lock.heldHere, isFalse);
        expect(byKey('vault-gate-unlock'), findsOneWidget);

        store.gate.complete();
        await tester.pump();
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
      });
    }
  }
}
