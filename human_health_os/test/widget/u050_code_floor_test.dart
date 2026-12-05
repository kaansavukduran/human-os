// U050 (Q011 FU-1): a long code (a kind's code, a unit, the guide's
// example, an ISO time, an rsID) is never drawn below 0.8 of the person's
// text size. Before U050 it was drawn just small enough to fit whole, at
// any size: in a wide font at 320 dp, 2× text drew a code at about the
// default size (Q011 review). Now, when it does not fit whole at 0.8, it
// stays at 0.8 and breaks after its punctuation (or between letters and
// digits) instead; a part still wider than the line breaks where it must.
// Prose words keep the U042 rule: never broken.
// 320x640 at 1× and 2× text, in every font the app offers, EN and TR.
// The file here is SYNTHETIC.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/app_services.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/app/human_os_app.dart' show fontFamilyFor;
import 'package:human_health_os/src/application/heartbeat_service.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/features/import/measurement_import_screen.dart';
import 'package:human_health_os/src/l10n/strings.dart';
import 'package:human_health_os/src/presentation/theme/human_os_theme.dart';
import 'package:human_health_os/src/presentation/widgets/whole_words.dart';

import 'f005s2_web_restore_test.dart' show FakePicker;
import 'g001_genetics_test.dart' as g;
import 'i001_import_screen_test.dart' show boot, small, tap;
import 'q011_import_whole_words_test.dart' show reveal;
import 'u048_genetics_clinvar_new_file_test.dart' show loadBundledFonts;

const synthetic =
    'date,kind,value,unit\n'
    '2025-11-30 07:45,Body weight,72.4,kg\n';

/// The paragraph's own size as a share of 1×.
double drawnScale(RenderParagraph p) => p.textScaler.scale(100) / 100;

/// The font size each code unit of [p]'s text is drawn at, in pixels: its
/// span's size (or the size it inherits) through the paragraph's scaler.
/// A line may hold two sizes (Q015 FU-1: a file name smaller than the
/// words around it).
List<double> drawnSizes(RenderParagraph p) {
  final out = <double>[];
  void walk(InlineSpan span, double size) {
    final own = span.style?.fontSize ?? size;
    if (span is TextSpan) {
      final text = span.text;
      if (text != null) {
        out.addAll(List.filled(text.length, p.textScaler.scale(own)));
      }
      for (final c in span.children ?? const <InlineSpan>[]) {
        walk(c, own);
      }
    } else {
      out.add(p.textScaler.scale(own));
    }
  }

  walk(p.text, p.text.style?.fontSize ?? 14.0);
  return out;
}

/// The size the code unit at [offset] of [p] is drawn at, as a share of
/// 1× of the paragraph's own style: [drawnScale] where the line has one
/// size.
double drawnScaleAt(RenderParagraph p, int offset) =>
    drawnSizes(p)[offset] / (p.text.style?.fontSize ?? 14.0);

