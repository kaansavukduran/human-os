// U052 independent review: the Medications plan and dose sheets and the
// plan's pause/stop/resume were changed by U052 but only the item sheet was
// tested. Each now: says "may or may not be saved" for a write that hangs
// and "nothing was written" for a refused one, on the sheet's own line (for
// a plan's state the line under the plan, a snack bar before the U055
// review); shows nothing as saved; and presses Save once at a time (two
// presses before the first write lands store one record). EN at 1× and TR
// at 2× on 320x640. The hang is a never-completing future in a memory
// store; synthetic data only.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';
import 'package:human_health_os/src/navigation/destinations.dart';

import '../data/s003_hanging_write_test.dart' show HangingSink;
import 'f007_measurements_test.dart' show settle;
import 'u052_screen_save_states_test.dart'
    show Sheet, byKey, expectError, openArea, pressSave, start, tapKey, type;

Finder byPrefix(String p) => find.byWidgetPredicate(
  (w) =>
      w.key is ValueKey<String> &&
      (w.key! as ValueKey<String>).value.startsWith(p),
);

/// Scrolls the Medications page until a widget whose key starts with
/// [prefix] is built and in view, then taps it.
Future<void> tapPrefix(WidgetTester tester, String prefix) async {
  final f = byPrefix(prefix);
  await tester.scrollUntilVisible(
    f,
    100,
    scrollable: find
        .descendant(
          of: byKey('screen-medications'),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pump();
  await tester.tap(f);
  await settle(tester);
}

Future<int> recordCount(LogRepository repo) async {
  final me = (await repo.profiles()).single.id;
  return (await repo.records(me)).length;
}

/// One item (and, with [plan], an active plan) entered through the screen.
Future<void> seed(WidgetTester tester, {bool plan = false}) async {
  await openArea(tester, DestinationId.medications);
  await tapPrefix(tester, 'meds-add');
  await type(tester, 'meds-name', 'Vitamin D3');
  await tapKey(tester, 'meds-item-save');
  if (!plan) return;
  await tapPrefix(tester, 'meds-plan-add-');
  await type(tester, 'meds-schedule', '1 capsule every morning');
  await tapKey(tester, 'meds-source-ownChoice');
  await tapKey(tester, 'meds-plan-save');
}

final planSheet = Sheet(
  'plan',
  (t) => tapPrefix(t, 'meds-plan-add-'),
  (t) async {
    await type(t, 'meds-schedule', '1 capsule every morning');
    await tapKey(t, 'meds-source-ownChoice');
  },
  'meds-plan-save',
  'meds-error',
);

final doseSheet = Sheet(
  'dose',
  (t) => tapPrefix(t, 'meds-dose-'),
  (t) => type(t, 'meds-amount', '1 capsule'),
  'meds-dose-save',
  'meds-error',
);

final itemSheet = Sheet(
  'item',
  (t) => tapPrefix(t, 'meds-add'),
  (t) => type(t, 'meds-name', 'Omega 3'),
  'meds-item-save',
  'meds-error',
);

void main() {
  const cases = [
    (LanguageChoice.en, AppLang.en, 1.0),
    (LanguageChoice.tr, AppLang.tr, 2.0),
  ];
  for (final sheet in [planSheet, doseSheet]) {
    for (final (choice, lang, scale) in cases) {
      final s = S(lang);
      testWidgets('${sheet.name} sheet ${lang.name} $scale×: a hang "may or '
          'may not be saved", a lock "nothing was written"; nothing shown '
          'saved', (tester) async {
        final sink = HangingSink();
        final repo = await start(
          tester,
          sink,
          language: choice,
          textScale: scale,
        );
        await seed(tester);
        final before = await recordCount(repo);

        await sheet.open(tester);
        await sheet.fill(tester);
        final hang = sink.gate = Completer<void>();
        await pressSave(tester, sheet.save);
        await tester.pump(const Duration(milliseconds: 2100));
        expect(byKey(sheet.error), findsNothing, reason: 'still waiting');
        await tester.pump(storageGiveUpAfter);
        await expectError(
          tester,
          sheet,
          s.inputError('STORAGE_NOT_RESPONDING'),
        );
        expect(await recordCount(repo), before, reason: 'never shown saved');
        expect(byKey(sheet.save), findsOneWidget, reason: 'sheet stays open');

        sink.gate = null;
        hang.complete();
        await tester.pump();
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
      });

      testWidgets('${sheet.name} sheet ${lang.name} $scale×: refused after '
          'the lock: "nothing was written"', (tester) async {
        final sink = HangingSink();
        final repo = await start(
          tester,
          sink,
          language: choice,
          textScale: scale,
        );
        await seed(tester);
        final before = await recordCount(repo);
        await sheet.open(tester);
        await sheet.fill(tester);
        repo.lock('VAULT_LOCKED');
        await pressSave(tester, sheet.save);
        await tester.pump();
        await expectError(tester, sheet, s.inputError('VAULT_LOCKED'));
        expect(await recordCount(repo), before);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }

  for (final (choice, lang, scale) in cases) {
    final s = S(lang);
    testWidgets('pause ${lang.name} $scale×: refused after the lock, the '
        'line under the plan says "nothing was written" and the plan stays '
        'active', (tester) async {
      final sink = HangingSink();
      final repo = await start(
        tester,
        sink,
        language: choice,
        textScale: scale,
      );
      await seed(tester, plan: true);
      final before = await recordCount(repo);
      repo.lock('VAULT_LOCKED');
      await tapPrefix(tester, 'meds-pause-');
      expect(byKey('meds-state-error'), findsOneWidget);
      expect(
        find.descendant(
          of: byKey('meds-state-error'),
          matching: find.text(s.inputError('VAULT_LOCKED')),
        ),
        findsOneWidget,
      );
      expect(await recordCount(repo), before);
      expect(byPrefix('meds-pause-'), findsOneWidget, reason: 'still active');
      await tester.pumpWidget(const SizedBox());
    });
  }

  for (final sheet in [itemSheet, planSheet, doseSheet]) {
    testWidgets('${sheet.name} sheet: two presses of Save before the first '
        'write lands store one record', (tester) async {
      final sink = HangingSink();
      final repo = await start(
        tester,
        sink,
        language: LanguageChoice.en,
        textScale: 1.0,
      );
      await seed(tester);
      final before = await recordCount(repo);
      await sheet.open(tester);
      await sheet.fill(tester);
      final slow = sink.gate = Completer<void>();
      final save = tester.widget<ButtonStyleButton>(byKey(sheet.save));
      save.onPressed!();
      save.onPressed!();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      sink.gate = null;
      slow.complete();
      await settle(tester);
      expect(byKey(sheet.save), findsNothing, reason: 'closed once saved');
      expect(await recordCount(repo), before + 1);
      expect(repo.writeWatch.value, StorageWriteState.idle);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
