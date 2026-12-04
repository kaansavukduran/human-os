// Q011: the import guide and preview never break inside a word. Seen in
// the Q011 screen matrix (Chromium, 320x640, 2× text): a kind's code broke
// inside ("body.waist_circu / mference", "vital.resting_hear / t_rate"), a
// unit at its slash ("breaths/ / min"), the example's lines inside words
// ("Ta / nsiyon", "gl / ucose.capillary", "m / g/dL"), a value from its
// unit ("72.0 / kg") and "2 / MB". The file here is SYNTHETIC.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/application/heartbeat_service.dart';
import 'package:human_health_os/src/l10n/strings.dart';
import 'package:human_health_os/src/presentation/widgets/whole_words.dart'
    show isCodeWord;

import 'f005s2_web_restore_test.dart' show FakePicker;
import 'i001_import_screen_test.dart' show boot, choose, host, small, tap;
import 'u050_code_floor_test.dart' show expectCodeShown;

const synthetic =
    'date,kind,value,unit\n'
    '2025-11-30 07:45,Body weight,72.4,kg\n';

Finder screenScroll() => find
    .descendant(
      of: find.byKey(const ValueKey('screen-import')),
      matching: find.byType(Scrollable),
    )
    .first;

/// The paragraph under [of] whose text satisfies [test].
RenderParagraph paragraph(
  WidgetTester tester,
  Finder of,
  bool Function(String) test,
) => tester.renderObject<RenderParagraph>(
  find
      .descendant(
        of: of,
        matching: find.byWidgetPredicate(
          (w) => w is RichText && test(w.text.toPlainText()),
        ),
      )
      .first,
);

/// The number of lines the glyphs of [part] (found at or after [from]) are
/// drawn on.
int linesOf(RenderParagraph p, String part, {int from = 0}) {
  final text = p.text.toPlainText();
  final i = text.indexOf(part, from);
  expect(i, isNonNegative, reason: '"$part" in "$text"');
  final boxes = p.getBoxesForSelection(
    TextSelection(baseOffset: i, extentOffset: i + part.length),
  );
  return {for (final b in boxes) b.top.round()}.length;
}

Future<void> reveal(WidgetTester tester, Finder f) async {
  final position = tester.state<ScrollableState>(screenScroll()).position;
  for (var i = 0; i < 200 && f.evaluate().isEmpty; i++) {
    position.jumpTo(position.pixels + 150);
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
}

void main() {
  for (final (locale, lang) in [
    (const Locale('en'), AppLang.en),
    (const Locale('tr'), AppLang.tr),
  ]) {
    final s = S(lang);
    final sep = lang == AppLang.tr ? ';' : ',';
    for (final scale in [1.0, 2.0]) {
      final name = '${locale.languageCode}, 320x640, $scale×';
      testWidgets('$name: each kind\'s code and unit stay whole', (
        tester,
      ) async {
        small(tester);
        final services = await boot(tester, FakePicker(synthetic, 'q.csv'));
        await tester.pumpWidget(host(services, locale: locale, text: scale));
        await tap(tester, 'open-import');
        for (final k in importableKinds) {
          final line = find.byKey(ValueKey('import-kind-${k.code}'));
          await reveal(tester, line);
          // U050: whole, or at 0.8 of the person's size and broken only at
          // the break points the layout adds (Q011 FU-1).
          final p = paragraph(
            tester,
            line,
            (t) => t.replaceAll('\u200B', '').contains(k.code),
          );
          final at = expectCodeShown(p, k.code, person: scale);
          for (final u in k.units) {
            expectCodeShown(p, u, person: scale, from: at);
          }
          // The "·" stays with the code, unless the two together are wider
          // than the line at the floor (U050 review: then they break at the
          // space between them, never inside a code that fits).
          final shown = p.text.toPlainText();
          final i = shown.indexOf('${k.code} ·');
          // (When the code itself breaks, expectCodeShown checked it.)
          if (!shown.contains('${k.code}\u00A0·') && i >= 0) {
            final width = p
                .getBoxesForSelection(
                  TextSelection(
                    baseOffset: i,
                    extentOffset: i + k.code.length + 2,
                  ),
                )
                .fold(0.0, (w, b) => w + b.right - b.left);
            expect(width, greaterThan(p.size.width - 1), reason: shown);
          }
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('$name: the example breaks between its parts only', (
        tester,
      ) async {
        small(tester);
        final services = await boot(tester, FakePicker(synthetic, 'q.csv'));
        await tester.pumpWidget(host(services, locale: locale, text: scale));
        await tap(tester, 'open-import');
        final box = find.byKey(const ValueKey('import-example'));
        await reveal(tester, box);
        final p = paragraph(
          tester,
          box,
          (t) => t.replaceAll('\u200B', '').contains('07:45'),
        );
        final text = p.text.toPlainText();
        // Every word of prose is drawn on one line; every code too, unless
        // it is at its floor (U050) and breaks at a break point.
        var at = 0;
        for (final line in s.fileImportExample.split('\n')) {
          for (final part in line.split(sep)) {
            for (final word in unbrokenId(part).split(' ')) {
              if (isCodeWord(word)) {
                at = expectCodeShown(p, word, person: scale, from: at);
                continue;
              }
              final i = text.indexOf(word, at);
              expect(linesOf(p, word, from: at), 1, reason: '"$word"');
              at = i + word.length;
            }
          }
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('$name: "2 MB" and a value with its unit stay together', (
        tester,
      ) async {
        small(tester);
        final services = await boot(tester, FakePicker(synthetic, 'q.csv'));
        await tester.pumpWidget(host(services, locale: locale, text: scale));
        await tap(tester, 'open-import');
        final rule = find.textContaining(s.fileImportLimitRule(maxImportRows));
        await reveal(tester, rule);
        final r = paragraph(
          tester,
          find.byType(MaterialApp),
          (t) => t == s.fileImportLimitRule(maxImportRows),
        );
        expect(linesOf(r, '2\u00A0MB'), 1);

        tester.state<ScrollableState>(screenScroll()).position.jumpTo(0);
        await tester.pumpAndSettle();
        await choose(tester);
        final row = find.byKey(const ValueKey('import-row-2'));
        await reveal(tester, row);
        final p = paragraph(tester, row, (t) => t.contains('72.4'));
        expect(linesOf(p, '72.4\u00A0kg'), 1);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
