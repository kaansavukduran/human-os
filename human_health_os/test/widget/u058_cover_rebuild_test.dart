// U058: a cover clears a line, and builds that line alone. U057 cleared
// the last answer when something covers the page (`ClearsWhenCovered`);
// on the Medications page and the weight card the mixin sat on the whole
// page's or card's state, so every cover and uncover built the page again
// with every item card (Medications), or the card with its history (the
// weight card). Now the line listens on its own (`ClearOnCover` around a
// part it does not build again), as the Labs page's "Saved" line since the
// U057 review. Each case counts builds while something covers the page and
// goes (as `u031_fluency_test` does) and fails on the code before U058; the
// line still goes. EN and TR at 320x640. Synthetic data only.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/domain/records/health_record.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/features/trends/trend_screen.dart';

import 'u031_fluency_test.dart' show countBuilds;
import 'u052_screen_save_states_test.dart' show byKey, pressSave, type;
import 'u054_refusal_said_again_test.dart' show answered, startRig;
import 'u056_meds_said_again_test.dart' show changes, press, seedPlan;
import 'u057_covered_line_test.dart' show frames, scrollTo;

void main() {
  for (final choice in [LanguageChoice.en, LanguageChoice.tr]) {
    final lang = choice.name;

    testWidgets('$lang: the weight card\'s "Saved", then "See over time" and '
        'back: the line goes, the card is not built again', (tester) async {
      await startRig(tester, choice);
      await scrollTo(tester, 'screen-today', 'weight-input');
      await type(tester, 'weight-input', '71.8');
      await pressSave(tester, 'weight-save');
      await answered(tester);
      expect(byKey('weight-saved'), findsOneWidget);
      await tester.ensureVisible(byKey('weight-trend'));
      await tester.pumpAndSettle();
      final builds = countBuilds({'WeightCard', 'StatusChip'});
      await tester.tap(byKey('weight-trend'));
      await frames(tester);
      expect(find.byType(TrendScreen), findsOneWidget);
      Navigator.of(tester.element(find.byType(TrendScreen))).pop();
      await frames(tester, 60);
      expect(byKey('weight-saved'), findsNothing, reason: 'the line went');
      expect(builds, isEmpty, reason: 'built again on cover: $builds');
    });

    testWidgets('$lang: the weight card\'s refusal, then a measurement sheet '
        'opened and cancelled: the line goes, the card is not built again', (
      tester,
    ) async {
      final rig = await startRig(tester, choice);
      await scrollTo(tester, 'screen-today', 'weight-input');
      await type(tester, 'weight-input', '71.8');
      rig.slots.fill();
      await pressSave(tester, 'weight-save');
      await answered(tester);
      expect(byKey('weight-error'), findsOneWidget);
      final tile = 'measure-tile-${RecordKind.bodyTemperature.code}';
      await scrollTo(tester, 'screen-today', tile);
      final builds = countBuilds({'WeightCard'});
      await tester.tap(byKey(tile));
      await frames(tester);
      await tester.ensureVisible(byKey('measure-cancel'));
      await tester.pump();
      await tester.tap(byKey('measure-cancel'));
      await frames(tester, 60);
      expect(byKey('weight-error'), findsNothing, reason: 'the line went');
      expect(builds, isEmpty, reason: 'built again on cover: $builds');
    });

    testWidgets('$lang: Medications, a refused pause, then the dose sheet '
        'opened and cancelled: the line goes, the page and its item cards '
        'are not built again', (tester) async {
      final rig = await startRig(tester, choice);
      final id = await seedPlan(tester, rig, PlanState.active);
      rig.slots.fill();
      await press(tester, changes.first, id);
      expect(byKey('meds-state-error'), findsOneWidget);
      await tester.ensureVisible(byKey('meds-dose-$id'));
      await tester.pumpAndSettle();
      final builds = countBuilds({'MedicationsScreen', '_ItemCard'});
      await tester.tap(byKey('meds-dose-$id'));
      await frames(tester);
      await tester.ensureVisible(byKey('meds-cancel'));
      await tester.pump();
      await tester.tap(byKey('meds-cancel'));
      await frames(tester, 60);
      expect(byKey('meds-state-error'), findsNothing, reason: 'the line went');
      expect(builds, isEmpty, reason: 'built again on cover: $builds');
    });
  }
}
