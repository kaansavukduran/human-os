// Q011 independent review: what the Q011 whole-word test did not hold.
// 1. The example keeps the person's text size where its parts fit: it
//    breaks after a separator (U+200B) instead of being shrunk until a
//    whole file line fits. Measured with a bundled proportional font (the
//    test font draws every glyph one em wide, so no size survives it).
// 2. Screen readers get the whole text: a kind's line and the example
//    read, joiners aside, exactly what the guide says.
// 3. A line skipped for its date names its kind in the page's language,
//    not in the file's words ("Body weight" on a Turkish page); a kind
//    Human OS does not know is still quoted as written.
// The file here is SYNTHETIC.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/application/heartbeat_service.dart';
import 'package:human_health_os/src/domain/records/health_record.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f005s2_web_restore_test.dart' show FakePicker;
import 'i001_import_screen_test.dart' show boot, choose, host, small, tap;
import 'q011_import_whole_words_test.dart' show reveal;

const synthetic =
    'date,kind,value,unit\n'
    '2025-11-30 07:45,Body weight,72.4,kg\n'
    '2025-11-23,Body weight,72.1,kg\n'
    '2099-01-01 08:00,Blood pressure,120/80,mmHg\n'
    '2025-11-30,Synthetic kind,10,kg\n';

/// The bundled reading font, registered under the default family name so
/// Material's text uses real glyph widths.
Future<void> realFont() async {
  final bytes = File('assets/fonts/AtkinsonHyperlegibleNext-Regular.ttf')
      .readAsBytesSync();
  await (FontLoader(
    'Roboto',
  )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
}

String noJoin(String t) =>
    t.replaceAll(RegExp('[⁠​]'), '').replaceAll(' ', ' ');

void main() {
  for (final (locale, lang) in [
    (const Locale('en'), AppLang.en),
    (const Locale('tr'), AppLang.tr),
  ]) {
    final s = S(lang);
    final name = '${locale.languageCode}, 320x640';

    testWidgets('$name, 2×: the example keeps the person\'s text size', (
      tester,
    ) async {
      await tester.runAsync(realFont);
      small(tester);
      final services = await boot(tester, FakePicker(synthetic, 'q.csv'));
      await tester.pumpWidget(host(services, locale: locale, text: 2));
      await tap(tester, 'open-import');
      final box = find.byKey(const ValueKey('import-example'));
      await reveal(tester, box);
      final p = tester.renderObject<RenderParagraph>(
        find.descendant(of: box, matching: find.byType(RichText)).first,
      );
      expect(p.textScaler.scale(14), 28, reason: 'drawn at 2×, not shrunk');
      // Wrapped between its parts: more lines than the file's three.
      expect(
        p
            .getBoxesForSelection(
              TextSelection(
                baseOffset: 0,
                extentOffset: p.text.toPlainText().length,
              ),
            )
            .map((b) => b.top.round())
            .toSet()
            .length,
        greaterThan(3),
      );
      expect(tester.takeException(), isNull);
    });

    for (final scale in [1.0, 2.0, 3.0]) {
      testWidgets('$name, $scale×, real glyphs: each example part whole', (
        tester,
      ) async {
        await tester.runAsync(realFont);
        small(tester);
        final services = await boot(tester, FakePicker(synthetic, 'q.csv'));
        await tester.pumpWidget(host(services, locale: locale, text: scale));
        await tap(tester, 'open-import');
        final box = find.byKey(const ValueKey('import-example'));
        await reveal(tester, box);
        final p = tester.renderObject<RenderParagraph>(
          find.descendant(of: box, matching: find.byType(RichText)).first,
        );
        final text = p.text.toPlainText();
        final sep = lang == AppLang.tr ? ';' : ',';
        var at = 0;
        for (final line in s.fileImportExample.split('\n')) {
          for (final part in line.split(sep)) {
            for (final word in part.split(' ')) {
              // The shown text holds joiners; find the word by its glyphs.
              final re = RegExp(
                word.split('').map(RegExp.escape).join('[⁠​]?'),
              );
              final m = re.firstMatch(text.substring(at))!;
              final from = at + m.start, to = at + m.end;
              final tops = p
                  .getBoxesForSelection(
                    TextSelection(baseOffset: from, extentOffset: to),
                  )
                  .map((b) => b.top.round())
                  .toSet();
              expect(tops.length, 1, reason: '"$word" at $scale×');
              at = to;
            }
          }
        }
      });
    }

    testWidgets('$name: screen readers get the whole guide text', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      small(tester);
      final services = await boot(tester, FakePicker(synthetic, 'q.csv'));
      await tester.pumpWidget(host(services, locale: locale, text: 2));
      await tap(tester, 'open-import');
      final box = find.byKey(const ValueKey('import-example'));
      await reveal(tester, box);
      final example = find.descendant(of: box, matching: find.byType(Text));
      expect(
        noJoin(tester.getSemantics(example.first).label),
        s.fileImportExample,
      );
      for (final k in importableKinds) {
        final line = find.byKey(ValueKey('import-kind-${k.code}'));
        await reveal(tester, line);
        final label = noJoin(
          tester
              .getSemantics(
                find.descendant(of: line, matching: find.byType(Text)).first,
              )
              .label,
        );
        expect(label, contains(s.recordKind(k)));
        final units = k.units.join(lang == AppLang.tr ? ' ya da ' : ' or ');
        expect(
          label,
          contains(
            lang == AppLang.tr
                ? 'Kod: ${k.code} · Birim: $units'
                : 'Code: ${k.code} · Unit: $units',
          ),
        );
      }
      handle.dispose();
    });

    testWidgets('$name: a line skipped for its date names its kind here', (
      tester,
    ) async {
      small(tester);
      final services = await boot(tester, FakePicker(synthetic, 'q.csv'));
      await tester.pumpWidget(host(services, locale: locale));
      await tap(tester, 'open-import');
      await choose(tester);
      String rowText(int line) => find
          .descendant(
            of: find.byKey(ValueKey('import-row-$line')),
            matching: find.byType(RichText),
          )
          .evaluate()
          .map((e) => (e.widget as RichText).text.toPlainText())
          .join('\n');
      Future<void> show(int line) =>
          reveal(tester, find.byKey(ValueKey('import-row-$line')));

      // Line 3: a date without a time; line 4: a date in the future.
      for (final (line, kind, reason) in [
        (3, RecordKind.bodyWeight, ImportSkip.timeMissing),
        (4, RecordKind.bloodPressure, ImportSkip.future),
      ]) {
        await show(line);
        final text = rowText(line);
        expect(text, contains(s.recordKind(kind)), reason: 'line $line');
        expect(text, isNot(contains('"')), reason: 'line $line');
        expect(
          text,
          contains(s.fileImportSkipped(s.fileImportSkipReason(reason))),
          reason: 'line $line',
        );
      }
      // An unknown kind is still quoted as the file wrote it.
      await show(5);
      expect(rowText(5), contains('"Synthetic kind"'));
      expect(tester.takeException(), isNull);
    });
  }
}
