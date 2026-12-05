// U051 (Q014 R-2): a word of prose that is wider than its line is drawn
// just small enough to fit whole (U042), but never below 0.8 of the
// person's text size (as codes since U050). Before U051 there was no lower
// limit: a status chip's "Kullanılabilir" in a narrow box was drawn at 0.5
// of the person's size, or 0.03 in a box of 60 dp. Below the floor the
// word breaks between syllables instead, with a hyphen at the end of the
// line, and a screen reader is given the text as written.
// EN and TR words, 1× and 2× text, in every font the app offers.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/human_os_app.dart' show fontFamilyFor;
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/presentation/widgets/status_chip.dart';
import 'package:human_health_os/src/presentation/widgets/whole_words.dart';

import 'u048_genetics_clinvar_new_file_test.dart' show loadBundledFonts;

/// 0.8: below it a word breaks instead of shrinking (U051).
const _floor = 0.8;

/// The text as written, from the text as drawn: without the hyphen and
/// line break (and the break point after a word's own hyphen) that U051
/// adds to a word wider than its line at the floor.
String asWritten(String drawn) =>
    drawn.replaceAll('-\n', '').replaceAll('\u200B', '');

/// As `find.text`, for a text U051 may draw with a word broken between
/// syllables: matches the text as written. Word joiners (invisible) are
/// not compared: a file name is held together with them where it fits
/// whole (Q015 FU-1).
Finder findWritten(String text) {
  String plain(String t) => asWritten(t).replaceAll('⁠', '');
  return find.byWidgetPredicate(
    (w) => switch (w) {
      Text(:final data?) => plain(data) == plain(text),
      Text(:final textSpan?) => plain(textSpan.toPlainText()) == plain(text),
      _ => false,
    },
    description: 'text "$text" as written',
  );
}

/// The paragraph's own size as a share of 1×.
double drawnScale(RenderParagraph p) => p.textScaler.scale(100) / 100;

/// The width of [s] in [p]'s style at text size [scale].
double widthIn(RenderParagraph p, String s, double scale) {
  final painter = TextPainter(
    text: TextSpan(text: s, style: p.text.style),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.linear(scale),
    maxLines: 1,
  )..layout();
  final w = painter.width;
  painter.dispose();
  return w;
}

/// The U051 rule for [p], which shows the prose [written] for a person at
/// text size [person]:
/// - never drawn below 0.8 of [person];
/// - at [person] when the longest word fits the line; else just small
///   enough for it (within 3 %), when that is at the floor or above;
/// - else at the floor, and only a word wider than the line there is
///   broken, between syllables, each line ending in a hyphen ("-" then a
///   line break), every piece fitting the line; nothing else changed.
void expectReadableWords(RenderParagraph p, String written, double person) {
  final drawn = p.text.toPlainText();
  final scale = drawnScale(p);
  final width = p.constraints.maxWidth;
  final words = written.split(RegExp('[ \t\n\r\u200B]+'))
    ..removeWhere((w) => w.isEmpty);
  double widest(double s) =>
      words.fold(0.0, (m, w) => widthIn(p, w, s) > m ? widthIn(p, w, s) : m);
  expect(
    scale,
    greaterThanOrEqualTo(person * _floor - 0.001),
    reason: '"$written" drawn below the floor ($scale of $person)',
  );
  if (widest(person) <= width) {
    expect(scale, closeTo(person, 0.001), reason: written);
    expect(drawn, written);
  } else if (widest(person * _floor) <= width) {
    expect(scale, lessThan(person));
    expect(widest(scale), lessThanOrEqualTo(width + 0.01));
    expect(widest(scale * 1.03), greaterThan(width), reason: written);
    expect(drawn, written);
  } else {
    expect(scale, closeTo(person * _floor, 0.001), reason: written);
    // The words as drawn: only an over-wide one is cut, with "-\n".
    expect(asWritten(drawn), written, reason: drawn);
    for (final line in drawn.split(RegExp('[\n\u200B]'))) {
      for (final piece in line.split(' ')) {
        expect(
          widthIn(p, piece, scale),
          lessThanOrEqualTo(width + 0.01),
          reason: '"$piece" of "$drawn" is wider than its line',
        );
      }
    }
    for (final cut in RegExp(r'(\S+)-\n').allMatches(drawn)) {
      // A hyphenated piece is part of a word too wide at the floor.
      final start = cut.start;
      final end = drawn.indexOf(RegExp(r'\s|$'), cut.end);
      final whole = drawn
          .substring(start, end < 0 ? drawn.length : end)
          .replaceAll('-\n', '')
          .replaceAll('\u200B', '');
      expect(widthIn(p, whole, scale), greaterThan(width), reason: whole);
    }
  }
  // Every line break of the paragraph is between words or after an added
  // hyphen: never inside a word otherwise.
  for (var i = 0; i + 1 < drawn.length; i++) {
    final a = drawn[i], b = drawn[i + 1];
    if (a.trim().isEmpty || b.trim().isEmpty) continue;
    final boxA = p.getBoxesForSelection(
      TextSelection(baseOffset: i, extentOffset: i + 1),
    );
    final boxB = p.getBoxesForSelection(
      TextSelection(baseOffset: i + 1, extentOffset: i + 2),
    );
    if (boxA.isEmpty || boxB.isEmpty) continue;
    expect(
      boxB.first.left,
      greaterThanOrEqualTo(boxA.first.left - 0.5),
      reason: '"$drawn" breaks inside a word between "$a" and "$b"',
    );
  }
}

