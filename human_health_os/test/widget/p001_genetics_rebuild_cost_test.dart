// P001 (U047 review R-2): the cost of one Genetics rebuild with a large
// file loaded. The genome is SYNTHETIC: 600,000 invented rsIDs, generated
// here at test time and never written anywhere. The times printed are
// from the debug (JIT) test host only: they are recorded, never asserted.
// The regression guard is the count of index builds
// (p001_genetics_index_once_test.dart), not a time.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/app_services.dart';
import 'package:human_health_os/src/app/bootstrap.dart';
import 'package:human_health_os/src/core/capabilities.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/domain/genetics/raw_genome.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';
import 'package:human_health_os/src/features/genetics/genetics_screen.dart';

import 'g001_genetics_test.dart' show FakePicker, dev;

/// A SYNTHETIC raw genome of [n] variants with invented rsIDs.
String syntheticGenome(int n) {
  final b = StringBuffer()
    ..writeln('# SYNTHETIC test genome: invented rsIDs, not a person\'s data')
    ..writeln('# rsid\tchromosome\tposition\tgenotype');
  for (var i = 0; i < n; i++) {
    b
      ..write('rs')
      ..write(900000000 + i)
      ..write('\t')
      ..write((i % 22) + 1)
      ..write('\t')
      ..write(i + 1)
      ..write('\t')
      ..writeln(i % 7 == 0 ? '--' : 'AG');
  }
  return b.toString();
}

/// Services whose genome chooser is [picker] (a memory log, development).
Future<AppServices> servicesWith(WidgetTester tester, FakePicker picker) async {
  final s = await tester.runAsync(() async {
    final repo = LogRepository(
      sink: MemoryLogSink(),
      durability: StorageDurability.localFile,
      location: 'test',
    );
    final report = await repo.open();
    return servicesFor(
      dev,
      HostPlatform.linux,
      repo,
      report: report,
      genomePicker: picker,
    );
  });
  return s!;
}

/// The Genetics screen alone, in [locale], under a parent that [rebuild]
/// rebuilds without changing anything the page shows. [parse] stands in
/// for the reader.
Future<void Function()> pumpGenetics(
  WidgetTester tester,
  AppServices services,
  GenomeFile Function(Uint8List bytes) parse, {
  Locale locale = const Locale('en'),
  Size size = const Size(1280, 2000),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  late StateSetter set;
  var tick = 0;
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      supportedLocales: const [Locale('en'), Locale('tr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: StatefulBuilder(
        builder: (context, setState) {
          set = setState;
          // A new widget each time: the page's build runs again.
          return GeneticsScreen(
            key: const ValueKey('p001-genetics'),
            services: services,
            parse: (b) => parse(b),
          );
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
  return () => set(() => tick++);
}

/// Microseconds of one [pump] after [act].
Future<int> timed(WidgetTester tester, void Function() act) async {
  final w = Stopwatch()..start();
  act();
  await tester.pump();
  w.stop();
  return w.elapsedMicroseconds;
}

String ms(List<int> us) {
  final s = [...us]..sort();
  String f(int v) => (v / 1000).toStringAsFixed(1);
  return 'median ${f(s[s.length ~/ 2])} ms, min ${f(s.first)}, '
      'max ${f(s.last)} (n=${s.length})';
}

void main() {
  // 3,000 is the same page with a small file: the cost a rebuild has
  // whatever the file's size.
  for (final n in [3000, 600000]) {
    testWidgets('$n SYNTHETIC variants: per-rebuild time on the debug '
        'host is printed (not asserted)', (tester) async {
      final w = Stopwatch()..start();
      final file = parseRawGenome(syntheticGenome(n));
      final parseMs = w.elapsedMilliseconds;
      expect(file.variants.length, n);
      final picker = FakePicker([('p001-synthetic.txt', Uint8List(0))]);
      final services = await servicesWith(tester, picker);
      final rebuild = await pumpGenetics(tester, services, (_) => file);

      await tester.tap(find.byKey(const ValueKey('genetics-choose')));
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('genetics-loaded-from')),
        findsOneWidget,
      );
      expect(find.textContaining(': $n'), findsWidgets);

      // Warm up once, then measure.
      await timed(tester, rebuild);
      final plain = [for (var i = 0; i < 7; i++) await timed(tester, rebuild)];

      // A search keystroke: the filter itself is new work, once.
      final search = find.byKey(const ValueKey('genetics-search'));
      final typed = <int>[];
      for (final q in ['rs9000', 'rs90000', 'rs900001']) {
        final sw = Stopwatch()..start();
        await tester.enterText(search, q);
        await tester.pump();
        typed.add(sw.elapsedMicroseconds);
      }
      // Unrelated rebuilds with a query set: nothing to recompute.
      final withQuery = [
        for (var i = 0; i < 5; i++) await timed(tester, rebuild),
      ];

      // ignore: avoid_print
      print(
        'P001 debug-host timing, $n SYNTHETIC variants '
        '(parse on the test thread $parseMs ms, outside the page):\n'
        '  rebuild, no query:   ${ms(plain)}\n'
        '  search keystroke:    ${ms(typed)}\n'
        '  rebuild, with query: ${ms(withQuery)}',
      );
      await tester.pumpWidget(const SizedBox());
    });
  }
}
