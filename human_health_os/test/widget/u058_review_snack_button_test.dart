// U058 review: the measurement's "Saved: …" snack bar is not said again
// once its page has been covered (`_SaidHereOnly`), but with a screen
// reader on it stays until it is used or closed (WCAG 2.2.1, R015), and its
// "Show on the Timeline" button is drawn. That button must stay in the
// semantics tree, pressable by a screen reader: U058 left the whole content
// out, button included, so after any sheet or page over Today a screen
// reader found a snack bar with only its close button, and could not reach
// the button a sighted person sees. Only the words are left out now.
// EN and TR. Real screen readers were not run. Synthetic data only.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/domain/records/health_record.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'said_again.dart';
import 'u052_screen_save_states_test.dart' show byKey, pressSave, type;
import 'u054_refusal_said_again_test.dart' show answered, startRig;
import 'u057_covered_line_test.dart' show frames;
import 'u058_covered_by_page_test.dart' show reach, tall;

const _langs = [
  (LanguageChoice.en, AppLang.en),
  (LanguageChoice.tr, AppLang.tr),
];

void main() {
  for (final (choice, lang) in _langs) {
    final s = S(lang);
    final name = lang.name;

    for (final cover in const ['sheet', 'page']) {
      testWidgets('measurements $name: "Saved: …" with a screen reader, then '
          'a $cover over Today and back: not said again, and "Show on the '
          'Timeline" is still pressable by the screen reader', (tester) async {
        final semantics = tester.ensureSemantics();
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(accessibleNavigation: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        announcing(tester, false);
        await startRig(tester, choice);
        await tall(tester);
        final ear = Ear(tester);

        final tile = 'measure-tile-${RecordKind.bodyTemperature.code}';
        await reach(tester, tile);
        await tester.tap(byKey(tile));
        await frames(tester);
        await type(tester, 'measure-value', '37.1');
        await pressSave(tester, 'measure-save');
        await answered(tester);
        await frames(tester, 30);
        final (live, _) = ear.said();
        final words = live.where((l) => l.startsWith(s.savedValue(''))).single;

        if (cover == 'sheet') {
          final other = 'measure-tile-${RecordKind.oxygenSaturation.code}';
          await reach(tester, other);
          await tester.tap(byKey(other));
          await frames(tester);
          await tester.ensureVisible(byKey('measure-cancel'));
          await tester.pump();
          await tester.tap(byKey('measure-cancel'));
        } else {
          await reach(tester, 'tool-summary');
          await tester.tap(byKey('tool-summary'));
          await frames(tester);
          Navigator.of(tester.element(byKey('screen-summary'))).pop();
        }
        await frames(tester, 60);
        expectNotSaid(ear.said(), words, 'read again after the $cover');

        expect(
          byKey('measure-show-timeline'),
          findsOneWidget,
          reason: 'the snack bar stays with a screen reader on',
        );
        final button = find.semantics.byLabel(s.showOnTimeline);
        expect(
          button,
          findsOne,
          reason: 'the button a sighted person sees is in the semantics tree',
        );
        tester.semantics.tap(button);
        await frames(tester, 30);
        expect(
          byKey('screen-timeline'),
          findsOneWidget,
          reason: 'pressed by the screen reader, the Timeline opens',
        );
        await tester.pumpWidget(const SizedBox());
        semantics.dispose();
      });
    }
  }
}