Widget _host({
  required Widget child,
  required double scale,
  required FontChoice font,
  required double width,
}) => MaterialApp(
  theme: ThemeData(fontFamily: fontFamilyFor(font)),
  home: MediaQuery(
    data: MediaQueryData(textScaler: TextScaler.linear(scale)),
    child: Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: width, child: child),
      ),
    ),
  ),
);

RenderParagraph _only(WidgetTester tester, Finder of) =>
    tester.renderObject<RenderParagraph>(
      find.descendant(of: of, matching: find.byType(RichText)).first,
    );

void main() {
  // Words of the app in both languages, and box widths from a chip's
  // smallest room to a phone's line.
  const words = [
    'Kullanılabilir',
    'Kaydettiklerinden',
    'Conditions',
    'Vaccinations',
    'Medicines and supplements',
    'Bir sözlük maddesini aç',
  ];
  for (final scale in const [1.0, 2.0]) {
    testWidgets('${scale}x, every font: WholeWordText is never drawn below '
        '0.8; below it a word breaks between syllables with a hyphen', (
      tester,
    ) async {
      await tester.runAsync(loadBundledFonts);
      final handle = tester.ensureSemantics();
      for (final font in FontChoice.values) {
        for (final word in words) {
          for (final width in const [60.0, 120.0, 200.0, 288.0]) {
            await tester.pumpWidget(
              _host(
                scale: scale,
                font: font,
                width: width,
                child: WholeWordText(word, key: const ValueKey('t')),
              ),
            );
            final t = find.byKey(const ValueKey('t'));
            final p = _only(tester, t);
            expectReadableWords(p, word, scale);
            // A screen reader reads the word as written.
            expect(find.bySemanticsLabel(word), findsOneWidget);
          }
        }
      }
      handle.dispose();
    });

    testWidgets('${scale}x, every font: a status chip label is never drawn '
        'below 0.8; its screen-reader label stays as written', (tester) async {
      await tester.runAsync(loadBundledFonts);
      final handle = tester.ensureSemantics();
      for (final font in FontChoice.values) {
        for (final label in const ['Kullanılabilir', 'Not implemented']) {
          for (final width in const [60.0, 120.0, 200.0]) {
            await tester.pumpWidget(
              _host(
                scale: scale,
                font: font,
                width: width,
                child: Wrap(
                  children: [
                    StatusChip(
                      key: const ValueKey('c'),
                      label: label,
                      tone: StatusTone.ok,
                    ),
                  ],
                ),
              ),
            );
            final chip = find.byKey(const ValueKey('c'));
            final labels = find
                .descendant(of: chip, matching: find.byType(RichText))
                .evaluate()
                .map((e) => e.renderObject! as RenderParagraph)
                .where((p) => p.text.toPlainText().length > 1)
                .toList();
            expect(labels, hasLength(1));
            final p = labels.single;
            expect(
              drawnScale(p),
              greaterThanOrEqualTo(scale * _floor - 0.001),
              reason: '$label in $width: ${drawnScale(p)}',
            );
            expect(asWritten(p.text.toPlainText()), label);
            expect(find.bySemanticsLabel(label), findsOneWidget);
            expect(tester.takeException(), isNull);
          }
        }
      }
      handle.dispose();
    });
  }
}
