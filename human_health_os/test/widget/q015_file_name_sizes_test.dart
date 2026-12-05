// Q015 FU-1: on a line that names a file, the words keep the person's text
// size; only the file name, a code, may be drawn smaller, never below 0.8
// of the person's size, and break at its own `_ - .` and spaces. Before,
// a name that did not fit whole at 0.8 drew its whole line at 0.8: in the
// screen matrix at 2× text on 320 dp, "Read from", "3 rows" and "From the
// file" were 20 % smaller than the person's size (six text_scaled_2x
// FAILs). The screen reader still hears the line as written.
// The Genetics "Read from …" line, the Plant chemicals line, the
// Timeline's "From the file …", the import page's "File:" line and its
// summary. 320x640 at 1× and 2× text in every font the app offers, EN and
// TR. Every file here is SYNTHETIC.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/app/human_os_app.dart' show fontFamilyFor;
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';
import 'package:human_health_os/src/presentation/widgets/whole_words.dart';

import 'f005s2_web_restore_test.dart' show FakePicker;
import 'g001_genetics_test.dart' as g;
import 'i001_import_screen_test.dart' show boot, choose, small, tap;
import 'q011_import_whole_words_test.dart' show reveal;
import 'u048_genetics_clinvar_new_file_test.dart' show loadBundledFonts;
import 'u050_code_floor_test.dart' show drawnSizes, expectCodeShown, themedHost;
import 'u051_file_names_test.dart' show detailHost, longName, synthetic;
import 'u051_word_floor_test.dart' show asWritten;

/// The screen matrix's own synthetic names (Q010, Q011), and one wider
/// than a 320 dp line even at 0.8 of 1×.
const genome = 'q010-synthetic-genome.txt';
const plants = 'q010-synthetic-plant-chemicals.csv';
const measurements = 'q011-synthetic-measurements.csv';

/// How many lines were checked with every word of prose at the person's
/// size: the bundled fonts' words fit a 288 dp line at 2×, so these must
/// be most of them (the test font draws every letter 1 em wide, where a
/// long Turkish word may not fit and U042 may draw the words smaller).
var _strict = 0;
var _all = 0;

