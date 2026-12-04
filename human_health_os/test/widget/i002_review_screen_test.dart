// I002 independent review: a preview row is drawn whole-word so an ISO
// time is never broken inside, but a line with a long unbroken run that is
// not a time (a garbled or wrongly separated line, up to 120 characters)
// must not shrink the whole row to make that run fit: it keeps the
// person's text size and breaks as before. EN and TR, 1× and 2× text on
// 320x640. Synthetic data only.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f005s2_web_restore_test.dart' show FakePicker;
import 'i001_import_screen_test.dart' show boot, choose, host, small, tap;
import 'q011_import_whole_words_test.dart' show paragraph, reveal;
import 'u050_code_floor_test.dart' show expectCodeShown;

final garble = 'x' * 100;

String file(String sep) =>
    'date${sep}kind${sep}value${sep}unit\n'
    '2025-11-30T21:15:09+03:00${sep}body.weight${sep}72.4${sep}kg\n'
    '2025-11-30 07:45$sep$garble${sep}72.4${sep}kg\n';

void main() {
  // The device's offset is this device's zone rules at that moment; the
  // app does not know where the device was then, so the note never says
  // it "was" in that zone.
  for (final lang in AppLang.values) {
    test('$lang: a different zone is said without claiming where the device '
        'was', () {
      final note = S(lang).fileImportZoneNote(
        local: '2026-11-30 02:45:30',
        written: const Duration(hours: 3),
        device: const Duration(hours: -5),
      );
      expect(note, contains('UTC−05:00'));
      expect(note, isNot(contains('was in')));
      expect(note, isNot(contains('dilimindeydi')));
      expect(note, isNot(contains('o tarihte')));
    });
  }

  for (final (locale, sep) in [
    (const Locale('en'), ','),
    (const Locale('tr'), ';'),
  ]) {
    for (final scale in [1.0, 2.0]) {
      final name = '${locale.languageCode}, 320x640, $scale×';
      testWidgets('$name: a long run that is not a time keeps the text size; '
          'an ISO time is still drawn whole', (tester) async {
        small(tester);
        final services = await boot(tester, FakePicker(file(sep), 'i002r.csv'));
        await tester.pumpWidget(host(services, locale: locale, text: scale));
        await tap(tester, 'open-import');
        await choose(tester);

        // The ISO time is still one word on its line, or (U050) drawn at
        // 0.8 of the person's size and broken only at its punctuation.
        final row2 = find.byKey(const ValueKey('import-row-2'));
        await reveal(tester, row2);
        final isoTime = '${unbrokenId('2025-11-30')}T21:15:09+03:00';
        String plain(String t) => t.replaceAll(RegExp('[\\u200B\\u2060]'), '');
        expectCodeShown(
          paragraph(tester, row2, (t) => plain(t).contains(plain(isoTime))),
          isoTime,
          person: scale,
        );

        final row3 = find.byKey(const ValueKey('import-row-3'));
        await reveal(tester, row3);
        final garbled = paragraph(tester, row3, (t) => t.contains(garble));
        expect(garbled.textScaler.scale(10), closeTo(10 * scale, 1e-9));
      });
    }
  }
}
