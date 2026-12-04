// U048 (P001 review P-3): ClinVar is read against one DNA file's rsIDs and
// only its matches are kept. When another file is loaded, those results
// are dropped and a note asks to load ClinVar again; Clear drops them too.
// Results computed for another file are never shown. Two SYNTHETIC DNA
// files with different invented rsIDs and a SYNTHETIC ClinVar summary,
// all generated here. EN and TR.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/app/human_os_app.dart' show fontFamilyFor;
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f004_labs_test.dart' show interpretive, judged;
import 'g001_genetics_test.dart' show FakePicker, open, tap, reveal, settle;

/// A SYNTHETIC raw DNA file whose rsIDs are `rs<base>` … `rs<base + 7>`.
String syntheticDna(int base) {
  final b = StringBuffer(
    '# SYNTHETIC test genome: invented rsIDs, not a person\'s data\n'
    '# rsid\tchromosome\tposition\tgenotype\n',
  );
  for (var i = 0; i < 8; i++) {
    b.writeln('rs${base + i}\t15\t${27000000 + base % 1000 + i}\tCT');
  }
  return b.toString();
}

const _columns = [
  'AlleleID', 'Type', 'Name', 'GeneID', 'GeneSymbol', 'HGNC_ID', //
  'ClinicalSignificance', 'ClinSigSimple', 'LastEvaluated', 'RS# (dbSNP)',
  'nsv/esv (dbVar)', 'RCVaccession', 'PhenotypeIDS', 'PhenotypeList',
  'Origin', 'OriginSimple', 'Assembly', 'ChromosomeAccession', 'Chromosome',
  'Start', 'Stop', 'ReferenceAllele', 'AlternateAllele', 'Cytogenetic',
  'ReviewStatus', 'NumberSubmitters', 'Guidelines', 'TestedInGTR',
  'OtherIDs', 'SubmitterCategories', 'VariationID', 'PositionVCF',
  'ReferenceAlleleVCF', 'AlternateAlleleVCF',
];

/// A SYNTHETIC ClinVar variant summary with one entry per rsID number in
/// [rs] (VariationID = the rsID number).
String syntheticClinVar(List<int> rs) {
  final b = StringBuffer('#${_columns.join('\t')}\n');
  for (final n in rs) {
    final f = {
      'AlleleID': '$n',
      'GeneSymbol': 'SYNTH$n',
      'ClinicalSignificance': 'Uncertain significance',
      'RS# (dbSNP)': '$n',
      'PhenotypeList': 'Synthetic condition $n',
      'Assembly': 'GRCh37',
      'Chromosome': '15',
      'ReviewStatus': 'criteria provided, single submitter',
      'VariationID': '$n',
      'PositionVCF': '${27000000 + n % 1000}',
      'ReferenceAlleleVCF': 'C',
      'AlternateAlleleVCF': 'T',
    };
    b.writeln([for (final c in _columns) f[c] ?? '-'].join('\t'));
  }
  return b.toString();
}

/// The app's bundled reading fonts.
Future<void> loadBundledFonts() async {
  for (final (family, files) in const [
    ('AtkinsonHyperlegibleNext', ['AtkinsonHyperlegibleNext-Regular.ttf']),
    ('Lexend', ['Lexend-Regular.ttf']),
    ('OpenDyslexic', ['OpenDyslexic-Regular.otf']),
  ]) {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(rootBundle.load('assets/fonts/$f'));
    }
    await loader.load();
  }
}

const a = 7100000;
const b = 7200000;

Finder card(int n) => find.byKey(ValueKey('clinvar-rs$n-$n'));

Future<void> loadClinVar(WidgetTester tester) async {
  await tap(tester, 'clinvar-load');
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 200)),
  );
  await settle(tester);
}

