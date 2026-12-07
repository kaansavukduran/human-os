// Q018 review: the semantics walk of Today and Medications with records the
// cards show.
//
// Today's cards read their records once, when they are made: the Q018 walk
// seeds after the app is up, so its Today walk saw the empty cards only (no
// weight, no measurement values, no nights, no check-ins), and its seed
// wrote no sleep, no check-in, no plan and no dose. Here the records are
// written first and the app is built again on them, so the Sleep card's
// nights, the Feeling card's check-ins, the weight and measurement values
// and a Medications item with a plan (active, paused, stopped) and doses
// are walked at 2× text on a 320x640 phone (EN and TR). Synthetic data
// only.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/app_services.dart';
import 'package:human_health_os/src/app/human_os_app.dart';
import 'package:human_health_os/src/domain/records/health_record.dart';
import 'package:human_health_os/src/navigation/destinations.dart';

import 'f007_measurements_test.dart' show launch, settle;
import 'q018_semantics_walk_test.dart' show reveal, seed, walk;
import 'u035_text_fit_test.dart' show en, tr;
import 'u052_screen_save_states_test.dart' show openArea;

const _small = Size(320, 640);

/// What the Q018 seed leaves out: nights, check-ins, plans and doses.
Future<void> _more(AppServices s) async {
  final me = s.self.id;
  final h = s.heartbeat;
  for (var i = 1; i <= 3; i++) {
    await h.recordSleep(
      profileId: me,
      wentToBed: '2026-11-0$i 23:10',
      wokeUp: '2026-11-0${i + 1} 07:00',
    );
    await h.recordFeeling(
      profileId: me,
      energy: SelfLevel.values[i - 1],
      mood: SelfLevel.medium,
      stress: SelfLevel.low,
    );
  }
  final meds = await h.medications(me);
  final states = [PlanState.active, PlanState.paused, PlanState.stopped];
  for (var i = 0; i < meds.length && i < states.length; i++) {
    final id = meds[i].rootId;
    await h.planMedication(
      profileId: me,
      itemRootId: id,
      schedule: '1 tablet every morning',
      source: PlanSource.ownChoice,
    );
    if (states[i] != PlanState.active) {
      await h.setPlanState(profileId: me, itemRootId: id, state: states[i]);
    }
    await h.recordDose(
      profileId: me,
      itemRootId: id,
      status: IntakeStatus.taken,
    );
    await h.recordDose(
      profileId: me,
      itemRootId: id,
      status: IntakeStatus.skipped,
    );
  }
}

/// The app at 320x640, 2× text, in [locale], built on records of every
/// kind (written before the cards read them).
Future<void> _start(WidgetTester tester, Locale locale) async {
  final s = await launch(tester, locale: locale, size: _small, textScale: 2.0);
  await tester.runAsync(() async {
    await seed(s);
    await _more(s);
  });
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(HumanOsApp(services: s));
  await settle(tester);
}

void main() {
  for (final locale in [en, tr]) {
    final name = locale.languageCode;

    testWidgets('$name, 320x640, 2×: Today with nights, check-ins and values '
        'keeps every tappable row in the semantics tree', (tester) async {
      final handle = tester.ensureSemantics();
      await _start(tester, locale);
      // The cards show the records, not their empty state.
      for (final (card, none) in const [
        ('today-card-weight', 'No weight recorded yet.'),
        ('sleep-card', 'No nights recorded yet.'),
        ('sleep-card', 'Henüz gece kaydı yok.'),
      ]) {
        await reveal(tester, 'screen-today', find.byKey(ValueKey(card)));
        expect(
          find.descendant(
            of: find.byKey(ValueKey(card)),
            matching: find.textContaining(none),
          ),
          findsNothing,
          reason: '$card: $none',
        );
      }
      // Q019: with records Today holds more than in the Q018 walk (seen:
      // 22 controls, 47 labels, 10 headings; 85 %).
      final seen = await walk(
        tester,
        'screen-today',
        floor: (controls: 18, labels: 39, headings: 8),
      );
      expect(seen, isEmpty, reason: seen.join('\n'));
      handle.dispose();
    });

    testWidgets('$name, 320x640, 2×: Medications with plans and doses keeps '
        'every tappable row in the semantics tree', (tester) async {
      final handle = tester.ensureSemantics();
      await _start(tester, locale);
      await openArea(tester, DestinationId.medications);
      // Q019: plans and doses add their buttons (seen: 15 controls, 22
      // labels, 4 headings; 85 %).
      final seen = await walk(
        tester,
        'screen-medications',
        floor: (controls: 12, labels: 18, headings: 3),
      );
      expect(seen, isEmpty, reason: seen.join('\n'));
      handle.dispose();
    });
  }
}
