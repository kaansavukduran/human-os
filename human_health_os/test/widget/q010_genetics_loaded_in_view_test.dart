// Q010: after a DNA file is read, the line that names it is on screen.
// Before a file is loaded the page shows a notice above the buttons; once
// a file is read the notice goes and the list kept its scroll offset, so on
// a small phone at 2× text the person landed in the middle of the variant
// list, with "Read from …" and the summary scrolled out above (seen in the
// Q010 screen matrix, 320 dp, 2× text, EN and TR). The file here is
// SYNTHETIC: invented ids, not a person's data.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'g001_genetics_test.dart'
    show FakePicker, open, settle, tap, variantsFile;
import 'u051_word_floor_test.dart' show findWritten;

/// Plant chemicals (Q010, same matrix run): at 2× text in Turkish the line
/// naming the loaded table landed 2 px below the window's bottom, with every
/// row under it. A SYNTHETIC table, invented names.
void phytoTests() {
  final csv = utf8.encode(
    'Chemical,Plant,Activity\n'
    'SYNTHETIC-CHEMICAL-A,Synthetic plant one,Synthetic test activity\n'
    'SYNTHETIC-CHEMICAL-B,Synthetic plant two,Synthetic test activity\n',
  );
  for (final (locale, loaded) in [
    (const Locale('en'), 'q010-synthetic-plant-chemicals.csv: 2 rows'),
    (const Locale('tr'), 'q010-synthetic-plant-chemicals.csv: 2 satır'),
  ]) {
    for (final textScale in [1.0, 2.0]) {
      testWidgets('Plant chemicals, ${locale.languageCode}, 320x640, '
          '${textScale}x text: the line naming the table is in view right '
          'after it is read', (tester) async {
        await open(
          tester,
          FakePicker([('q010-synthetic-plant-chemicals.csv', csv)]),
          size: const Size(320, 640),
          textScale: textScale,
          locale: locale,
          stayOnToday: true,
        );
        final tool = find.byKey(const ValueKey('tool-phyto'));
        // Just above Genetics, where the shared helper stops.
        await tester.scrollUntilVisible(
          tool,
          -200,
          scrollable: find
              .descendant(
                of: find.byKey(const ValueKey('screen-today')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.runAsync(
          () => Scrollable.ensureVisible(tester.element(tool), alignment: 0.5),
        );
        await tester.pumpAndSettle();
        await tester.tap(tool);
        await settle(tester);
        final load = find.byKey(const ValueKey('phyto-load'));
        // The button as a person reaches it: scrolled just into view (at
        // 2× in Turkish the lazy page builds it only on the way down).
        if (load.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            load,
            100,
            scrollable: find
                .descendant(
                  of: find.byKey(const ValueKey('screen-phyto')),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
        }
        await tester.runAsync(
          () => Scrollable.ensureVisible(
            tester.element(load),
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(load);
        await settle(tester);
        final line = find.byKey(const ValueKey('phyto-loaded'));
        expect(line, findsOneWidget);
        expect(findWritten(loaded), findsOneWidget);
        final r = tester.getRect(line);
        expect(r.top, greaterThanOrEqualTo(56), reason: 'top $r');
        expect(r.bottom, lessThanOrEqualTo(640), reason: 'bottom $r');
      });
    }
  }
}

void main() {
  phytoTests();
  for (final (locale, loaded) in [
    (const Locale('en'), 'Read from q010-synthetic.txt'),
    (const Locale('tr'), 'q010-synthetic.txt dosyasından okundu'),
  ]) {
    for (final textScale in [1.0, 2.0]) {
      testWidgets('${locale.languageCode}, 320x640, ${textScale}x text: the '
          'line naming the file is in view right after the file is read', (
        tester,
      ) async {
        await open(
          tester,
          FakePicker([('q010-synthetic.txt', utf8.encode(variantsFile(40)))]),
          size: const Size(320, 640),
          textScale: textScale,
          locale: locale,
          stayOnToday: true,
        );
        // The tool row, in the middle of the small window (the shared
        // helper's lift is for a tall window), then the page.
        final tool = find.byKey(const ValueKey('tool-genetics'));
        await tester.runAsync(
          () => Scrollable.ensureVisible(tester.element(tool), alignment: 0.5),
        );
        await tester.pumpAndSettle();
        await tester.tap(tool);
        await settle(tester);
        // The person scrolls to the button and chooses a file.
        await tap(tester, 'genetics-choose');
        final line = find.byKey(const ValueKey('genetics-loaded-from'));
        expect(
          line,
          findsOneWidget,
          reason: 'the line naming the file is built',
        );
        expect(findWritten(loaded), findsOneWidget);
        final r = tester.getRect(line);
        // Below the 56 dp top bar and above the window's bottom.
        expect(r.top, greaterThanOrEqualTo(56), reason: 'top $r');
        expect(r.bottom, lessThanOrEqualTo(640), reason: 'bottom $r');
      });
    }
  }
}
