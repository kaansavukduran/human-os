// Q015 FU-1 re-run: after "Add", the import page starts at its top, where
// the summary is. The page jumped to the top once, in the frame after the
// summary was built; the lazy list then laid out its first rows with
// their real heights and corrected the scroll offset, so the summary's
// first line sat under the top bar (screen matrix, 2× text on 320 dp,
// English: 128 px down, text_scaled_2x FAIL on the clipped summary). Each
// step now has its own scroll view, laid out from its first row. 320x640 at 1× and 2× text in every
// font the app offers, EN and TR. The file is SYNTHETIC (the screen
// matrix's own rows).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';

import 'f005s2_web_restore_test.dart' show FakePicker;
import 'i001_import_screen_test.dart' show boot, choose, small, tap;
import 'u048_genetics_clinvar_new_file_test.dart' show loadBundledFonts;
import 'u050_code_floor_test.dart' show themedHost;

const _name = 'q011-synthetic-measurements.csv';

final _file = [
  'date,kind,value,unit',
  '2026-11-20 07:45,Body weight,72.4,kg',
  '2026-11-20 21:15,Blood pressure,128/82,mmHg',
  '2026-11-21 08:10,glucose.capillary,5.4,mmol/L',
  '2026-11-21 08:30,"Body fat, as the device showed",24.5,%',
  '2026-11-22 07:50,Synthetic kind,10,kg',
  '2026-11-22 07:55,Body weight,160,lb',
  '2026-11-23,Body weight,72.1,kg',
  '2099-01-01 08:00,Body weight,72.0,kg',
  '2026-11-23 08:00,Body weight,,kg',
  '2026-11-23 08:05,Body weight,abc,kg',
  '2026-11-23 08:10,Body weight,800,kg',
  '2026-11-20 07:45,Body weight,72.4,kg',
  'SYNTHETIC line (Q015 test) ${'0123456789' * 40}',
  '',
].join('\n');

ScrollPosition _position(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byKey(const ValueKey('screen-import')),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position;

void main() {
  // Nothing moves the page after the step is built: an earlier try that
  // looked again in the next frames took the person's first scroll of the
  // preview back to the top (the screen matrix's 1× preview could not
  // reach its rows).
  // After Cancel, "Nothing was saved." is in view below the top bar, with
  // "Choose a file" right under it (Q011). Once the guide started at its
  // top, the notice was under the window's bottom at 2× (screen matrix,
  // 2× Cancel: 836 px down); the notice now comes first, before the
  // introduction.
  for (final locale in const [Locale('en'), Locale('tr')]) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets('${locale.languageCode}, 320x640, $scale×, every font: '
          'after Cancel the notice is in view below the top bar', (
        tester,
      ) async {
        small(tester);
        await tester.runAsync(loadBundledFonts);
        for (final font in FontChoice.values) {
          final services = await boot(tester, FakePicker(_file, _name));
          await tester.pumpWidget(
            themedHost(services, locale: locale, text: scale, font: font),
          );
          await tap(tester, 'open-import');
          await choose(tester);
          await tap(tester, 'import-cancel');
          await tester.pumpAndSettle();
          final bar = tester.getRect(find.byType(AppBar));
          final r = tester.getRect(find.byKey(const ValueKey('import-notice')));
          expect(r.top, greaterThanOrEqualTo(bar.bottom), reason: '$r');
          expect(r.bottom, lessThanOrEqualTo(640), reason: '${font.name} $r');
          final button = tester.getRect(
            find.byKey(const ValueKey('import-choose')),
          );
          expect(button.bottom, lessThanOrEqualTo(640), reason: font.name);
          await tester.pumpWidget(const SizedBox());
        }
      });
    }
  }

  for (final locale in const [Locale('en'), Locale('tr')]) {
    testWidgets('${locale.languageCode}, 320x640: the person\'s first scroll '
        'of the preview stays where they scrolled', (tester) async {
      small(tester);
      final services = await boot(tester, FakePicker(_file, _name));
      await tester.pumpWidget(
        themedHost(
          services,
          locale: locale,
          text: 1.0,
          font: FontChoice.system,
        ),
      );
      await tap(tester, 'open-import');
      await choose(tester);
      expect(_position(tester).pixels, 0);
      await tester.drag(
        find.byKey(const ValueKey('screen-import')),
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      expect(_position(tester).pixels, greaterThan(200));
      await tester.pumpWidget(const SizedBox());
    });
  }

  for (final locale in const [Locale('en'), Locale('tr')]) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets('${locale.languageCode}, 320x640, $scale×, every font: '
          'after Add the summary is in view below the top bar', (tester) async {
        small(tester);
        await tester.runAsync(loadBundledFonts);
        for (final font in FontChoice.values) {
          final services = await boot(tester, FakePicker(_file, _name));
          await tester.pumpWidget(
            themedHost(services, locale: locale, text: scale, font: font),
          );
          await tap(tester, 'open-import');
          await choose(tester);
          await tap(tester, 'import-confirm');
          await tester.pumpAndSettle();
          final summary = find.byKey(const ValueKey('import-summary'));
          expect(summary, findsOneWidget);
          final bar = tester.getRect(find.byType(AppBar));
          final r = tester.getRect(summary);
          expect(
            r.top,
            greaterThanOrEqualTo(bar.bottom),
            reason: '${font.name}: summary $r under the top bar $bar',
          );
          final position = tester
              .state<ScrollableState>(
                find
                    .descendant(
                      of: find.byKey(const ValueKey('screen-import')),
                      matching: find.byType(Scrollable),
                    )
                    .first,
              )
              .position;
          expect(position.pixels, 0, reason: font.name);
          await tester.pumpWidget(const SizedBox());
        }
      });
    }
  }
}
