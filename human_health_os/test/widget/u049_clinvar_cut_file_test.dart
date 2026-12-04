// U049 (Q012 review finding 1, "missing is not zero"): a ClinVar file cut
// short, for example by an interrupted download, is refused with a plain
// reason, and nothing from it is counted or shown. Before U049 the page
// said "N lines read; M entries match" from the part that was there, so a
// variant past the cut looked as if ClinVar had no entry for it.
// - .gz cut at half, and .gz without its 8-byte trailer: refused.
// - .txt whose last row was cut off (no line break, fewer fields): refused.
// - A whole .gz of several members is still read.
// - The reason is drawn whole at 320x640 with 2× text in every font.
// The picker gives the file as the system chooser does (Stream<Uint8List>
// in small chunks). SYNTHETIC files (invented rsIDs). EN and TR.
import 'dart:convert';
import 'dart:io' show gzip;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/app/human_os_app.dart' show fontFamilyFor;
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f004_labs_test.dart' show interpretive, judged;
import 'g001_genetics_test.dart' show open, tap, reveal, settle;
import 'q012_clinvar_byte_stream_test.dart' show StreamingPicker;
import 'u048_genetics_clinvar_new_file_test.dart'
    show loadBundledFonts, syntheticClinVar, syntheticDna;

const a = 7500000;

/// Three entries that match the DNA file, then SYNTHETIC rows that match
/// nothing, so a cut file still holds the three matches.
final clinvarText = syntheticClinVar([
  a + 1,
  a + 2,
  a + 3,
  for (var i = 0; i < 400; i++) 9300000 + i,
]);

Future<void> loadClinVar(WidgetTester tester) async {
  await tap(tester, 'clinvar-load');
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 400)),
  );
  await settle(tester);
}

void main() {
  final text = utf8.encode(clinvarText);
  final gz = gzip.encode(text);
  final lastRow = clinvarText.lastIndexOf('\n', clinvarText.length - 2) + 1;
  final cases = [
    (
      'a .gz cut at half',
      'variant_summary.txt.gz',
      gz.sublist(0, gz.length ~/ 2),
    ),
    (
      'a .gz without its 8-byte trailer',
      'variant_summary.txt.gz',
      gz.sublist(0, gz.length - 8),
    ),
    (
      'a .txt whose last row was cut off',
      'variant_summary.txt',
      utf8.encode(clinvarText.substring(0, lastRow + 20)),
    ),
  ];

  for (final (locale, lang) in const [
    (Locale('en'), AppLang.en),
    (Locale('tr'), AppLang.tr),
  ]) {
    for (final (what, name, bytes) in cases) {
      testWidgets('${lang.name}: $what is refused as incomplete; nothing '
          'from it is counted or shown', (tester) async {
        final s = S(lang);
        final picker = StreamingPicker([
          ('a.txt', utf8.encode(syntheticDna(a))),
          (name, bytes),
        ]);
        await open(tester, picker, locale: locale);
        await tap(tester, 'genetics-choose');
        final before = picker.releases;
        await loadClinVar(tester);
        final refusal = find.byKey(const ValueKey('clinvar-refusal'));
        await reveal(tester, refusal);
        expect(find.text(s.clinvarRefusal('INCOMPLETE')), findsOneWidget);
        expect(find.byKey(const ValueKey('clinvar-counts')), findsNothing);
        expect(find.textContaining('SYNTH${a + 1}'), findsNothing);
        expect(find.textContaining('Synthetic condition'), findsNothing);
        expect(picker.releases, before + 1);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }

    testWidgets('${lang.name}: a whole .gz of several members is read', (
      tester,
    ) async {
      final s = S(lang);
      final third = text.length ~/ 3;
      final multi = [
        ...gzip.encode(text.sublist(0, third)),
        ...gzip.encode(const <int>[]),
        ...gzip.encode(text.sublist(third)),
      ];
      final picker = StreamingPicker([
        ('a.txt', utf8.encode(syntheticDna(a))),
        ('variant_summary.txt.gz', multi),
      ]);
      await open(tester, picker, locale: locale);
      await tap(tester, 'genetics-choose');
      await loadClinVar(tester);
      final counts = find.byKey(const ValueKey('clinvar-counts'));
      await reveal(tester, counts);
      expect(find.text(s.clinvarCounts(404, 3)), findsOneWidget);
      expect(find.byKey(const ValueKey('clinvar-refusal')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    // The reason at 320x640 with 2× text, in every font choice: drawn whole
    // (no line limit) and no word broken across lines.
    testWidgets('${lang.name}, 320x640, 2× text: the reason is whole', (
      tester,
    ) async {
      final s = S(lang);
      await open(
        tester,
        StreamingPicker([
          ('a.txt', utf8.encode(syntheticDna(a))),
          (cases.first.$2, cases.first.$3),
        ]),
        size: const Size(320, 640),
        textScale: 2.0,
        locale: locale,
      );
      await tap(tester, 'genetics-choose');
      await loadClinVar(tester);
      final refusal = find.byKey(const ValueKey('clinvar-refusal'));
      await reveal(tester, refusal);
      final words = s.clinvarRefusal('INCOMPLETE');
      final controller = AppearanceScope.maybeOf(tester.element(refusal))!;
      await tester.runAsync(loadBundledFonts);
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
        await reveal(tester, refusal);
        final p = tester.renderObject<RenderParagraph>(
          find.descendant(of: refusal, matching: find.byType(RichText)),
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
        expect(tester.getRect(refusal).right, lessThanOrEqualTo(320));
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  test('the reason is plain, complete and judges nothing, EN and TR', () {
    final en = S(AppLang.en).clinvarRefusal('INCOMPLETE');
    final tr = S(AppLang.tr).clinvarRefusal('INCOMPLETE');
    expect(en, isNot(tr));
    expect(en, contains('incomplete'));
    expect(tr, contains('eksik'));
    for (final w in [en, tr]) {
      expect(w, isNot(S(AppLang.en).clinvarRefusal('READ_FAILED')));
      expect(w.trim().endsWith('.'), isTrue);
      expect(interpretive.hasMatch(w), isFalse, reason: w);
      expect(judged.hasMatch(w), isFalse, reason: w);
    }
  });
}
