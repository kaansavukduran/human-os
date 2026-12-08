// U057 review: a "Saved" line is a live region too. While a page or the
// glossary's short sheet covers its route, the route is out of the
// semantics tree; when the cover goes, a "Saved" still there is a new node
// and was read out again, though nothing had been saved since: the weight
// card's "Saved" after "See over time" and back, the Labs page's "Saved"
// after a glossary term on the page was opened and closed. A person
// hearing "Saved" after only closing something could take it for a save
// that did not happen. Both now go when covered (`ClearsWhenCovered`), as
// the refusal lines next to them do. What a screen reader is handed is
// modelled by `Ear` (`said_again.dart`); real screen readers were not run.
// EN and TR at 320x640. Synthetic data only.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/features/trends/trend_screen.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'said_again.dart';
import 'u052_screen_save_states_test.dart' show byKey, pressSave, type;
import 'u054_refusal_said_again_test.dart' show answered, startRig;
import 'u057_covered_line_test.dart' show frames, openLabSheet, scrollTo;

const _langs = [
  (LanguageChoice.en, AppLang.en),
  (LanguageChoice.tr, AppLang.tr),
];

/// Nothing said by a live region since the last call is [words].
void _notSaid(Ear ear, String words, String why) {
  final (live, _) = ear.said();
  expect(live.where((l) => l == words), isEmpty, reason: '$why: $live');
}

void main() {
  for (final (choice, lang) in _langs) {
    final saved = S(lang).saved;

    testWidgets('today ${lang.name}: the weight card\'s "Saved", then "See '
        'over time" and back: not read again', (tester) async {
      final semantics = tester.ensureSemantics();
      announcing(tester, false);
      await startRig(tester, choice);
      await scrollTo(tester, 'screen-today', 'weight-input');
      await type(tester, 'weight-input', '71.8');
      final ear = Ear(tester);
      await pressSave(tester, 'weight-save');
      await answered(tester);
      expect(byKey('weight-saved'), findsOneWidget);
      final (live, _) = ear.said();
      expect(live.where((l) => l == saved), hasLength(1), reason: '$live');
      await tester.ensureVisible(byKey('weight-trend'));
      await tester.pump();
      _notSaid(ear, saved, 'scrolling');
      await tester.tap(byKey('weight-trend'));
      await frames(tester);
      expect(find.byType(TrendScreen), findsOneWidget);
      Navigator.of(tester.element(find.byType(TrendScreen))).pop();
      await frames(tester, 60);
      _notSaid(ear, saved, 'after back');
      expect(byKey('weight-saved'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      semantics.dispose();
    });

    testWidgets('labs ${lang.name}: the page\'s "Saved", then a glossary '
        'term on the page opened and closed: not read again', (tester) async {
      final semantics = tester.ensureSemantics();
      announcing(tester, false);
      await startRig(tester, choice);
      await openLabSheet(tester, '5.6');
      final ear = Ear(tester);
      await pressSave(tester, 'lab-save');
      await answered(tester);
      await frames(tester, 40);
      expect(byKey('lab-saved'), findsOneWidget);
      final (live, _) = ear.said();
      expect(live.where((l) => l == saved), hasLength(1), reason: '$live');
      final term = find.byWidgetPredicate(
        (w) => RegExp(r"'term-[a-z_]+'").hasMatch('${w.key}'),
      );
      await tester.ensureVisible(term.first);
      await tester.pump();
      _notSaid(ear, saved, 'scrolling');
      await tester.tap(term.first);
      await frames(tester);
      final sheet = find.byWidgetPredicate(
        (w) => '${w.key}'.contains('term-sheet-'),
      );
      expect(sheet, findsOneWidget);
      Navigator.of(tester.element(sheet)).pop();
      await frames(tester, 60);
      _notSaid(ear, saved, 'after the glossary closed');
      expect(byKey('lab-saved'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      semantics.dispose();
    });
  }
}
