// I003 through the screen: a save that fails in the middle of the batch
// keeps none of it, and the person reads in plain words, in English and
// Turkish, that nothing was saved and the Timeline is unchanged; the
// Timeline holds no imported entry; the preview stays, and "Add" works
// once the store takes the write. The -00:00 and old local time notes are
// whole at 2× text on 320 dp. Synthetic data only.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/bootstrap.dart';
import 'package:human_health_os/src/core/capabilities.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f005_your_data_test.dart' show dev;
import 'f005s2_web_restore_test.dart' show FakePicker;
import 'i001_import_screen_test.dart'
    show anyContains, choose, host, small, sweep, tap;

/// A development log (here in memory) that refuses the write holding its
/// [failAt]th line once armed; a refused write stores nothing.
class RefusesLine extends MemoryLogSink {
  int? failAt;
  int seen = 0;

  @override
  Future<void> appendLine(String line) async {
    final at = failAt;
    if (at != null) {
      final n = line.split('\n').where((l) => l.isNotEmpty).length;
      if (seen + n >= at) {
        failAt = null;
        throw const FileSystemException('No space left on device');
      }
      seen += n;
    }
    return super.appendLine(line);
  }
}

const file =
    'date,kind,value,unit\n'
    '2025-11-30 07:45,Body weight,72.4,kg\n'
    '2025-11-30 07:50,Blood pressure,128/82,mmHg\n'
    '2025-11-30 08:00,body.weight,72.5,kg\n'
    '2025-11-30 08:05,body.weight,72.6,kg\n';

void main() {
  for (final (locale, lang) in [
    (const Locale('en'), AppLang.en),
    (const Locale('tr'), AppLang.tr),
  ]) {
    final s = S(lang);
    for (final scale in [1.0, 2.0]) {
      testWidgets('a save that fails part way keeps nothing and says so: '
          '${locale.languageCode}, 320x640, $scale×', (tester) async {
        small(tester);
        final sink = RefusesLine();
        final services = (await tester.runAsync(() async {
          final repo = LogRepository(
            sink: sink,
            durability: StorageDurability.localFile,
            location: 'development log',
          );
          await repo.open();
          return servicesFor(
            dev,
            HostPlatform.linux,
            repo,
            backupPicker: FakePicker(file, 'olcumler.csv'),
          );
        }))!;
        await tester.pumpWidget(host(services, locale: locale, text: scale));
        await tap(tester, 'open-import');
        await choose(tester);
        expect(find.text(s.fileImportCounts(4, 0)), findsOneWidget);
        final before = sink.text;

        // The third of the four lines cannot be written.
        sink.failAt = 3;
        await tap(tester, 'import-confirm');
        // This store reports the plain disk error, named by its type (the
        // desktop file says VAULT_WRITE_FAILED).
        final shown = tester
            .widget<Text>(
              find.descendant(
                of: find.byKey(const ValueKey('import-notice')),
                matching: find.byType(Text),
              ),
            )
            .data!;
        expect(shown, s.fileImportNothingSaved(4, 'FileSystemException'));
        expect(
          shown,
          contains(lang == AppLang.en ? 'Nothing was saved' : 'Hiçbir şey'),
        );
        expect(
          shown,
          contains(
            lang == AppLang.en
                ? 'none of the 4 measurements were kept'
                : '4 ölçümün hiçbiri tutulmadı',
          ),
        );
        // Never the partial count of the code before I003.
        expect(
          find.textContaining(
            lang == AppLang.en ? 'the others were not' : 'diğerleri',
          ),
          findsNothing,
        );
        expect(sink.text, before);
        final timeline = await tester.runAsync(
          () => services.heartbeat.timeline(services.self.id),
        );
        expect(timeline, isEmpty);
        // Whole on the page, which stays on the preview.
        final seen = await sweep(tester);
        expect(anyContains(seen, shown), isTrue);
        expect(find.text(s.fileImportCounts(4, 0)), findsOneWidget);

        // The store takes the write again: the same preview is added whole.
        await tap(tester, 'import-confirm');
        expect(find.text(s.fileImportSummary(4, 0)), findsOneWidget);
        final saved = await tester.runAsync(
          () => services.heartbeat.timeline(services.self.id),
        );
        expect(saved, hasLength(4));
      });
    }

    testWidgets('-00:00 and an old local time with seconds are named, whole '
        'at 2×: ${locale.languageCode}', (tester) async {
      small(tester);
      final services = (await tester.runAsync(() async {
        final repo = inMemoryRepository();
        await repo.open();
        return servicesFor(
          dev,
          HostPlatform.linux,
          repo,
          backupPicker: FakePicker(
            'date,kind,value,unit\n'
                '2025-11-30T07:45:30-00:00,body.weight,72.4,kg\n'
                '1930-06-01T07:45:30+00:19:32,body.weight,72.5,kg\n',
            'a.csv',
          ),
        );
      }))!;
      await tester.pumpWidget(host(services, locale: locale, text: 2));
      await tap(tester, 'open-import');
      await choose(tester);
      final seen = await sweep(tester);
      expect(
        anyContains(seen, lang == AppLang.en ? 'not known' : 'bilinmediği'),
        isTrue,
      );
      expect(anyContains(seen, 'UTC+00:19:32'), isTrue);
    });
  }
}
