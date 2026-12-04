// U050 (U049 review R-3): a ClinVar .gz whose last member's length does
// not match, in a file that ends in the bytes 1f or 1f 8b, says "The file
// could not be read." (damaged), not "This file looks incomplete" (cut).
// Before U050 the page gave the cut reason for it. Nothing from the file
// is counted or shown either way. A true cut still says "incomplete".
// 320x640 at 1× and 2× text, in every font, EN and TR. SYNTHETIC files.
import 'dart:convert';
import 'dart:io' show gzip;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/app/human_os_app.dart' show fontFamilyFor;
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import '../domain/u050_gzip_damaged_end_test.dart' show endingIn;
import 'g001_genetics_test.dart' show open, tap, reveal, settle;
import 'q012_clinvar_byte_stream_test.dart' show StreamingPicker;
import 'u048_genetics_clinvar_new_file_test.dart'
    show loadBundledFonts, syntheticDna;
import 'u049_clinvar_cut_file_test.dart' show a, clinvarText, loadClinVar;
import 'u051_word_floor_test.dart' show asWritten, findWritten;

/// From the top of the lazy page, scrolls until [finder] is on screen.
Future<void> revealFromTop(WidgetTester tester, Finder finder) async {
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
  await reveal(tester, finder);
}

void main() {
  final gz = gzip.encode(utf8.encode(clinvarText));
  final cases = [
    ('damaged, ending in 1f', endingIn(gz, const [0x1f]), 'READ_FAILED'),
    (
      'damaged, ending in 1f 8b',
      endingIn(gz, const [0x1f, 0x8b]),
      'READ_FAILED',
    ),
    // A true cut whose last byte is 1f: still "incomplete".
    (
      'cut after a 1f',
      gz.sublist(0, gz.lastIndexOf(0x1f, gz.length - 9) + 1),
      'INCOMPLETE',
    ),
  ];

  for (final (locale, lang) in const [
    (Locale('en'), AppLang.en),
    (Locale('tr'), AppLang.tr),
  ]) {
    for (final scale in const [1.0, 2.0]) {
      for (final (what, bytes, code) in cases) {
        testWidgets('${lang.name}, 320x640, ${scale}x: a .gz $what says '
            '$code, in every font; nothing from it is shown', (tester) async {
          final s = S(lang);
          final picker = StreamingPicker([
            ('a.txt', utf8.encode(syntheticDna(a))),
            ('variant_summary.txt.gz', bytes),
          ]);
          await open(
            tester,
            picker,
            size: const Size(320, 640),
            textScale: scale,
            locale: locale,
            stayOnToday: true,
          );
          // At 1× on 640 dp the helper's last drag lifts the tool under the
          // top bar: bring it to the middle of the page, then open it.
          final tool = find.byKey(const ValueKey('tool-genetics'));
          await tester.ensureVisible(tool);
          await tester.pumpAndSettle();
          await Scrollable.ensureVisible(tester.element(tool), alignment: 0.5);
          await tester.pumpAndSettle();
          await tester.tap(tool);
          await settle(tester);
          await tap(tester, 'genetics-choose');
          final before = picker.releases;
          await loadClinVar(tester);
          final refusal = find.byKey(const ValueKey('clinvar-refusal'));
          await revealFromTop(tester, refusal);
          final words = s.clinvarRefusal(code);
          expect(findWritten(words), findsOneWidget);
          expect(find.byKey(const ValueKey('clinvar-counts')), findsNothing);
          expect(find.textContaining('SYNTH${a + 1}'), findsNothing);
          expect(picker.releases, before + 1);
          final controller = AppearanceScope.maybeOf(tester.element(refusal))!;
          await tester.runAsync(loadBundledFonts);
          for (final font in FontChoice.values) {
            await controller.update(controller.value.copyWith(font: font));
            await tester.pumpAndSettle();
            await revealFromTop(tester, refusal);
            final p = tester.renderObject<RenderParagraph>(
              find.descendant(of: refusal, matching: find.byType(RichText)),
            );
            expect(asWritten(p.text.toPlainText()), words, reason: font.name);
            final family = fontFamilyFor(font);
            if (family != null) expect(p.text.style?.fontFamily, family);
            expect(p.didExceedMaxLines, isFalse);
            expect(tester.getRect(refusal).right, lessThanOrEqualTo(320));
            expect(tester.takeException(), isNull);
          }
          await tester.pumpWidget(const SizedBox());
        });
      }
    }
  }

  test('the two reasons differ, EN and TR', () {
    for (final lang in AppLang.values) {
      final s = S(lang);
      expect(
        s.clinvarRefusal('READ_FAILED'),
        isNot(s.clinvarRefusal('INCOMPLETE')),
      );
    }
  });
}