/// The paragraph keyed [key] names [name] (as drawn, maybe with word
/// joiners and no-break spaces): every character of the name at 0.8 of the
/// person's size or more, and not larger than the words; every word of
/// prose at the person's size wherever it fits whole on the line there
/// (else at least the floor); the name breaks only at its own points; the
/// screen reader gets the line as written.
void expectTwoSizes(
  WidgetTester tester,
  String key,
  String name, {
  required double person,
  required FontChoice font,
  required String written,
}) {
  final f = find.byKey(ValueKey(key));
  expect(f, findsOneWidget, reason: key);
  final p = tester.renderObject<RenderParagraph>(
    find.descendant(of: f, matching: find.byType(RichText)).first,
  );
  final family = fontFamilyFor(font);
  final root = p.text.style!;
  if (family != null) expect(root.fontFamily, family);
  final size = root.fontSize!;
  final full = person * size;
  final shown = p.text.toPlainText();
  // As written; the word joiners and no-break spaces that held the name
  // together may be gone where it breaks.
  String plain(String t) =>
      t.replaceAll('\u2060', '').replaceAll('\u00a0', ' ');
  expect(plain(asWritten(shown)), plain(written), reason: key);
  final sizes = drawnSizes(p);
  expect(sizes.length, shown.length);

  // Where the name is in the drawn text.
  final pattern = name
      .replaceAll('\u2060', '')
      .split('')
      .map((c) => c == '\u00A0' ? '[\u00A0 ]' : RegExp.escape(c))
      .join('[\u2060\u200B]*');
  final m = RegExp(pattern).firstMatch(shown);
  expect(m, isNotNull, reason: '"$name" in "$shown"');
  bool blank(String c) => ' \t\n\r\u00A0\u200B\u2060'.contains(c);

  // The words of prose, measured on their own in the paragraph's font at
  // the person's size: do they all fit the line whole?
  final width = p.size.width;
  final prose = shown
      .replaceRange(m!.start, m.end, ' ')
      .replaceAll('-\n', '')
      .replaceAll('\u200B', '')
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty);
  var fits = true;
  for (final w in prose) {
    final painter = TextPainter(
      text: TextSpan(text: w, style: root),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.linear(person),
      maxLines: 1,
    )..layout();
    if (painter.width > width) fits = false;
    painter.dispose();
  }
  _all++;
  if (fits) _strict++;

  var proseMin = double.infinity;
  for (var i = 0; i < shown.length; i++) {
    if (blank(shown[i]) || (i >= m.start && i < m.end)) continue;
    if (fits) {
      expect(
        sizes[i],
        closeTo(full, 0.01),
        reason:
            '$key, ${font.name}, $person×: "${shown[i]}" at $i of "$shown" '
            'is prose, at the person\'s size (${sizes[i]} of $full px)',
      );
    } else {
      expect(sizes[i], greaterThanOrEqualTo(full * wordFloor - 0.01));
    }
    if (sizes[i] < proseMin) proseMin = sizes[i];
  }
  for (var i = m.start; i < m.end; i++) {
    if (blank(shown[i])) continue;
    expect(
      sizes[i],
      greaterThanOrEqualTo(full * codeFloor - 0.01),
      reason:
          '$key, ${font.name}, $person×: the name is drawn at 0.8 of the '
          'person\'s size or more',
    );
    if (proseMin.isFinite) {
      expect(sizes[i], lessThanOrEqualTo(proseMin + 0.01));
    }
  }
  // No smaller than it must be (Q015 independent review: drawing every
  // name at the floor passed the checks above): a name smaller than the
  // words around it would not fit whole on the line, less the sentence's
  // quotes or colon glued to it, even at a little more than its size.
  final at = [
    for (var i = m.start; i < m.end; i++)
      if (!blank(shown[i])) i,
  ];
  final nameSize = sizes[at.first];
  if (proseMin.isFinite && nameSize < proseMin - 0.01) {
    double wide(String t, double px) {
      final painter = TextPainter(
        text: TextSpan(
          text: t,
          style: root.copyWith(fontSize: px),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      final w = painter.width;
      painter.dispose();
      return w;
    }

    var a = m.start, b = m.end;
    while (a > 0 && !blank(shown[a - 1])) {
      a--;
    }
    while (b < shown.length && !blank(shown[b])) {
      b++;
    }
    final glued = wide(
      shown.substring(a, m.start) + shown.substring(m.end, b),
      proseMin,
    );
    final whole = shown
        .substring(m.start, m.end)
        .replaceAll('​', '')
        .replaceAll('\n', '');
    final larger = nameSize * 1.02 < proseMin ? nameSize * 1.02 : proseMin;
    expect(
      wide(whole, larger),
      greaterThan(width - glued),
      reason:
          '$key, ${font.name}, $person×: "$name" at $nameSize px, smaller '
          'than the words ($proseMin px), would fit whole at $larger px',
    );
  }
  expectCodeShown(p, name, person: person);
  expect(p.didExceedMaxLines, isFalse);
  expect(tester.getRect(f).right, lessThanOrEqualTo(320));
  expect(
    find.bySemanticsLabel(written),
    findsWidgets,
    reason: 'the screen reader hears the line as written',
  );
  expect(tester.takeException(), isNull);
}

void main() {
  tearDownAll(() {
    // Nearly every line was held to the strict rule (150 of 152 when
    // written; the other two hold a word of prose wider than the line at
    // the person's size, which U042 may draw smaller). At most those two
    // (Q015 independent review: "nine in ten" let up to 15 lines take the
    // weaker check unnoticed).
    expect(_all - _strict, lessThanOrEqualTo(2), reason: '$_strict of $_all');
  });

  for (final (locale, lang) in const [
    (Locale('en'), AppLang.en),
    (Locale('tr'), AppLang.tr),
  ]) {
    final s = S(lang);
    for (final scale in const [1.0, 2.0]) {
      final label = '${locale.languageCode}, 320x640, $scale×, every font';

      testWidgets('$label: the import page\'s "File:" line and summary keep '
          'their words at the person\'s size; only the name is smaller', (
        tester,
      ) async {
        small(tester);
        final semantics = tester.ensureSemantics();
        await tester.runAsync(loadBundledFonts);
        for (final file in [measurements, longName]) {
          final services = await boot(tester, FakePicker(synthetic, file));
          for (final font in FontChoice.values) {
            await tester.pumpWidget(
              themedHost(services, locale: locale, text: scale, font: font),
            );
            await tap(tester, 'open-import');
            await choose(tester);
            final line = find.byKey(const ValueKey('import-file-line'));
            await reveal(tester, line);
            final shown = unbrokenFileName(file);
            expectTwoSizes(
              tester,
              'import-file-line',
              shown,
              person: scale,
              font: font,
              written: s.fileImportFileLine(shown),
            );
            if (font == FontChoice.values.last) {
              await tap(tester, 'import-confirm');
              final where = find.byKey(const ValueKey('import-summary-where'));
              await reveal(tester, where);
              expectTwoSizes(
                tester,
                'import-summary-where',
                shown,
                person: scale,
                font: font,
                written: s.fileImportSummaryWhere(shown),
              );
            }
            await tester.pumpWidget(const SizedBox());
          }
        }
        semantics.dispose();
      });

      testWidgets('$label: the Timeline\'s "From the file" line keeps its '
          'words at the person\'s size; only the name is smaller', (
        tester,
      ) async {
        small(tester);
        final semantics = tester.ensureSemantics();
        await tester.runAsync(loadBundledFonts);
        for (final font in FontChoice.values) {
          for (final file in [
            measurements,
            longName,
            'SYNTHETIC export_2026-12-04_full_version12.csv',
          ]) {
            final shown = unbrokenFileName(file);
            await tester.pumpWidget(
              detailHost(
                line: s.importedFromFile(shown),
                name: file,
                text: scale,
                font: font,
              ),
            );
            await tester.pumpAndSettle();
            expectTwoSizes(
              tester,
              'detail',
              shown,
              person: scale,
              font: font,
              written: s.importedFromFile(shown),
            );
          }
        }
        await tester.pumpWidget(const SizedBox());
        semantics.dispose();
      });

      for (final (dna, table) in const [
        (genome, plants),
        (
          'SYNTHETIC_genome_raw_data_2026-12-04_full_version12.txt',
          'SYNTHETIC_plant_chemicals_2026-12-04_full_version12.csv',
        ),
      ]) {
        testWidgets('$label, $dna: Genetics "Read from" and the Plant '
            'chemicals line keep their words at the person\'s size; only the '
            'name is smaller', (tester) async {
          final semantics = tester.ensureSemantics();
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
                  'SYNTHETIC-CHEMICAL-A,Synthetic plant one,Synthetic '
                  'activity\n'
                  'SYNTHETIC-CHEMICAL-B,Synthetic plant two,Synthetic '
                  'activity\n'
                  'SYNTHETIC-CHEMICAL-C,Synthetic plant three,Synthetic '
                  'activity\n',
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
            () =>
                Scrollable.ensureVisible(tester.element(tool), alignment: 0.5),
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
            expectTwoSizes(
              tester,
              'genetics-loaded-from',
              dna,
              person: scale,
              font: font,
              written: s.geneticsLoadedFrom(dna),
            );
          }
          Navigator.of(
            tester.element(find.byKey(const ValueKey('screen-genetics'))),
          ).pop();
          await g.settle(tester);
          final phyto = find.byKey(const ValueKey('tool-phyto'));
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
            () =>
                Scrollable.ensureVisible(tester.element(phyto), alignment: 0.5),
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
            tester.state<ScrollableState>(list).position.jumpTo(0);
            await tester.pumpAndSettle();
            if (loaded.evaluate().isEmpty) {
              await tester.scrollUntilVisible(loaded, 200, scrollable: list);
            }
            await tester.ensureVisible(loaded);
            await tester.pumpAndSettle();
            expectTwoSizes(
              tester,
              'phyto-loaded',
              table,
              person: scale,
              font: font,
              written: s.phytoLoaded(table, 3),
            );
          }
          await tester.pumpWidget(const SizedBox());
          semantics.dispose();
        });
      }
    }
  }
}
