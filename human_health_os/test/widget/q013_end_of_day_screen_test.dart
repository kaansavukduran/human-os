// Q013 (I002 review L-2) through the screen, EN and TR at 1× and 2× text on
// 320x640: a `24:00` line is skipped with its own reason, which names the
// line's time as 00:00 of the next day, that date never broken inside;
// not "not on the calendar". Synthetic data only.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/application/heartbeat_service.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f005s2_web_restore_test.dart' show FakePicker;
import 'i001_import_screen_test.dart'
    show anyContains, boot, choose, host, small, sweep, tap;
import 'q011_import_whole_words_test.dart' show linesOf, paragraph, reveal;

const file =
    'date,kind,value,unit\n'
    '2025-11-22 24:00,Body weight,72.4,kg\n'
    '2025-11-23 00:00,Body weight,72.3,kg\n';

void main() {
  for (final (locale, lang) in [
    (const Locale('en'), AppLang.en),
    (const Locale('tr'), AppLang.tr),
  ]) {
    final s = S(lang);
    for (final scale in [1.0, 2.0]) {
      testWidgets('${locale.languageCode}, 320x640, $scale×: 24:00 has its '
          'own reason', (tester) async {
        small(tester);
        final services = await boot(tester, FakePicker(file, 'q013.csv'));
        await tester.pumpWidget(host(services, locale: locale, text: scale));
        await tap(tester, 'open-import');
        await choose(tester);
        expect(find.text(s.fileImportCounts(1, 1)), findsOneWidget);
        final preview = await sweep(tester);
        final date = unbrokenId('2025-11-23');
        final next = '$date 00:00';
        final status = s.fileImportSkipped(
          s.fileImportSkipReason(ImportSkip.endOfDay, value: next),
        );
        expect(anyContains(preview, status), isTrue);
        expect(
          anyContains(
            preview,
            s.fileImportSkipReason(ImportSkip.dateImpossible),
          ),
          isFalse,
        );
        // The next day's date is never broken inside (the time may start
        // the next line). At 2× the test font's square glyphs make the date
        // wider than the whole 260 dp line, so it is checked at 1×.
        final row = find.byKey(const ValueKey('import-row-2'));
        await reveal(tester, row);
        final p = paragraph(tester, row, (t) => t == status);
        if (scale == 1.0) expect(linesOf(p, date), 1);
      });
    }
  }
}
