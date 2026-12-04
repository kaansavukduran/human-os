// U050 (Q011 FU-3): icons beside text grow with the person's text size, up
// to twice their own size, so a 2× line stays balanced. Before U050 they
// kept their 1× size at any text size.
// - Through the theme (the real app): a button's icon next to its label
//   (Genetics, "Choose file": 18 dp at 1×) and an icon without a size of
//   its own in a row of text (the Today tool row's chevron: 24 dp).
// - Through TextIcon: an icon with its own size (the import preview's
//   status icon: 20 dp at 1×).
// At 3× text they stop at 2×. Icon buttons and the navigation keep their
// size. 320x640 at 1× and 2× text, in every font, EN and TR: nothing
// overflows and every label is drawn whole. The files are SYNTHETIC.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';
import 'package:human_health_os/src/presentation/widgets/text_icon.dart';

import 'f005s2_web_restore_test.dart' show FakePicker;
import 'g001_genetics_test.dart' as g;
import 'i001_import_screen_test.dart' show boot, choose, small, tap;
import 'q011_import_whole_words_test.dart' show reveal;
import 'u048_genetics_clinvar_new_file_test.dart' show loadBundledFonts;
import 'u050_code_floor_test.dart' show themedHost;

/// The drawn size of the icon [icon] under [of].
double iconSize(WidgetTester tester, Finder of, IconData icon) => tester
    .getSize(
      find.descendant(
        of: of,
        matching: find.byWidgetPredicate((w) => w is Icon && w.icon == icon),
      ),
    )
    .width;

/// No text under [of] is cut, and [of] ends inside 320 dp.
void expectWhole(WidgetTester tester, Finder of) {
  for (final e
      in find.descendant(of: of, matching: find.byType(RichText)).evaluate()) {
    expect((e.renderObject! as RenderParagraph).didExceedMaxLines, isFalse);
  }
  expect(tester.getRect(of).right, lessThanOrEqualTo(320));
}

void main() {
  test('growth: the text size, between 1× and 2×', () {
    expect(iconGrowth(TextScaler.noScaling), 1);
    expect(iconGrowth(const TextScaler.linear(0.85)), 1);
    expect(iconGrowth(const TextScaler.linear(1.3)), closeTo(1.3, 1e-9));
    expect(iconGrowth(const TextScaler.linear(2)), 2);
    expect(iconGrowth(const TextScaler.linear(3.2)), maxIconGrowth);
  });

  for (final (locale, lang) in const [
    (Locale('en'), AppLang.en),
    (Locale('tr'), AppLang.tr),
  ]) {
    for (final scale in const [1.0, 2.0, 3.0]) {
      final grow = scale > 2 ? 2.0 : scale;
      // 1× and 2× in every font; 3× (the limit) in the device font.
      final fonts = scale > 2 ? const [FontChoice.system] : FontChoice.values;
      final name = '${locale.languageCode}, 320x640, $scale×';

      testWidgets('$name: Today\'s tool-row chevron and Genetics\' button '
          'icon grow ×$grow (theme), in ${fonts.length} font(s)', (
        tester,
      ) async {
        await g.open(
          tester,
          g.FakePicker([
            (
              'u050-synthetic.txt',
              utf8.encode(
                '# SYNTHETIC: invented ids\n# rsid\tchromosome\tposition\t'
                'genotype\nrs9100001\t1\t110001\tAG\n',
              ),
            ),
          ]),
          size: const Size(320, 640),
          textScale: scale,
          locale: locale,
          stayOnToday: true,
        );
        final tool = find.byKey(const ValueKey('tool-genetics'));
        await tester.runAsync(
          () => Scrollable.ensureVisible(tester.element(tool), alignment: 0.5),
        );
        await tester.pumpAndSettle();
        final controller = AppearanceScope.maybeOf(tester.element(tool))!;
        await tester.runAsync(loadBundledFonts);
        for (final font in fonts) {
          await controller.update(controller.value.copyWith(font: font));
          await tester.pumpAndSettle();
          await tester.runAsync(
            () =>
                Scrollable.ensureVisible(tester.element(tool), alignment: 0.5),
          );
          await tester.pumpAndSettle();
          expect(
            iconSize(tester, tool, Icons.chevron_right),
            closeTo(24 * grow, 0.01),
            reason: font.name,
          );
          expectWhole(tester, tool);
          expect(tester.takeException(), isNull);
        }
        await tester.tap(tool);
        await g.settle(tester);
        final button = find.byKey(const ValueKey('genetics-choose'));
        for (final font in fonts) {
          await controller.update(controller.value.copyWith(font: font));
          await tester.pumpAndSettle();
          await g.reveal(tester, button);
          expect(
            iconSize(tester, button, Icons.folder_open_outlined),
            closeTo(18 * grow, 0.01),
            reason: font.name,
          );
          expect(
            find.descendant(
              of: button,
              matching: find.text(S(lang).geneticsChoose),
            ),
            findsOneWidget,
          );
          expectWhole(tester, button);
          expect(tester.takeException(), isNull);
        }
        // The top bar's back button is an icon button: it keeps 24 dp.
        expect(
          tester.getSize(find.byType(BackButtonIcon)).width,
          lessThanOrEqualTo(24),
        );
        await tester.pumpWidget(const SizedBox());
      });

      testWidgets('$name: the import preview\'s status icon grows ×$grow '
          '(TextIcon), in ${fonts.length} font(s)', (tester) async {
        small(tester);
        await tester.runAsync(loadBundledFonts);
        final services = await boot(
          tester,
          FakePicker(
            'date,kind,value,unit\n2025-11-30 07:45,Body weight,72.4,kg\n',
            'u050.csv',
          ),
        );
        for (final font in fonts) {
          await tester.pumpWidget(
            themedHost(services, locale: locale, text: scale, font: font),
          );
          await tap(tester, 'open-import');
          await choose(tester);
          final row = find.byKey(const ValueKey('import-row-2'));
          await reveal(tester, row);
          expect(
            iconSize(tester, row, Icons.add_circle_outline),
            closeTo(20 * grow, 0.01),
            reason: font.name,
          );
          expectWhole(tester, row);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        }
      });
    }
  }
}
