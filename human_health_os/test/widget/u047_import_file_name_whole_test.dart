// U047 (Q011 FU-2): the imported file's name is kept whole on its line:
// on the import page's "File: …" line, in the summary, and in the Timeline
// details ("From the file “…”"). A word joiner follows each hyphen and a
// space is a no-break space, for display only: the record's provenance
// keeps the plain name. EN and TR at 320x640; at 2× text the name is wider
// than the line and still breaks, nothing cut. Synthetic data only.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/app_services.dart';
import 'package:human_health_os/src/domain/records/health_record.dart';
import 'package:human_health_os/src/features/timeline/timeline_screen.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f005s2_web_restore_test.dart' show FakePicker;
import 'i001_import_screen_test.dart'
    show boot, choose, file, host, small, sweep, tap;

/// A synthetic file name: shorter than a line at 1×, but not with the
/// words before it, so a line would break at its hyphen or its space.
const name = 'tansiyon-kas 2.csv';

/// The paragraph on screen whose text holds [part], or null.
RenderParagraph? paragraphWith(WidgetTester tester, String part) {
  for (final e in find.byType(RichText).evaluate()) {
    final p = e.renderObject! as RenderParagraph;
    if (p.text.toPlainText().contains(part)) return p;
  }
  return null;
}

/// The number of lines the shown [part] of [p] is drawn on.
int linesOf(RenderParagraph p, String part) {
  final text = p.text.toPlainText();
  final start = text.indexOf(part);
  expect(start, isNonNegative);
  final boxes = p.getBoxesForSelection(
    TextSelection(baseOffset: start, extentOffset: start + part.length),
  );
  return boxes.map((b) => b.top.round()).toSet().length;
}

void expectWholeLine(WidgetTester tester, String line, String shownName) {
  final p = paragraphWith(tester, line);
  expect(p, isNotNull, reason: 'shown: $line');
  expect(p!.didExceedMaxLines, isFalse);
  expect(linesOf(p, shownName), 1, reason: 'whole on one line: $line');
}

Widget timelineHost(AppServices services, Locale locale) => MaterialApp(
  locale: locale,
  supportedLocales: const [Locale('en'), Locale('tr')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: Scaffold(body: TimelineScreen(services: services)),
);

void main() {
  test('unbrokenFileName joins the name for display only', () {
    expect(unbrokenFileName(name), 'tansiyon-⁠kas 2.csv');
    expect(unbrokenFileName('plain.csv'), 'plain.csv');
  });

  for (final (locale, lang) in [
    (const Locale('en'), AppLang.en),
    (const Locale('tr'), AppLang.tr),
  ]) {
    final s = S(lang);
    final shown = unbrokenFileName(name);

    testWidgets('${locale.languageCode} 320x640 1×: the file name is whole on '
        'its line in the preview, the summary and the Timeline details; '
        'the record keeps the plain name', (tester) async {
      small(tester);
      final services = await boot(tester, FakePicker(file, name));
      await tester.pumpWidget(host(services, locale: locale));
      await tap(tester, 'open-import');
      await choose(tester);
      expectWholeLine(tester, s.fileImportFileLine(shown), shown);

      await tap(tester, 'import-confirm');
      final where = s.fileImportSummaryWhere(shown);
      final done = await sweep(tester);
      expect(done.any((t) => t.contains(where)), isTrue);
      await tester.scrollUntilVisible(
        find.textContaining(where),
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('screen-import')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expectWholeLine(tester, where, shown);

      // Provenance keeps the plain name: no joiner, no no-break space.
      final saved = (await tester.runAsync(
        () => services.heartbeat.repository.records(services.self.id),
      ))!;
      expect(saved, hasLength(2));
      for (final r in saved) {
        expect(r.provenance.kind, ProvenanceKind.imported);
        expect(r.provenance.sourceId, name);
      }

      // The Timeline: an imported record's details name the file whole.
      // A new app (not the import page's route stack).
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(timelineHost(services, locale));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      final rootId = saved.first.id;
      final row = find.byKey(ValueKey('timeline-entry-$rootId'));
      await tester.scrollUntilVisible(
        row,
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('screen-timeline')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(row);
      await tester.pumpAndSettle();
      final toggle = find.byKey(ValueKey('details-timeline-$rootId'));
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      final from = s.importedFromFile(shown);
      await tester.ensureVisible(find.text(from));
      await tester.pumpAndSettle();
      expectWholeLine(tester, from, shown);
      expect(tester.takeException(), isNull);
    });

    testWidgets('${locale.languageCode} 320x640 2×: a name wider than the '
        'line still breaks; nothing is cut', (tester) async {
      small(tester);
      final services = await boot(tester, FakePicker(file, name));
      await tester.pumpWidget(host(services, locale: locale, text: 2));
      await tap(tester, 'open-import');
      await choose(tester);
      final preview = await sweep(tester);
      // Shown joined (literal: a joiner after the hyphen, a no-break
      // space), so it breaks only where it must.
      const joined = 'tansiyon-\u2060kas\u00A02.csv';
      expect(preview.any((t) => t.contains(joined)), isTrue);
      expect(preview.any((t) => t.contains(s.fileImportFileLine(shown))), true);
      await tap(tester, 'import-confirm');
      final done = await sweep(tester);
      expect(
        done.any((t) => t.contains(s.fileImportSummaryWhere(shown))),
        true,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