/// Checks the U050 rule for [code] in [p] (found at or after [from]) at
/// the person's text size [person]: the paragraph is never drawn below
/// [codeFloor] of it, and the code is either on one line, or drawn at the
/// floor and broken only right after a break point the layout added
/// (U+200B) or a space, or inside a part that is itself wider than the
/// line. The one exception is the U042 rule for prose: a word of prose in
/// the same text that is wider than the line at the floor may draw the
/// text smaller, just small enough for that word. Returns the offset just
/// past the code.
int expectCodeShown(
  RenderParagraph p,
  String code, {
  required double person,
  int from = 0,
}) {
  final shown = p.text.toPlainText();
  final pattern = code
      .replaceAll('\u2060', '')
      .split('')
      .map((c) => c == '\u00A0' ? '[\u00A0 ]' : RegExp.escape(c))
      .join('[\u2060\u200B]*');
  final m = RegExp(pattern).firstMatch(shown.substring(from));
  expect(m, isNotNull, reason: '"$code" in "$shown"');
  final start = from + m!.start, end = from + m.end;
  // The code's own size: a file name may be smaller than its line (Q015).
  final scale = drawnScaleAt(p, start);
  if (scale < person * codeFloor - 0.001) {
    // Only a prose word that fills the line may draw the text this small.
    var widest = 0.0;
    for (final w in RegExp('[^ \t\n\r\u200B]+').allMatches(shown)) {
      if (isCodeWord(w[0]!)) continue;
      final width = p
          .getBoxesForSelection(
            TextSelection(baseOffset: w.start, extentOffset: w.end),
          )
          .fold(0.0, (sum, b) => sum + b.right - b.left);
      if (width > widest) widest = width;
    }
    expect(
      widest,
      greaterThan(p.size.width * 0.97),
      reason:
          '"$code" is drawn below 0.8 of the person\'s size only for '
          'a word of prose that fills the line',
    );
  }
  bool point(int i) => shown[i] == '\u200B' || shown[i] == ' ';
  int? lastTop;
  for (var i = start; i < end; i++) {
    if (shown[i] == '\u2060' || shown[i] == '\u200B') continue;
    final boxes = p.getBoxesForSelection(
      TextSelection(baseOffset: i, extentOffset: i + 1),
    );
    if (boxes.isEmpty) continue;
    final top = boxes.first.top.round();
    if (lastTop != null && top != lastTop) {
      expect(
        scale,
        lessThanOrEqualTo(person * codeFloor + 0.001),
        reason: '"$code" breaks only once it is at the floor',
      );
      // U050 review: and only when the code itself is wider than the line
      // there; one that fits stays whole.
      final whole = p
          .getBoxesForSelection(
            TextSelection(baseOffset: start, extentOffset: end),
          )
          .fold(0.0, (w, box) => w + box.right - box.left);
      expect(
        whole,
        greaterThan(p.size.width - 1),
        reason: '"$code" fits whole on a line but is broken',
      );
      if (!point(i - 1)) {
        // Inside a part: only when that part is wider than the line.
        var a = i - 1, b = i;
        while (a > start && !point(a - 1)) {
          a--;
        }
        while (b < end && !point(b)) {
          b++;
        }
        final width = p
            .getBoxesForSelection(TextSelection(baseOffset: a, extentOffset: b))
            .fold(0.0, (w, box) => w + box.right - box.left);
        expect(
          width,
          greaterThan(p.size.width - 1),
          reason:
              '"${shown.substring(a, b)}" of "$code" breaks inside only '
              'when it is wider than the line',
        );
      }
    }
    lastTop = top;
  }
  return end;
}

/// The number of lines [word] (found at or after [from]) is drawn on.
int linesOfWord(RenderParagraph p, String word, {int from = 0}) {
  final shown = p.text.toPlainText();
  final i = shown.indexOf(word, from);
  expect(i, isNonNegative, reason: '"$word" in "$shown"');
  return {
    for (final b in p.getBoxesForSelection(
      TextSelection(baseOffset: i, extentOffset: i + word.length),
    ))
      b.top.round(),
  }.length;
}

/// The import screen under the app's own theme in [font].
Widget themedHost(
  AppServices services, {
  required Locale locale,
  required double text,
  required FontChoice font,
}) => MaterialApp(
  locale: locale,
  supportedLocales: const [Locale('en'), Locale('tr')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  theme: buildHumanOsTheme(Brightness.dark, fontFamily: fontFamilyFor(font)),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(text)),
    child: child!,
  ),
  home: Builder(
    builder: (context) => Scaffold(
      body: Center(
        child: TextButton(
          key: const ValueKey('open-import'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => MeasurementImportScreen(services: services),
            ),
          ),
          child: const Text('Import'),
        ),
      ),
    ),
  ),
);

