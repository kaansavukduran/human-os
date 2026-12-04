// I001 (G-31 first slice) through the screen: "Import measurements from a
// file" opens from Your data; the guide, the preview (every line marked
// "will be added" or "skipped" with its reason, counts at the top) and the
// summary are whole in English and Turkish at 1× and 2× text on 320x640;
// Cancel writes nothing; the summary leads to the Timeline; 10,000 lines
// are previewed without building every row. Synthetic data only.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/app_services.dart';
import 'package:human_health_os/src/app/bootstrap.dart';
import 'package:human_health_os/src/application/heartbeat_service.dart';
import 'package:human_health_os/src/core/capabilities.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/domain/records/health_record.dart';
import 'package:human_health_os/src/features/import/measurement_import_screen.dart';
import 'package:human_health_os/src/features/today/your_data_card.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f005_your_data_test.dart' show dev;
import 'f005s2_web_restore_test.dart' show FakePicker;

const file =
    'date,kind,value,unit\n'
    '2025-11-30 07:45,Body weight,72.4,kg\n'
    '2025-11-30 21:15,Blood pressure,128/82,mmHg\n'
    '2025-11-30,Blood pressure,127/80,mmHg\n'
    '2025-12-01 08:10,body.weight,159,lb\n';

Future<AppServices> boot(WidgetTester tester, FakePicker picker) async {
  final out = await tester.runAsync(() async {
    final repo = inMemoryRepository();
    await repo.open();
    return servicesFor(dev, HostPlatform.linux, repo, backupPicker: picker);
  });
  return out!;
}

