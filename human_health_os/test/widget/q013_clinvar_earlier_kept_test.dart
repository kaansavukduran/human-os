// Q013 (screen matrix, U049): when a ClinVar file is refused (cut short,
// or any other reason) while the result of an earlier complete file is
// still shown, as D-058 documents, the page says so under the reason.
// Before, "Nothing from it was used." was followed straight by "N lines
// read; M ClinVar entries match …", which reads as the refused file's
// counts. With no earlier result, or with no refusal, the line is not
// shown. EN and TR, also at 320x640 with 2× text. SYNTHETIC files.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'g001_genetics_test.dart' show open, tap, reveal;
import 'q012_clinvar_byte_stream_test.dart' show StreamingPicker;
import 'u048_genetics_clinvar_new_file_test.dart'
    show syntheticClinVar, syntheticDna;
import 'u049_clinvar_cut_file_test.dart' show loadClinVar;
import 'u051_word_floor_test.dart' show findWritten;

const a = 7600000;

/// The words the page must show (exact, so the test reads the screen, not
/// the code's own string).
const kept = {
  AppLang.en: 'The results below are from the ClinVar file you loaded before.',
  AppLang.tr: 'Aşağıdaki sonuçlar daha önce yüklediğin ClinVar dosyasından.',
};

void main() {
  final whole = syntheticClinVar([a + 1, a + 2, a + 3, 9400001, 9400002]);
  final lastRow = whole.lastIndexOf('\n', whole.length - 2) + 1;
  final cut = utf8.encode(whole.substring(0, lastRow + 20));
  final dna = utf8.encode(syntheticDna(a));

  for (final (locale, lang) in const [
    (Locale('en'), AppLang.en),
    (Locale('tr'), AppLang.tr),
  ]) {
    final s = S(lang);
    for (final (size, scale) in const [
      (Size(1280, 3000), 1.0),
      (Size(320, 640), 2.0),
    ]) {
      final name = '${lang.name}, ${size.width.round()} wide, $scale×';
      testWidgets('$name: a cut file after a complete one says the counts '
          'below are the earlier file\'s', (tester) async {
        await open(
          tester,
          StreamingPicker([
            ('a.txt', dna),
            ('variant_summary.txt', utf8.encode(whole)),
            ('variant_summary.txt', cut),
          ]),
          size: size,
          textScale: scale,
          locale: locale,
        );
        await tap(tester, 'genetics-choose');
        await loadClinVar(tester);
        final counts = find.byKey(const ValueKey('clinvar-counts'));
        await reveal(tester, counts);
        expect(find.text(s.clinvarCounts(6, 3)), findsOneWidget);
        // No refusal yet: no line about an earlier file.
        expect(find.text(kept[lang]!), findsNothing);

        await loadClinVar(tester);
        final refusal = find.byKey(const ValueKey('clinvar-refusal'));
        await reveal(tester, refusal);
        expect(findWritten(s.clinvarRefusal('INCOMPLETE')), findsOneWidget);
        final note = find.text(kept[lang]!);
        expect(note, findsOneWidget);
        // Read in one frame: the note is right under the reason.
        expect(
          tester.getRect(note).top,
          greaterThan(tester.getRect(refusal).top),
        );
        await reveal(tester, note);
        expect(tester.getRect(note).right, lessThanOrEqualTo(size.width));
        // The earlier result stays, below the note (both in one frame on
        // the tall window; the 640 one builds only what is near the view).
        if (size.height > 1000) {
          expect(
            tester.getRect(counts).top,
            greaterThan(tester.getRect(note).top),
          );
        }
        await reveal(tester, counts);
        expect(find.text(s.clinvarCounts(6, 3)), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }

    testWidgets('${lang.name}: a cut file with no earlier result shows no '
        'such line', (tester) async {
      await open(
        tester,
        StreamingPicker([('a.txt', dna), ('variant_summary.txt', cut)]),
        locale: locale,
      );
      await tap(tester, 'genetics-choose');
      await loadClinVar(tester);
      await reveal(tester, find.byKey(const ValueKey('clinvar-refusal')));
      expect(find.text(s.clinvarRefusal('INCOMPLETE')), findsOneWidget);
      expect(find.text(kept[lang]!), findsNothing);
      expect(find.byKey(const ValueKey('clinvar-counts')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