void main() {
  for (final (locale, lang) in const [
    (Locale('en'), AppLang.en),
    (Locale('tr'), AppLang.tr),
  ]) {
    testWidgets('${lang.name}: a new DNA file drops the earlier file\'s '
        'ClinVar results with a note; loading ClinVar again matches the new '
        'file; Clear drops them', (tester) async {
      final s = S(lang);
      // Each file's ClinVar entries; the summary lists both files' rsIDs.
      final clinvar = utf8.encode(
        syntheticClinVar([a + 1, a + 2, b + 3, b + 4, b + 5]),
      );
      await open(
        tester,
        FakePicker([
          ('a.txt', utf8.encode(syntheticDna(a))),
          ('variant_summary.txt', clinvar),
          ('b.txt', utf8.encode(syntheticDna(b))),
          ('variant_summary.txt', clinvar),
          ('a.txt', utf8.encode(syntheticDna(a))),
        ]),
        locale: locale,
      );

      // File A, then ClinVar: A's two entries.
      await tap(tester, 'genetics-choose');
      await loadClinVar(tester);
      await reveal(tester, find.byKey(const ValueKey('clinvar-counts')));
      expect(find.text(s.clinvarCounts(6, 2)), findsOneWidget);
      await reveal(tester, card(a + 1));
      expect(card(a + 1), findsOneWidget);
      expect(find.byKey(const ValueKey('clinvar-cleared')), findsNothing);

      // File B: nothing read for A is shown, and the note says so.
      await tap(tester, 'genetics-choose');
      expect(find.byKey(const ValueKey('genetics-loaded-from')), findsOne);
      await reveal(tester, find.byKey(const ValueKey('clinvar-cleared')));
      expect(find.text(s.clinvarClearedForNewFile), findsOneWidget);
      for (final n in [a + 1, a + 2, b + 3, b + 4, b + 5]) {
        expect(card(n), findsNothing, reason: 'rs$n');
      }
      expect(find.byKey(const ValueKey('clinvar-counts')), findsNothing);
      expect(find.textContaining('Synthetic condition'), findsNothing);

      // ClinVar again: matched against B's rsIDs, the note gone.
      await loadClinVar(tester);
      await reveal(tester, find.byKey(const ValueKey('clinvar-counts')));
      expect(find.text(s.clinvarCounts(6, 3)), findsOneWidget);
      expect(find.byKey(const ValueKey('clinvar-cleared')), findsNothing);
      for (final n in [b + 3, b + 4, b + 5]) {
        await reveal(tester, card(n));
        expect(card(n), findsOneWidget, reason: 'rs$n');
      }
      expect(card(a + 1), findsNothing);
      expect(card(a + 2), findsNothing);

      // Clear, then A again: no ClinVar result and no note.
      await tap(tester, 'genetics-clear');
      expect(find.byKey(const ValueKey('clinvar-counts')), findsNothing);
      await tap(tester, 'genetics-choose');
      expect(find.byKey(const ValueKey('genetics-loaded-from')), findsOne);
      await reveal(tester, find.byKey(const ValueKey('clinvar-load')));
      expect(find.byKey(const ValueKey('clinvar-counts')), findsNothing);
      expect(find.byKey(const ValueKey('clinvar-cleared')), findsNothing);
      expect(find.textContaining('Synthetic condition'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  // U048 review: the note at 320x640 with 2× text, EN and TR, in every
  // font choice: drawn whole (no line limit), no word broken across lines
  // ("karşılaştırmak" was, in OpenDyslexic), and all of it inside the
  // list's window once revealed.
  for (final (locale, lang) in const [
    (Locale('en'), AppLang.en),
    (Locale('tr'), AppLang.tr),
  ]) {
    testWidgets('${lang.name}, 320x640, 2× text: the ClinVar note is whole', (
      tester,
    ) async {
      final s = S(lang);
      final clinvar = utf8.encode(syntheticClinVar([a + 1, a + 2]));
      await open(
        tester,
        FakePicker([
          ('a.txt', utf8.encode(syntheticDna(a))),
          ('variant_summary.txt', clinvar),
          ('b.txt', utf8.encode(syntheticDna(b))),
        ]),
        size: const Size(320, 640),
        textScale: 2.0,
        locale: locale,
      );
      await tap(tester, 'genetics-choose');
      await loadClinVar(tester);
      await tap(tester, 'genetics-choose');
      final note = find.byKey(const ValueKey('clinvar-cleared'));
      await reveal(tester, note);
      expect(tester.takeException(), isNull);

      final words = s.clinvarClearedForNewFile;
      final list = tester.getRect(
        find
            .descendant(
              of: find.byKey(const ValueKey('screen-genetics')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      // With the test font and with each bundled font (every glyph of the
      // test font is a square, so its longer words only fit drawn smaller).
      final controller = AppearanceScope.maybeOf(tester.element(note))!;
      await tester.runAsync(loadBundledFonts);
      for (final font in FontChoice.values) {
        await controller.update(controller.value.copyWith(font: font));
        await tester.pumpAndSettle();
        // From the top: the lazy list builds the note again on the way.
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
        await reveal(tester, note);
        final p = tester.renderObject<RenderParagraph>(
          find.descendant(of: note, matching: find.byType(RichText)),
        );
        expect(p.text.toPlainText(), words);
        final family = fontFamilyFor(font);
        if (family != null) expect(p.text.style?.fontFamily, family);
        expect(p.maxLines, isNull);
        expect(p.didExceedMaxLines, isFalse);
        var from = 0;
        for (final w in words.split(' ')) {
          final i = words.indexOf(w, from);
          from = i + w.length;
          final boxes = p.getBoxesForSelection(
            TextSelection(baseOffset: i, extentOffset: from),
          );
          expect(
            {for (final b in boxes) b.top.round()},
            hasLength(1),
            reason: '${font.name}: "$w" stays on one line',
          );
        }
        // The whole note fits the screen's width and, in a real font, the
        // list's window (the test font's square glyphs make it taller).
        final box = tester.getRect(note);
        expect(box.right, lessThanOrEqualTo(320), reason: font.name);
        if (family != null) {
          expect(box.top, greaterThanOrEqualTo(list.top), reason: font.name);
          expect(box.bottom, lessThanOrEqualTo(list.bottom), reason: font.name);
        }
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  test('the note is plain and judges nothing, EN and TR', () {
    expect(
      S(AppLang.en).clinvarClearedForNewFile,
      isNot(S(AppLang.tr).clinvarClearedForNewFile),
    );
    for (final lang in AppLang.values) {
      final w = S(lang).clinvarClearedForNewFile;
      expect(w, contains('ClinVar'));
      expect(interpretive.hasMatch(w), isFalse, reason: w);
      expect(judged.hasMatch(w), isFalse, reason: w);
    }
  });
}