/// The import screen pushed from a plain page, as Your data pushes it.
Widget host(
  AppServices services, {
  Locale locale = const Locale('en'),
  double text = 1,
  VoidCallback? onTimeline,
}) => MaterialApp(
  locale: locale,
  supportedLocales: const [Locale('en'), Locale('tr')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  theme: ThemeData(brightness: Brightness.dark),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(text)),
    child: child!,
  ),
  home: Builder(
    builder: (context) => Scaffold(
      body: Center(
        child: TextButton(
          key: const ValueKey('open-import'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => MeasurementImportScreen(
                services: services,
                onOpenTimeline: onTimeline,
              ),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  ),
);

void small(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// Texts on screen whose lines did not all fit (cut or ellipsized).
Set<String> cutTexts(WidgetTester tester) => {
  for (final e in find.byType(RichText).evaluate())
    if ((e.renderObject! as RenderParagraph).didExceedMaxLines)
      (e.renderObject! as RenderParagraph).text.toPlainText(),
};

/// Scrolls the import screen top to bottom; no text is cut and nothing
/// overflows on the way. Returns every text seen.
Future<Set<String>> sweep(WidgetTester tester) async {
  final scroller = find
      .descendant(
        of: find.byKey(const ValueKey('screen-import')),
        matching: find.byType(Scrollable),
      )
      .first;
  final element = scroller.evaluate().first;
  final scrollable = find.byElementPredicate((e) => e == element);
  final seen = <String>{};
  void look() {
    expect(cutTexts(tester), isEmpty);
    expect(tester.takeException(), isNull);
    for (final e in find.byType(RichText).evaluate()) {
      seen.add((e.renderObject! as RenderParagraph).text.toPlainText());
    }
  }

  look();
  for (var i = 0; i < 200; i++) {
    final state = tester.state<ScrollableState>(scrollable);
    final before = state.position.pixels;
    if (before >= state.position.maxScrollExtent) break;
    await tester.drag(scrollable, const Offset(0, -300));
    await tester.pumpAndSettle();
    look();
    if (state.position.pixels == before) break;
  }
  // Back to the top for the next step.
  tester.state<ScrollableState>(scrollable).position.jumpTo(0);
  await tester.pumpAndSettle();
  return seen;
}

Future<void> tap(WidgetTester tester, String key) async {
  final f = find.byKey(ValueKey(key));
  final screen = find.byKey(const ValueKey('screen-import'));
  if (f.evaluate().isEmpty && screen.evaluate().isNotEmpty) {
    await tester.scrollUntilVisible(
      f,
      200,
      scrollable: find
          .descendant(of: screen, matching: find.byType(Scrollable))
          .first,
    );
  }
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Chooses the file and waits for the preview.
Future<void> choose(WidgetTester tester) async {
  await tap(tester, 'import-choose');
  for (var i = 0; i < 400; i++) {
    if (find.byKey(const ValueKey('import-counts')).evaluate().isNotEmpty ||
        find.byKey(const ValueKey('import-notice')).evaluate().isNotEmpty) {
      break;
    }
    await tester.pump(const Duration(milliseconds: 1));
  }
  await tester.pumpAndSettle();
}

/// Whether a text seen holds [part]. Break points and joiners are set
/// aside and a no-break space reads as a space: a code drawn at its floor
/// carries break points (U050), and a word wider than its line at 0.8 of
/// the person's size is drawn there with a hyphen and a line break (U051).
bool anyContains(Set<String> texts, String part) {
  String plain(String t) => t
      .replaceAll('-\n', '')
      .replaceAll(RegExp('[\u200B\u2060]'), '')
      .replaceAll('\u00A0', ' ');
  return texts.any((t) => plain(t).contains(plain(part)));
}

void main() {
  for (final (locale, lang) in [
    (const Locale('en'), AppLang.en),
    (const Locale('tr'), AppLang.tr),
  ]) {
    final s = S(lang);
    for (final scale in [1.0, 2.0]) {
      testWidgets('guide, preview and summary are whole: '
          '${locale.languageCode}, 320x640, $scale×', (tester) async {
        small(tester);
        final picker = FakePicker(file, 'olcumler.csv');
        final services = await boot(tester, picker);
        await tester.pumpWidget(host(services, locale: locale, text: scale));
        await tap(tester, 'open-import');

        // The guide: the rules, the three-line example and every kind.
        final guide = await sweep(tester);
        expect(anyContains(guide, s.fileImportTitle), isTrue);
        expect(anyContains(guide, s.fileImportIntro), isTrue);
        expect(
          anyContains(guide, s.fileImportLimitRule(maxImportRows)),
          isTrue,
        );
        expect(
          anyContains(
            guide,
            importExampleShown(
              s.fileImportExample,
              lang == AppLang.tr ? ';' : ',',
            ).split('\n').first,
          ),
          isTrue,
        );
        for (final k in importableKinds) {
          expect(anyContains(guide, s.recordKind(k)), isTrue, reason: k.code);
          expect(anyContains(guide, k.code), isTrue, reason: k.code);
        }

        // The preview: counts at the top, each line with its outcome.
        await choose(tester);
        expect(find.text(s.fileImportCounts(2, 2)), findsOneWidget);
        final preview = await sweep(tester);
        expect(anyContains(preview, s.fileImportWillAdd), isTrue);
        // I001 follow-up (review F-1): a date without a time is skipped
        // with its reason in words; no time is made up for it.
        final noTime = s.fileImportSkipped(
          s.fileImportSkipReason(ImportSkip.timeMissing),
        );
        expect(anyContains(preview, noTime), isTrue);
        expect(anyContains(preview, '12:00'), isFalse);
        expect(
          anyContains(
            preview,
            s.fileImportSkipped(
              s.fileImportSkipReason(
                ImportSkip.unitNotCanonical,
                unitText: 'lb',
                expected: const ['kg'],
              ),
            ),
          ),
          isTrue,
        );
        expect(
          await tester.runAsync(
            () => services.heartbeat.repository.records(services.self.id),
          ),
          isEmpty,
        );

        // The summary.
        await tap(tester, 'import-confirm');
        expect(find.text(s.fileImportSummary(2, 2)), findsOneWidget);
        final done = await sweep(tester);
        expect(
          anyContains(done, s.fileImportSummaryWhere('olcumler.csv')),
          isTrue,
        );
        final saved = await tester.runAsync(
          () => services.heartbeat.repository.records(services.self.id),
        );
        expect(saved, hasLength(2));
        expect(
          saved!.every((r) => r.provenance.kind == ProvenanceKind.imported),
          isTrue,
        );
        // The date-only blood pressure (127/80) was not saved.
        expect(
          saved
              .map((r) => r.details)
              .whereType<BloodPressureDetails>()
              .map((d) => d.systolic),
          [128],
        );
      });
    }
  }

  testWidgets('Cancel after the preview writes nothing and says so', (
    tester,
  ) async {
    final picker = FakePicker(file, 'a.csv');
    final services = await boot(tester, picker);
    await tester.pumpWidget(host(services));
    await tap(tester, 'open-import');
    await choose(tester);
    await tap(tester, 'import-cancel');
    expect(find.text(S(AppLang.en).fileImportCancelled), findsOneWidget);
    expect(find.byKey(const ValueKey('import-choose')), findsOneWidget);
    expect(
      await tester.runAsync(
        () => services.heartbeat.repository.records(services.self.id),
      ),
      isEmpty,
    );
  });

  testWidgets('no file chosen, and a file that is too large, write nothing', (
    tester,
  ) async {
    final picker = FakePicker(null);
    final services = await boot(tester, picker);
    await tester.pumpWidget(host(services));
    await tap(tester, 'open-import');
    await choose(tester);
    expect(find.text(S(AppLang.en).fileImportNoFile), findsOneWidget);
    expect(picker.limit?.bytes, maxImportFileBytes);
    expect(picker.limit?.code, 'IMPORT_FILE_TOO_LARGE');
  });

  testWidgets('the summary leads to the Timeline', (tester) async {
    final picker = FakePicker(file, 'a.csv');
    final services = await boot(tester, picker);
    var opened = 0;
    await tester.pumpWidget(host(services, onTimeline: () => opened++));
    await tap(tester, 'open-import');
    await choose(tester);
    await tap(tester, 'import-confirm');
    await tap(tester, 'import-open-timeline');
    expect(opened, 1);
    expect(find.byKey(const ValueKey('screen-import')), findsNothing);
  });

  testWidgets('10,000 lines: the preview builds only the rows in view', (
    tester,
  ) async {
    small(tester);
    final b = StringBuffer();
    final start = DateTime.utc(2020);
    for (var i = 0; i < maxImportRows + 5; i++) {
      final t = start.add(Duration(minutes: i));
      String two(int v) => v.toString().padLeft(2, '0');
      b.writeln(
        '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:'
        '${two(t.minute)},vital.resting_heart_rate,${50 + i % 40},bpm',
      );
    }
    final picker = FakePicker(b.toString(), 'big.csv');
    final services = await boot(tester, picker);
    await tester.pumpWidget(host(services));
    await tap(tester, 'open-import');
    await choose(tester);
    final s = S(AppLang.en);
    expect(find.text(s.fileImportCounts(maxImportRows, 0)), findsOneWidget);
    expect(find.byKey(const ValueKey('import-not-read')), findsOneWidget);
    final built = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('import-row-'),
    );
    expect(built.evaluate().length, lessThan(60));
  });

  testWidgets('review I001: a 2 MB line and hidden marks are shown short and '
      'visible, the file name without its marks', (tester) async {
    small(tester);
    final huge = 'x' * (2 * 1024 * 1024 - 64);
    final picker = FakePicker(
      '$huge\n2025-11-30 07:45,kg\u202Eweight,72,kg\n',
      '\u202Evsc.a\n.csv',
    );
    final services = await boot(tester, picker);
    await tester.pumpWidget(host(services));
    await tap(tester, 'open-import');
    await choose(tester);
    final s = S(AppLang.en);
    expect(find.text(s.fileImportCounts(0, 2)), findsOneWidget);
    expect(find.text(s.fileImportFileLine('vsc.a.csv')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('import-status-2')),
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('screen-import')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    final texts = {
      for (final e in find.byType(RichText).evaluate())
        (e.renderObject! as RenderParagraph).text.toPlainText(),
    };
    expect(texts.every((t) => t.length < 2000), isTrue);
    expect(texts.any((t) => t.contains('\u202E')), isFalse);
    expect(anyContains(texts, 'kg\ufffdweight'), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Your data offers the import and opens it', (tester) async {
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final services = await boot(tester, FakePicker(file));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(children: [YourDataCard(services: services)]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final entry = find.byKey(const ValueKey('import-measurements'));
    expect(entry, findsOneWidget);
    expect(
      find.descendant(
        of: entry,
        matching: find.text(S(AppLang.en).fileImportTitle),
      ),
      findsOneWidget,
    );
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('screen-import')), findsOneWidget);
    expect(find.byKey(const ValueKey('import-choose')), findsOneWidget);
  });
}