RenderParagraph paragraphIn(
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

void main() {
  group('rule', () {
    test('codes and prose', () {
      for (final w in [
        'body.waist_circumference',
        'mmol/\u2060L',
        '2025-\u206011-\u206030T21:15:09+03:00',
        'rs9100000001',
        'MP-\u2060CORE-\u2060DERIVED-\u20601',
        '72.4',
        '(07:45:30.5)',
      ]) {
        expect(isCodeWord(w), isTrue, reason: w);
      }
      for (final w in [
        'Code:',
        'belirlenemedi',
        'karşılaştırmak,',
        '"Body',
        'weight"',
        'follow-up',
        '(as',
        'it).',
      ]) {
        expect(isCodeWord(w), isFalse, reason: w);
      }
    });

    test('break points: after punctuation, at a no-break space, between '
        'letters and digits; prose untouched; joiners gone', () {
      expect(
        breakableCodes('Code: body.waist_circumference\u00A0· Unit: cm'),
        'Code: body.\u200Bwaist_\u200Bcircumference · Unit: cm',
      );
      expect(breakableCodes('rs9100000001'), 'rs\u200B9100000001');
      expect(
        breakableCodes('2025-\u206011-\u206030T21:15'),
        '2025-\u200B11-\u200B30T\u200B21:\u200B15',
      );
      expect(
        breakableCodes('ölçüm cihazının gösterdiği'),
        'ölçüm cihazının gösterdiği',
      );
    });
  });

  for (final (locale, lang) in const [
    (Locale('en'), AppLang.en),
    (Locale('tr'), AppLang.tr),
  ]) {
    final s = S(lang);
    final sep = lang == AppLang.tr ? ';' : ',';
    for (final scale in const [1.0, 2.0]) {
      final name = '${locale.languageCode}, 320x640, $scale×';
      testWidgets('$name, every font: each kind\'s code and unit at 0.8 of '
          'the person\'s size or more, broken only at break points', (
        tester,
      ) async {
        small(tester);
        await tester.runAsync(loadBundledFonts);
        final services = await boot(tester, FakePicker(synthetic, 'q.csv'));
        for (final font in FontChoice.values) {
          await tester.pumpWidget(
            themedHost(services, locale: locale, text: scale, font: font),
          );
          await tap(tester, 'open-import');
          for (final k in importableKinds) {
            final line = find.byKey(ValueKey('import-kind-${k.code}'));
            await reveal(tester, line);
            final p = paragraphIn(
              tester,
              line,
              (t) => t.startsWith(lang == AppLang.en ? 'Code:' : 'Kod:'),
            );
            final family = fontFamilyFor(font);
            if (family != null) expect(p.text.style?.fontFamily, family);
            final at = expectCodeShown(p, k.code, person: scale);
            for (final u in k.units) {
              expectCodeShown(p, u, person: scale, from: at);
            }
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        }
      });

      testWidgets('$name, every font: the example at 0.8 of the person\'s '
          'size or more; codes break at break points, words never', (
        tester,
      ) async {
        small(tester);
        await tester.runAsync(loadBundledFonts);
        final services = await boot(tester, FakePicker(synthetic, 'q.csv'));
        for (final font in FontChoice.values) {
          await tester.pumpWidget(
            themedHost(services, locale: locale, text: scale, font: font),
          );
          await tap(tester, 'open-import');
          final box = find.byKey(const ValueKey('import-example'));
          await reveal(tester, box);
          final p = paragraphIn(tester, box, (t) => t.contains('07'));
          var at = 0;
          for (final line in s.fileImportExample.split('\n')) {
            for (final part in line.split(sep)) {
              for (final word in part.split(' ')) {
                if (isCodeWord(word)) {
                  at = expectCodeShown(p, word, person: scale, from: at);
                } else {
                  expect(
                    linesOfWord(p, word, from: at),
                    1,
                    reason: '${font.name}: "$word"',
                  );
                  at = p.text.toPlainText().indexOf(word, at) + word.length;
                }
              }
            }
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        }
      });
    }

    for (final scale in const [1.0, 2.0]) {
      testWidgets('${locale.languageCode}, 320x640, $scale×, every font: a '
          'long rsID is drawn at 0.8 of the person\'s size or more', (
        tester,
      ) async {
        const id = 'rs9100000001';
        await g.open(
          tester,
          g.FakePicker([
            (
              'u050-synthetic.txt',
              utf8.encode(
                '# SYNTHETIC: invented ids, not a person\'s data\n'
                '# rsid\tchromosome\tposition\tgenotype\n'
                '$id\t1\t110001\t--\n',
              ),
            ),
          ]),
          size: const Size(320, 640),
          textScale: scale,
          locale: locale,
          stayOnToday: true,
        );
        final tool = find.byKey(const ValueKey('tool-genetics'));
        await tester.runAsync(
          () => Scrollable.ensureVisible(tester.element(tool), alignment: 0.5),
        );
        await tester.pumpAndSettle();
        await tester.tap(tool);
        await g.settle(tester);
        await g.tap(tester, 'genetics-choose');
        final row = find.byKey(const ValueKey('variant-$id-110001'));
        final controller = AppearanceScope.maybeOf(
          tester.element(find.byKey(const ValueKey('screen-genetics'))),
        )!;
        await tester.runAsync(loadBundledFonts);
        for (final font in FontChoice.values) {
          await controller.update(controller.value.copyWith(font: font));
          await tester.pumpAndSettle();
          // From the top: the lazy list builds the row on the way down.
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
          await g.reveal(tester, row);
          final p = paragraphIn(
            tester,
            row,
            (t) => t.replaceAll('\u200B', '') == id,
          );
          final family = fontFamilyFor(font);
          if (family != null) expect(p.text.style?.fontFamily, family);
          expectCodeShown(p, id, person: scale);
          expect(tester.getRect(row).right, lessThanOrEqualTo(320));
          expect(tester.takeException(), isNull);
        }
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
