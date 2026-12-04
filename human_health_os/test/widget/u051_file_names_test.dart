// U051 (U050 FU-2): a long file name with no spaces is never drawn below
// 0.8 of the person's text size and never runs past the line. Before
// U051 the import page's "File:" line, its summary and the Genetics and
// Plant chemicals "Read from …" lines drew the name as prose: at 2× text
// on a 320 dp phone it was shrunk to fit whole (well below the person's
// size), or ran past the line. Now the name is a code: at 0.8 of the
// person's size it breaks at its own `_ - .` and spaces, or inside a part
// only where that part is wider than the line. Only the display changes:
// the name kept in each record's provenance stays the plain name.
// 320x640 at 1× and 2× text, in every font the app offers, EN and TR.
// Every file here is SYNTHETIC.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/app/human_os_app.dart' show fontFamilyFor;
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';
import 'package:human_health_os/src/presentation/theme/human_os_theme.dart';
import 'package:human_health_os/src/presentation/widgets/record_row.dart';

import 'f005s2_web_restore_test.dart' show FakePicker;
import 'g001_genetics_test.dart' as g;
import 'i001_import_screen_test.dart' show boot, choose, small, tap;
import 'q011_import_whole_words_test.dart' show reveal;
import 'u048_genetics_clinvar_new_file_test.dart' show loadBundledFonts;
import 'u050_code_floor_test.dart' show drawnScale, expectCodeShown, themedHost;
import 'u051_word_floor_test.dart' show asWritten;

/// No spaces, and wider than a 320 dp line at 0.8 of 1×.
const longName = 'SYNTHETIC_measurements_export_2026-12-04_full_version12.csv';

const synthetic =
    'date,kind,value,unit\n'
    '2025-11-30 07:45,Body weight,72.4,kg\n';

/// The paragraph keyed [key]: the name at 0.8 of the person's size or
/// more, broken only at its own break points, inside the window.
void expectNameIn(
  WidgetTester tester,
  String key,
  String name, {
  required double person,
  required FontChoice font,
}) {
  final f = find.byKey(ValueKey(key));
  expect(f, findsOneWidget, reason: key);
  final p = tester.renderObject<RenderParagraph>(
    find.descendant(of: f, matching: find.byType(RichText)).first,
  );
  final family = fontFamilyFor(font);
  if (family != null) expect(p.text.style?.fontFamily, family);
  expect(
    drawnScale(p),
    greaterThanOrEqualTo(person * 0.8 - 0.001),
    reason: '$key, ${font.name}: the name is drawn at 0.8 or more',
  );
  expectCodeShown(p, name, person: person);
  expect(p.didExceedMaxLines, isFalse);
  expect(tester.getRect(f).right, lessThanOrEqualTo(320));
  expect(tester.takeException(), isNull);
}

/// [line] in a record's detail, as the Timeline draws it.
Widget detailHost({
  required String line,
  required String name,
  required double text,
  required FontChoice font,
}) => MaterialApp(
  supportedLocales: const [Locale('en'), Locale('tr')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  theme: buildHumanOsTheme(Brightness.dark, fontFamily: fontFamilyFor(font)),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(text)),
    child: child!,
  ),
  home: Scaffold(
    body: Padding(
      padding: const EdgeInsets.all(16),
      child: DetailLine(
        line,
        key: const ValueKey('detail'),
        fileName: unbrokenFileName(name),
      ),
    ),
  ),
);

