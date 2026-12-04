// Q013 independent review: the line under a ClinVar refusal that says the
// results below are from the earlier file. The Q013 test covers a cut file
// after a complete one and a cut file with nothing before; this one covers
// the rest of its life:
// - a complete file loaded after the refusal: the line goes;
// - a new DNA file after it: the line goes (the earlier result is dropped);
// - Clear: the line goes;
// - the page's language changed while it is shown: it follows;
// - at 320x640 with 2× text in every font choice, EN and TR: drawn whole,
//   no word broken across lines.
// SYNTHETIC files (invented rsIDs).
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/app/human_os_app.dart' show fontFamilyFor;
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'g001_genetics_test.dart' show open, tap, reveal;
import 'q012_clinvar_byte_stream_test.dart' show StreamingPicker;
import 'u048_genetics_clinvar_new_file_test.dart'
    show loadBundledFonts, syntheticClinVar, syntheticDna;
import 'u049_clinvar_cut_file_test.dart' show loadClinVar;

const a = 7700000;
const b = 7800000;

const kept = {
  AppLang.en: 'The results below are from the ClinVar file you loaded before.',
  AppLang.tr: 'Aşağıdaki sonuçlar daha önce yüklediğin ClinVar dosyasından.',
};

final keptKey = find.byKey(const ValueKey('clinvar-earlier-kept'));

void main() {
  final whole = syntheticClinVar([a + 1, a + 2, a + 3, 9500001]);
  final lastRow = whole.lastIndexOf('\n', whole.length - 2) + 1;
  final cut = utf8.encode(whole.substring(0, lastRow + 20));
  final full = utf8.encode(whole);
  final dnaA = utf8.encode(syntheticDna(a));
  final dnaB = utf8.encode(syntheticDna(b));

  for (final (locale, lang) in const [
    (Locale('en'), AppLang.en),
    (Locale('tr'), AppLang.tr),
  ]) {
    final s = S(lang);

    testWidgets('${lang.name}: a complete file after the refusal removes the '
        'line', (tester) async {
      await open(
        tester,
        StreamingPicker([
          ('a.txt', dnaA),
          ('variant_summary.txt', full),
          ('variant_summary.txt', cut),
          ('variant_summary.txt', full),
        ]),
        locale: locale,
      );
      await tap(tester, 'genetics-choose');
      await loadClinVar(tester);
      await loadClinVar(tester);
      await reveal(tester, keptKey);
      expect(find.text(kept[lang]!), findsOneWidget);
      await loadClinVar(tester);
      await reveal(tester, find.byKey(const ValueKey('clinvar-counts')));
      expect(find.text(s.clinvarCounts(5, 3)), findsOneWidget);
      expect(find.byKey(const ValueKey('clinvar-refusal')), findsNothing);
      expect(keptKey, findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('${lang.name}: a new DNA file, then Clear, remove the line', (
      tester,
    ) async {
      await open(
        tester,
        StreamingPicker([
          ('a.txt', dnaA),
          ('variant_summary.txt', full),
          ('variant_summary.txt', cut),
          ('b.txt', dnaB),
          ('a.txt', dnaA),
          ('variant_summary.txt', full),
          ('variant_summary.txt', cut),
        ]),
        locale: locale,
      );
      await tap(tester, 'genetics-choose');
      await loadClinVar(tester);
      await loadClinVar(tester);
      await reveal(tester, keptKey);
      expect(keptKey, findsOneWidget);
      // A new DNA file: the earlier result is dropped, so is the line.
      await tap(tester, 'genetics-choose');
      await reveal(tester, find.byKey(const ValueKey('clinvar-cleared')));
      expect(keptKey, findsNothing);
      expect(find.byKey(const ValueKey('clinvar-refusal')), findsNothing);
      expect(find.byKey(const ValueKey('clinvar-counts')), findsNothing);
      // Back to A, complete then cut: the line again; Clear removes it.
      await tap(tester, 'genetics-choose');
      await loadClinVar(tester);
      await loadClinVar(tester);
      await reveal(tester, keptKey);
      expect(keptKey, findsOneWidget);
      await tap(tester, 'genetics-clear');
      expect(keptKey, findsNothing);
      expect(find.byKey(const ValueKey('clinvar-refusal')), findsNothing);
      expect(find.byKey(const ValueKey('clinvar-counts')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    // Drawn whole at 320x640 with 2× text, in every font choice.
    testWidgets('${lang.name}, 320x640, 2× text: the line is whole in every '
        'font', (tester) async {
      await open(
        tester,
        StreamingPicker([
          ('a.txt', dnaA),
          ('variant_summary.txt', full),
          ('variant_summary.txt', cut),
        ]),
        size: const Size(320, 640),
        textScale: 2.0,
        locale: locale,
      );
      await tap(tester, 'genetics-choose');
      await loadClinVar(tester);
      await loadClinVar(tester);
      await reveal(tester, keptKey);
      final words = kept[lang]!;
      final controller = AppearanceScope.maybeOf(tester.element(keptKey))!;
      await tester.runAsync(loadBundledFonts);
      for (final font in FontChoice.values) {
        await controller.update(controller.value.copyWith(font: font));
        await tester.pumpAndSettle();
        final position = tester
            .state<ScrollableState>(
              find
                  .descendant(
                    of: find.byKey(const ValueKey('screen-genetics')),
                    matching: find.byType(Scrollable),
                  )
                  .first,
            )
            .position;
        // To the top one window at a time, as a person scrolls (U050): one
        // jump past dozens of rows laid out in the previous font makes the
        // lazy list correct one row per layout pass and trips the
        // viewport's debug-only cycle limit.
        while (position.pixels > 0) {
          position.jumpTo(position.pixels > 500 ? position.pixels - 500 : 0);
          await tester.pump();
        }
        await tester.pumpAndSettle();
        await reveal(tester, keptKey);
        final p = tester.renderObject<RenderParagraph>(
          find.descendant(of: keptKey, matching: find.byType(RichText)),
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
        expect(tester.getRect(keptKey).right, lessThanOrEqualTo(320));
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('the line follows a change of the page\'s language', (
    tester,
  ) async {
    await open(
      tester,
      StreamingPicker([
        ('a.txt', dnaA),
        ('variant_summary.txt', full),
        ('variant_summary.txt', cut),
      ]),
      locale: const Locale('en'),
    );
    await tap(tester, 'genetics-choose');
    await loadClinVar(tester);
    await loadClinVar(tester);
    await reveal(tester, keptKey);
    expect(find.text(kept[AppLang.en]!), findsOneWidget);
    final controller = AppearanceScope.maybeOf(tester.element(keptKey))!;
    await controller.update(
      controller.value.copyWith(language: LanguageChoice.tr),
    );
    await tester.pumpAndSettle();
    await reveal(tester, keptKey);
    expect(find.text(kept[AppLang.tr]!), findsOneWidget);
    expect(find.text(kept[AppLang.en]!), findsNothing);
    expect(
      find.text(S(AppLang.tr).clinvarRefusal('INCOMPLETE')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
