// U050 independent review, open risk 4: a new DNA file read while the page
// is far down after a font change. q013 had to scroll to the top one window
// at a time: one jumpTo(0) past dozens of rows laid out in the previous
// font made the lazy list correct one row per layout pass and tripped the
// viewport's debug-only cycle limit (reproduced in TR with the dyslexic
// font). _showLoaded and _revealLoadedNow also move from far down to the
// page's head. This guard reads a new file in that same scene after every
// font change, EN and TR, 320x640 at 2× text: the move lands on the line
// naming the file and no layout error is raised. SYNTHETIC files.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';

import 'g001_genetics_test.dart' show open, tap, reveal, settle;
import 'q012_clinvar_byte_stream_test.dart' show StreamingPicker;
import 'q013_review_earlier_kept_test.dart' show keptKey;
import 'u048_genetics_clinvar_new_file_test.dart'
    show loadBundledFonts, syntheticClinVar, syntheticDna;
import 'u049_clinvar_cut_file_test.dart' show loadClinVar;

void main() {
  const a = 7700000;
  final whole = syntheticClinVar([a + 1, a + 2, a + 3, 9500001]);
  final lastRow = whole.lastIndexOf('\n', whole.length - 2) + 1;
  final cut = utf8.encode(whole.substring(0, lastRow + 20));
  final full = utf8.encode(whole);
  final dnaA = utf8.encode(syntheticDna(a));

  for (final locale in const [Locale('en'), Locale('tr')]) {
    testWidgets('${locale.languageCode}, 320x640, 2× text: a file read far '
        'down after each font change moves to its line without a layout '
        'error', (tester) async {
      await open(
        tester,
        // Picked in turn: DNA, ClinVar whole, ClinVar cut, and again.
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
      final controller = AppearanceScope.maybeOf(tester.element(keptKey))!;
      await tester.runAsync(loadBundledFonts);
      final scroller = find
          .descendant(
            of: find.byKey(const ValueKey('screen-genetics')),
            matching: find.byType(Scrollable),
          )
          .first;
      for (final font in FontChoice.values) {
        final far = tester.state<ScrollableState>(scroller).position.pixels;
        expect(far, greaterThan(2000), reason: font.name);
        await controller.update(controller.value.copyWith(font: font));
        await tester.pumpAndSettle();
        // "Choose file" sits in the page's head, which is always built.
        tester
            .widget<ButtonStyleButton>(
              find.byKey(
                const ValueKey('genetics-choose'),
                skipOffstage: false,
              ),
            )
            .onPressed!();
        await settle(tester);
        expect(tester.takeException(), isNull, reason: font.name);
        expect(
          tester.state<ScrollableState>(scroller).position.pixels,
          lessThan(far / 2),
          reason: font.name,
        );
        expect(find.textContaining('a.txt'), findsWidgets, reason: font.name);
        await loadClinVar(tester);
        await loadClinVar(tester);
        await reveal(tester, keptKey);
      }
      await tester.pumpWidget(const SizedBox());
    });
  }
}