void main() {
  for (final (locale, lang) in const [
    (Locale('en'), AppLang.en),
    (Locale('tr'), AppLang.tr),
  ]) {
    final s = S(lang);

    // The top bar is chrome: at 3× text its title (words at 0.8 of the
    // person's size, broken between syllables) filled the whole 640 dp
    // window in Turkish, leaving the page no room. It keeps to half.
    for (final scale in const [2.0, 3.0]) {
      testWidgets('${locale.languageCode}, 320x640, $scale×: the import '
          'page\'s top bar takes at most half the window; its title is '
          'read as written', (tester) async {
        small(tester);
        final semantics = tester.ensureSemantics();
        final services = await boot(tester, FakePicker(synthetic, longName));
        await tester.pumpWidget(
          themedHost(
            services,
            locale: locale,
            text: scale,
            font: FontChoice.system,
          ),
        );
        await tap(tester, 'open-import');
        final bar = find.byType(AppBar);
        expect(tester.getSize(bar).height, lessThanOrEqualTo(320));
        final title = find.descendant(
          of: bar,
          matching: find.byWidgetPredicate(
            (w) =>
                w is RichText &&
                RegExp(r'\p{L}', unicode: true).hasMatch(w.text.toPlainText()),
          ),
        );
        final p = tester.renderObject<RenderParagraph>(title.first);
        expect(p.didExceedMaxLines, isFalse);
        expect(asWritten(p.text.toPlainText()), s.fileImportTitle);
        expect(
          find.bySemanticsLabel(s.fileImportTitle),
          findsWidgets,
          reason: 'the title as written, without the layout\'s hyphens',
        );
        if (scale == 2.0) {
          // Not capped at 2×: the U051 rule, never below the floor.
          expect(drawnScale(p), greaterThanOrEqualTo(scale * 0.8 - 0.001));
        }
        // The page keeps room: its first paragraph is on screen.
        expect(
          tester.getRect(find.byKey(const ValueKey('screen-import'))).height,
          greaterThan(300),
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        semantics.dispose();
      });
    }

    for (final scale in const [1.0, 2.0]) {
      final name = '${locale.languageCode}, 320x640, $scale×, every font';

      testWidgets('$name: the import page names a long file at 0.8 of the '
          'person\'s size or more; the record keeps the plain name', (
        tester,
      ) async {
        small(tester);
        await tester.runAsync(loadBundledFonts);
        final services = await boot(tester, FakePicker(synthetic, longName));
        for (final font in FontChoice.values) {
          await tester.pumpWidget(
            themedHost(services, locale: locale, text: scale, font: font),
          );
          await tap(tester, 'open-import');
          await choose(tester);
          final line = find.byKey(const ValueKey('import-file-line'));
          await reveal(tester, line);
          expectNameIn(
            tester,
            'import-file-line',
            longName,
            person: scale,
            font: font,
          );
          if (font == FontChoice.values.last) {
            await tap(tester, 'import-confirm');
            final where = find.byKey(const ValueKey('import-summary-where'));
            await reveal(tester, where);
            expectNameIn(
              tester,
              'import-summary-where',
              longName,
              person: scale,
              font: font,
            );
            final saved = await tester.runAsync(
              () => services.heartbeat.repository.records(services.self.id),
            );
            expect(saved, isNotEmpty);
            for (final r in saved!) {
              expect(r.provenance.sourceId, longName);
            }
          }
          await tester.pumpWidget(const SizedBox());
        }
      });

      testWidgets('$name: a record\'s "from file" line names a long file at '
          '0.8 of the person\'s size or more', (tester) async {
        small(tester);
        final semantics = tester.ensureSemantics();
        await tester.runAsync(loadBundledFonts);
        for (final font in FontChoice.values) {
          for (final file in [longName, 'SYNTHETIC export_2026-12-04.csv']) {
            await tester.pumpWidget(
              detailHost(
                line: s.importedFromFile(unbrokenFileName(file)),
                name: file,
                text: scale,
                font: font,
              ),
            );
            await tester.pumpAndSettle();
            expectNameIn(
              tester,
              'detail',
              unbrokenFileName(file),
              person: scale,
              font: font,
            );
            // The screen reader hears the line as written.
            expect(
              tester.getSemantics(find.byKey(const ValueKey('detail'))).label,
              isNot(contains('-\n')),
            );
          }
        }
        await tester.pumpWidget(const SizedBox());
        semantics.dispose();
      });

      testWidgets('$name: Genetics and Plant chemicals name a long file at '
          '0.8 of the person\'s size or more', (tester) async {
        const dna = 'SYNTHETIC_genome_raw_data_2026-12-04_full_version12.txt';
        const table = 'SYNTHETIC_plant_chemicals_2026-12-04_full_version12.csv';
        await g.open(
          tester,
          g.FakePicker([
            (
              dna,
              utf8.encode(
                '# SYNTHETIC: invented ids, not a person\'s data\n'
                '# rsid\tchromosome\tposition\tgenotype\n'
                'rs9100000001\t1\t110001\tAG\n',
              ),
            ),
            (
              table,
              utf8.encode(
                'Chemical,Plant,Activity\n'
                'SYNTHETIC-CHEMICAL-A,Synthetic plant one,Synthetic activity\n',
              ),
            ),
          ]),
          size: const Size(320, 640),
          textScale: scale,
          locale: locale,
          stayOnToday: true,
        );
        await tester.runAsync(loadBundledFonts);
        final tool = find.byKey(const ValueKey('tool-genetics'));
        await tester.runAsync(
          () => Scrollable.ensureVisible(tester.element(tool), alignment: 0.5),
        );
        await tester.pumpAndSettle();
        await tester.tap(tool);
        await g.settle(tester);
        await g.tap(tester, 'genetics-choose');
        final controller = AppearanceScope.maybeOf(
          tester.element(find.byKey(const ValueKey('screen-genetics'))),
        )!;
        for (final font in FontChoice.values) {
          await controller.update(controller.value.copyWith(font: font));
          await tester.pumpAndSettle();
          // From the top: the lazy list builds the line on the way down.
          tester
              .state<ScrollableState>(
                find
                    .descendant(
                      of: find.byKey(const ValueKey('screen-genetics')),
                      matching: find.byType(Scrollable),
                    )
                    .first,
              )
              .position
              .jumpTo(0);
          await tester.pumpAndSettle();
          await g.reveal(
            tester,
            find.byKey(const ValueKey('genetics-loaded-from')),
          );
          expectNameIn(
            tester,
            'genetics-loaded-from',
            dna,
            person: scale,
            font: font,
          );
        }
        // Back, then Plant chemicals with the second file.
        Navigator.of(
          tester.element(find.byKey(const ValueKey('screen-genetics'))),
        ).pop();
        await g.settle(tester);
        final phyto = find.byKey(const ValueKey('tool-phyto'));
        // Just above Genetics (as Q010 reaches it).
        await tester.scrollUntilVisible(
          phyto,
          -200,
          scrollable: find
              .descendant(
                of: find.byKey(const ValueKey('screen-today')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.runAsync(
          () => Scrollable.ensureVisible(tester.element(phyto), alignment: 0.5),
        );
        await tester.pumpAndSettle();
        await tester.tap(phyto);
        await g.settle(tester);
        final load = find.byKey(const ValueKey('phyto-load'));
        await tester.runAsync(
          () => Scrollable.ensureVisible(
            tester.element(load),
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(load);
        await g.settle(tester);
        for (final font in FontChoice.values) {
          await controller.update(controller.value.copyWith(font: font));
          await tester.pumpAndSettle();
          final loaded = find.byKey(const ValueKey('phyto-loaded'));
          final list = find
              .descendant(
                of: find.byKey(const ValueKey('screen-phyto')),
                matching: find.byType(Scrollable),
              )
              .first;
          // From the top: the lazy list builds the line on the way down.
          tester.state<ScrollableState>(list).position.jumpTo(0);
          await tester.pumpAndSettle();
          if (loaded.evaluate().isEmpty) {
            await tester.scrollUntilVisible(loaded, 200, scrollable: list);
          }
          await tester.ensureVisible(loaded);
          await tester.pumpAndSettle();
          expectNameIn(
            tester,
            'phyto-loaded',
            table,
            person: scale,
            font: font,
          );
        }
        expect(s.phytoLoaded(table, 1), contains(table));
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
