// Q010: a variant without a call says so in words that are never broken
// inside. Seen in the Q010 screen matrix (TR, 320 dp, 2× text): the row's
// "belirlenemedi" broke into "belirlenem / edi", because the rsID and the
// genotype shared the row half and half. Since U051 a word wider than its
// line at 0.8 of the person's size breaks between syllables, with a
// hyphen, at that size (never drawn smaller); else it is whole. The file
// here is SYNTHETIC: invented ids, not a person's data.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'g001_genetics_test.dart'
    show FakePicker, open, settle, tap, variantsFile;
import 'u050_code_floor_test.dart' show expectCodeShown;
import 'u051_word_floor_test.dart' show asWritten;

void main() {
  for (final (locale, noCall) in [
    (const Locale('en'), 'no call'),
    (const Locale('tr'), 'belirlenemedi'),
  ]) {
    for (final textScale in [1.0, 2.0]) {
      testWidgets('${locale.languageCode}, 320x640, ${textScale}x text: '
          '"$noCall" in a variant row keeps each word whole', (tester) async {
        // variantsFile: every 7th row has no call, the first one included.
        await open(
          tester,
          FakePicker([('q010-synthetic.txt', utf8.encode(variantsFile(20)))]),
          size: const Size(320, 640),
          textScale: textScale,
          locale: locale,
          stayOnToday: true,
        );
        final tool = find.byKey(const ValueKey('tool-genetics'));
        await tester.runAsync(
          () => Scrollable.ensureVisible(tester.element(tool), alignment: 0.5),
        );
        await tester.pumpAndSettle();
        await tester.tap(tool);
        await settle(tester);
        await tap(tester, 'genetics-choose');
        final row = find.byKey(const ValueKey('variant-rs100000-1'));
        await tester.scrollUntilVisible(
          row,
          200,
          scrollable: find
              .descendant(
                of: find.byKey(const ValueKey('screen-genetics')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.pumpAndSettle();
        final p = tester.renderObject<RenderParagraph>(
          find.descendant(
            of: row,
            matching: find.byWidgetPredicate(
              (w) => w is RichText && asWritten(w.text.toPlainText()) == noCall,
            ),
          ),
        );
        // Each word's glyphs sit on one line, or (U051) the word is wider
        // than the line at the floor and the row is drawn at the floor.
        final drawn = p.text.toPlainText();
        var start = 0;
        for (final word in noCall.split(' ')) {
          final m = RegExp(word.split('').map(RegExp.escape).join('(?:-\n)?'))
              .firstMatch(drawn.substring(start))!;
          final i = start + m.start;
          start = start + m.end;
          final boxes = p.getBoxesForSelection(
            TextSelection(baseOffset: i, extentOffset: start),
          );
          final lines = {for (final b in boxes) b.top.round()}.length;
          if (lines == 1) continue;
          final scale = p.textScaler.scale(100) / 100;
          expect(
            scale,
            closeTo(textScale * 0.8, 0.001),
            reason: '"$word" is broken only at the floor',
          );
          final painter = TextPainter(
            text: TextSpan(text: word, style: p.text.style),
            textDirection: TextDirection.ltr,
            textScaler: TextScaler.linear(scale),
          )..layout();
          expect(
            painter.width,
            greaterThan(p.size.width * 0.97),
            reason: '"$word" is broken only when wider than the line',
          );
          painter.dispose();
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  // Q010 review: the rsID shares the row with the call; a long (12
  // character) invented rsID is one word too: whole, or at its U050 floor.
  for (final locale in const [Locale('en'), Locale('tr')]) {
    testWidgets('${locale.languageCode}, 320x640, 2.0x text: a long rsID '
        'beside a no call stays on one line', (tester) async {
      const id = 'rs9100000001';
      await open(
        tester,
        FakePicker([
          (
            'q010-synthetic.txt',
            utf8.encode(
              '# SYNTHETIC: invented ids, not a person\'s data\n'
              '# rsid\tchromosome\tposition\tgenotype\n'
              '$id\t1\t110001\t--\n',
            ),
          ),
        ]),
        size: const Size(320, 640),
        textScale: 2.0,
        locale: locale,
        stayOnToday: true,
      );
      final tool = find.byKey(const ValueKey('tool-genetics'));
      await tester.runAsync(
        () => Scrollable.ensureVisible(tester.element(tool), alignment: 0.5),
      );
      await tester.pumpAndSettle();
      await tester.tap(tool);
      await settle(tester);
      await tap(tester, 'genetics-choose');
      final row = find.byKey(const ValueKey('variant-$id-110001'));
      await tester.scrollUntilVisible(
        row,
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('screen-genetics')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      // Whole, or (U050) at 0.8 of the person's size and broken only
      // between "rs" and its digits (or inside the digits when they alone
      // are wider than the line).
      final p = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: row,
          matching: find.byWidgetPredicate(
            (w) =>
                w is RichText && w.text.toPlainText().replaceAll('​', '') == id,
          ),
        ),
      );
      expectCodeShown(p, id, person: 2.0);
      expect(tester.takeException(), isNull);
    });
  }
}
