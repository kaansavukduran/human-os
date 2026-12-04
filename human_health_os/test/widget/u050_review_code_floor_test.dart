// U050 independent review of WholeWordText(codes: true), EN and TR:
// 1. Once one code in a text is too wide for the line at the 0.8 floor,
//    only that code gets break points. Before the review every code in the
//    text got them, so a short value that fits whole (72.4, 72,4, a date)
//    could be split at the end of a line ("72." / "4").
// 2. A screen reader reads the text as given: the semantics label carries
//    no break marks (U+200B).
// The rsIDs are SYNTHETIC.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/presentation/widgets/whole_words.dart';

/// The break mark the layout adds (U+200B, zero-width space).
final _mark = String.fromCharCode(0x200B);

Widget _host(Locale locale, double width, String text, double scale) =>
    MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(scale)),
      child: Localizations(
        locale: locale,
        delegates: const [DefaultWidgetsLocalizations.delegate],
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: WholeWordText(
                text,
                style: const TextStyle(fontSize: 10),
                codes: true,
              ),
            ),
          ),
        ),
      ),
    );

/// The lines [part] of the drawn text covers.
int _lines(RenderParagraph p, String part) {
  final shown = p.text.toPlainText();
  final pattern = part.split('').map(RegExp.escape).join('[$_mark\u2060]*');
  final m = RegExp(pattern).firstMatch(shown);
  expect(m, isNotNull, reason: '"$part" in "$shown"');
  return {
    for (final b in p.getBoxesForSelection(
      TextSelection(baseOffset: m!.start, extentOffset: m.end),
    ))
      b.top.round(),
  }.length;
}

void main() {
  const long = 'rs91000000000000000001';
  for (final (locale, words, value) in const [
    (Locale('en'), 'Body weight', '72.4'),
    (Locale('tr'), 'Vücut ağırlığı', '72,4'),
    (Locale('en'), 'Measured on', '2025-11-30'),
    (Locale('tr'), 'Ölçüm tarihi', '2025-11-30'),
  ]) {
    final text = '$words $value $long';
    testWidgets('${locale.languageCode}: "$value" stays whole beside a code '
        'too wide for the line', (tester) async {
      var brokeLong = false;
      // Every width where the value and each prose word fit a line at the
      // floor (16 dp a glyph in the test font) but the long code does not.
      for (var width = 170.0; width <= 340; width += 1) {
        await tester.pumpWidget(_host(locale, width, text, 2));
        final p = tester.renderObject<RenderParagraph>(find.byType(RichText));
        expect(p.textScaler.scale(10), greaterThanOrEqualTo(16 - 0.001));
        expect(_lines(p, value), 1, reason: 'width $width');
        if (_lines(p, long) > 1) brokeLong = true;
      }
      // The long code does break (at the floor), so the case is real.
      expect(brokeLong, isTrue);
    });

    testWidgets('${locale.languageCode}: the semantics label of a broken '
        'code has no break marks', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_host(locale, 200, text, 2));
      final shown = tester
          .renderObject<RenderParagraph>(find.byType(RichText))
          .text
          .toPlainText();
      expect(shown, contains(_mark));
      expect(find.bySemanticsLabel(text), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(_mark)), findsNothing);
      handle.dispose();
    });
  }
}
