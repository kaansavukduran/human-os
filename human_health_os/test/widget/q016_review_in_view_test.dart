// Q016 independent review: the save line on a sheet is brought into view
// whenever no field is (InViewWhenShown), including an error that names a
// field without a text box of its own (Nutrition's label basis is a row of
// chips), and again on each refused press, not only when the words change
// (a person who scrolled up and pressed Save again saw nothing happen).
// EN at 320x640, 1× and 2× text. Synthetic data only.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import '../data/s003_hanging_write_test.dart' show HangingSink;
import 'q016_full_store_test.dart' show QuotaSlots, expectInView, startApp;
import 'u052_screen_save_states_test.dart'
    show byKey, pressSave, sheets, start, type;

/// The sheet's own scrollable, moved back to its top (as a person scrolls
/// up to look at the first fields again).
Future<void> scrollSheetToTop(WidgetTester tester, String inSheet) async {
  final scrollable = find
      .ancestor(of: byKey(inSheet), matching: find.byType(Scrollable))
      .first;
  final pos = tester.state<ScrollableState>(scrollable).position;
  pos.jumpTo(pos.minScrollExtent);
  await tester.pump();
}

void main() {
  final s = S(AppLang.en);
  for (final scale in [1.0, 2.0]) {
    testWidgets('nutrition $scale×: a label value without its basis (an '
        'error on the chips, no text box) is said in view', (tester) async {
      await start(
        tester,
        HangingSink(),
        language: LanguageChoice.en,
        textScale: scale,
      );
      final nutrition = sheets.firstWhere((x) => x.name == 'nutrition');
      await nutrition.open(tester);
      await nutrition.fill(tester);
      await type(tester, 'food-n-energyKcal', '120');
      await scrollSheetToTop(tester, 'food-what');
      await pressSave(tester, nutrition.save);
      await tester.pump();
      final line = byKey(nutrition.error);
      expect(
        tester.widget<Text>(line).data,
        s.inputError('FOOD_LABEL_BASIS_REQUIRED'),
      );
      expectInView(tester, line, 'nutrition: the basis error after Save');
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('nutrition 1×: an error on a text field brings that field into '
      'view, not the line repeating it (no scroll fight)', (tester) async {
    await start(
      tester,
      HangingSink(),
      language: LanguageChoice.en,
      textScale: 1,
    );
    final nutrition = sheets.firstWhere((x) => x.name == 'nutrition');
    await nutrition.open(tester);
    await nutrition.fill(tester);
    await type(tester, 'food-n-energyKcal', 'abc');
    await scrollSheetToTop(tester, 'food-what');
    await pressSave(tester, nutrition.save);
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(byKey(nutrition.error)).data,
      s.inputError('FOOD_NUTRIENT_NOT_A_NUMBER'),
    );
    final field = byKey('food-n-energyKcal');
    expectInView(tester, field, 'nutrition: the field the error is about');
    expect(
      tester.widget<TextField>(field).focusNode!.hasFocus,
      isTrue,
      reason: 'the field takes focus (G-73)',
    );
    await tester.pumpWidget(const SizedBox());
  });

  for (final sheet in sheets) {
    testWidgets('${sheet.name} 1×: the same refusal pressed again after '
        'scrolling up is brought into view again', (tester) async {
      final slots = QuotaSlots();
      await startApp(tester, slots, language: LanguageChoice.en, textScale: 1);
      await sheet.open(tester);
      await sheet.fill(tester);
      slots.fill();
      await pressSave(tester, sheet.save);
      await tester.pump();
      final line = byKey(sheet.error);
      expect(
        tester.widget<Text>(line).data,
        s.inputError('VAULT_WRITE_FAILED'),
      );
      expectInView(tester, line, '${sheet.name}: first refusal');

      // Up to the sheet's title, where the line is out of view on a long
      // sheet; Save again, refused again with the same words.
      await scrollSheetToTop(tester, sheet.error);
      await pressSave(tester, sheet.save);
      await tester.pump();
      expectInView(tester, line, '${sheet.name}: second refusal');
      await tester.pumpWidget(const SizedBox());
    });
  }
}
