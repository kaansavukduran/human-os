// I002 through the screen, EN and TR at 1× and 2× text on 320x640: the
// guide names seconds and ISO 8601 (its long example never broken inside);
// a line with seconds and ISO lines with a zone are added, a zone line is
// shown in this device's time and a different zone is said plainly; a
// fraction of a second and an impossible offset are skipped with their
// reasons; what is saved keeps the seconds and the exact instant. The
// device's zone is the test process's (run under several TZ values).
// Synthetic data only.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/application/heartbeat_service.dart';
import 'package:human_health_os/src/domain/records/health_record.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f005s2_web_restore_test.dart' show FakePicker;
import 'i001_import_screen_test.dart'
    show anyContains, boot, choose, host, small, sweep, tap;
import 'q011_import_whole_words_test.dart' show paragraph, reveal, screenScroll;
import 'u050_code_floor_test.dart' show expectCodeShown;

const file =
    'date,kind,value,unit\n'
    '2025-11-30 07:45:30,Body weight,72.4,kg\n'
    '2025-11-30T21:15:09+03:00,Blood pressure,128/82,mmHg\n'
    '2025-11-30T08:00:00Z,body.weight,72.0,kg\n'
    '2025-11-30T08:10:00.5,body.weight,72.1,kg\n'
    '2025-11-30T08:20+15:00,body.weight,72.2,kg\n';

String two(int v) => v.toString().padLeft(2, '0');

/// [utc] on this device's clock, with seconds.
String localOf(DateTime utc) {
  final l = utc.toLocal();
  return '${l.year}-${two(l.month)}-${two(l.day)} '
      '${two(l.hour)}:${two(l.minute)}:${two(l.second)}';
}

void main() {
  for (final (locale, lang) in [
    (const Locale('en'), AppLang.en),
    (const Locale('tr'), AppLang.tr),
  ]) {
    final s = S(lang);
    for (final scale in [1.0, 2.0]) {
      final name = '${locale.languageCode}, 320x640, $scale×';
      testWidgets('$name: guide, preview with seconds and zones, and the '
          'saved instants', (tester) async {
        small(tester);
        final services = await boot(tester, FakePicker(file, 'i002.csv'));
        await tester.pumpWidget(host(services, locale: locale, text: scale));
        await tap(tester, 'open-import');

        final guide = await sweep(tester);
        expect(anyContains(guide, s.fileImportDateRule), isTrue);
        expect(anyContains(guide, s.fileImportIsoRule), isTrue);
        // The ISO example is one word, never broken inside, or (U050) at
        // 0.8 of the person's size and broken only at its punctuation.
        // Its prose may be drawn at 0.8 with a word broken (U051).
        String plain(String t) =>
            t.replaceAll('-\n', '').replaceAll(RegExp('[\\u200B\\u2060]'), '');
        final iso = find.byWidgetPredicate(
          (w) =>
              w is RichText &&
              plain(w.text.toPlainText()) == plain(s.fileImportIsoRule),
        );
        await reveal(tester, iso);
        final example = '${unbrokenId('2026-11-30')}T07:45:30';
        expectCodeShown(
          paragraph(
            tester,
            find.byKey(const ValueKey('screen-import')),
            (t) => plain(t) == plain(s.fileImportIsoRule),
          ),
          example,
          person: scale,
        );

        tester.state<ScrollableState>(screenScroll()).position.jumpTo(0);
        await tester.pumpAndSettle();
        await choose(tester);
        expect(find.text(s.fileImportCounts(3, 2)), findsOneWidget);
        final preview = await sweep(tester);

        // The blood pressure line: shown in this device's time, and the
        // zone said plainly when it is not this device's.
        final bpAt = DateTime.utc(2025, 11, 30, 18, 15, 9);
        expect(
          anyContains(
            preview,
            s.fileImportZoneNote(
              local: localOf(bpAt),
              written: const Duration(hours: 3),
              device: bpAt.toLocal().timeZoneOffset,
            ),
          ),
          isTrue,
        );
        final zAt = DateTime.utc(2025, 11, 30, 8);
        expect(
          anyContains(
            preview,
            s.fileImportZoneNote(
              local: localOf(zAt),
              written: Duration.zero,
              device: zAt.toLocal().timeZoneOffset,
            ),
          ),
          isTrue,
        );
        expect(
          anyContains(
            preview,
            s.fileImportSkipped(
              s.fileImportSkipReason(ImportSkip.fractionOfSecond),
            ),
          ),
          isTrue,
        );
        expect(
          anyContains(
            preview,
            s.fileImportSkipped(
              s.fileImportSkipReason(
                ImportSkip.offsetImpossible,
                value: '+15:00',
              ),
            ),
          ),
          isTrue,
        );

        // The line with local seconds names no zone.
        await reveal(tester, find.byKey(const ValueKey('import-row-2')));
        expect(find.byKey(const ValueKey('import-zone-2')), findsNothing);
        // The ISO time of line 3 is one word on its line (or, U050, at its
        // floor and broken only at its punctuation).
        final row3 = find.byKey(const ValueKey('import-row-3'));
        await reveal(tester, row3);
        final isoTime = '${unbrokenId('2025-11-30')}T21:15:09+03:00';
        expectCodeShown(
          paragraph(tester, row3, (t) => plain(t).contains(plain(isoTime))),
          isoTime,
          person: scale,
        );

        tester.state<ScrollableState>(screenScroll()).position.jumpTo(0);
        await tester.pumpAndSettle();
        await tap(tester, 'import-confirm');
        expect(find.text(s.fileImportSummary(3, 2)), findsOneWidget);
        final saved = await tester.runAsync(
          () => services.heartbeat.repository.records(services.self.id),
        );
        expect(
          {for (final r in saved!) r.observedAt},
          {DateTime(2025, 11, 30, 7, 45, 30).toUtc(), bpAt, zAt},
        );
        expect(
          saved.map((r) => r.details).whereType<BloodPressureDetails>(),
          hasLength(1),
        );
      });
    }
  }
}
