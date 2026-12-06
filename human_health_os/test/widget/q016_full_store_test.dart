// Q016 (Chromium screen matrix after I003, S003 and U052): a save that the
// development web build's store refuses, as the browser refuses a write to
// a full localStorage. Found by the matrix's new q016 cells:
//
// 1. The browser's own error went on as it was. The import page named its
//    type ("Nothing was saved (JSObject)") instead of I003's
//    VAULT_WRITE_FAILED; the five U052 screens said SAVE_FAILED ("may not
//    be saved … if it later shows up twice"), though the store kept
//    exactly what it had; and the repository took the refused line for one
//    cut short, so the next save first wrote an empty line into the store.
//    The store now says what happened (StorageWriteRefused
//    VAULT_WRITE_FAILED), in its own words: "Not saved: … Nothing was
//    written …".
// 2. The line that says so appeared under the last field, above Save, and
//    nothing brought it into view: at 1× on 320 dp on Conditions,
//    Nutrition and the Medications item sheet, and at 2× on every sheet
//    and on the import page (the notice took the place of "Add", mostly
//    below the window), so pressing Save seemed to do nothing.
//
// EN and TR at 320x640, 1× and 2× text. The browser store is a stand-in
// key-value store with a quota: a few characters still fit (an empty line
// would), a record does not. Synthetic data only.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/app/bootstrap.dart';
import 'package:human_health_os/src/app/human_os_app.dart';
import 'package:human_health_os/src/core/capabilities.dart';
import 'package:human_health_os/src/data/backup/data_files.dart' show TextSlots;
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/data/local/slot_log_sink.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f005s2_web_restore_test.dart' show FakePicker;
import 'f007_measurements_test.dart' show dev, settle;
import 'i001_import_screen_test.dart' show choose, host, small, tap;
import 'u052_review_medications_test.dart'
    show doseSheet, planSheet, seed, tapPrefix;
import 'u052_screen_save_states_test.dart' show byKey, pressSave, sheets;

const key = 'hhos.vault.v1';

/// The browser's localStorage as the development web build sees it: one
/// text value per key, written whole or not at all. With a [quota], a value
/// longer than it is refused and the old one kept (the browser throws its
/// own error, not one of the app's).
class QuotaSlots implements TextSlots {
  final map = <String, String>{};
  int? quota;

  @override
  String? get(String key) => map[key];

  @override
  void set(String key, String value) {
    if (quota != null && value.length > quota!) {
      throw StateError('QuotaExceededError (stand-in)');
    }
    map[key] = value;
  }

  @override
  void remove(String key) => map.remove(key);

  /// Full: what is stored plus a few characters fits, no record does.
  void fill() => quota = map[key]!.length + 8;
}

LogRepository browserRepo(QuotaSlots slots) => LogRepository(
  sink: SlotLogSink(slots, key),
  durability: StorageDurability.browserStorage,
  location: 'browser storage ($key)',
);

Future<LogRepository> startApp(
  WidgetTester tester,
  QuotaSlots slots, {
  required LanguageChoice language,
  required double textScale,
}) async {
  small(tester);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final repo = browserRepo(slots);
  final services = await tester.runAsync(() async {
    final report = await repo.open();
    return servicesFor(dev, HostPlatform.linux, repo, report: report);
  });
  final c = AppearanceController(
    MemoryAppearanceStore(),
    AppearanceSettings(language: language),
  );
  await tester.pumpWidget(HumanOsApp(services: services!, appearance: c));
  await settle(tester);
  return repo;
}

Future<int> recordCount(LogRepository repo) async {
  final me = (await repo.profiles()).single.id;
  return (await repo.records(me)).length;
}

/// [f] lies in the view of the scrollable around it, as drawn now (the
/// test scrolls nothing): wholly, or, when taller than the view (at 2× in
/// the test font), with its first line at the view's top.
void expectInView(WidgetTester tester, Finder f, String why) {
  final view = tester.getRect(
    find.ancestor(of: f, matching: find.byType(Scrollable)).first,
  );
  final r = tester.getRect(f);
  expect(r.top, greaterThanOrEqualTo(view.top - 0.5), reason: '$why: top');
  if (r.height <= view.height) {
    expect(
      r.bottom,
      lessThanOrEqualTo(view.bottom + 0.5),
      reason: '$why: $r below the view $view',
    );
  } else {
    // Its first line at the top of the view (below its own small padding).
    expect(r.top, lessThanOrEqualTo(view.top + 16), reason: '$why: start');
  }
}

String nothingWritten(AppLang lang) =>
    lang == AppLang.en ? 'Nothing was written' : 'Hiçbir şey yazılmadı';

void main() {
  const langs = [
    (LanguageChoice.en, AppLang.en, Locale('en')),
    (LanguageChoice.tr, AppLang.tr, Locale('tr')),
  ];
  // The five U052 screens (the Medications item sheet among them) and the
  // Medications plan and dose sheets, which need an item first.
  final all = [
    for (final sheet in sheets) (sheet, false),
    (planSheet, true),
    (doseSheet, true),
  ];
  for (final (sheet, seeded) in all) {
    for (final (choice, lang, _) in langs) {
      final s = S(lang);
      for (final scale in [1.0, 2.0]) {
        testWidgets('${sheet.name} ${lang.name} 320x640 $scale×: a write the '
            'store refuses says "nothing was written", in view, and writes '
            'nothing', (tester) async {
          final slots = QuotaSlots();
          final repo = await startApp(
            tester,
            slots,
            language: choice,
            textScale: scale,
          );
          if (seeded) await seed(tester);
          await sheet.open(tester);
          await sheet.fill(tester);
          final before = slots.map[key]!;
          final n = await recordCount(repo);

          slots.fill();
          await pressSave(tester, sheet.save);
          await tester.pump();
          final line = byKey(sheet.error);
          expect(line, findsOneWidget, reason: 'no message');
          final text = tester.widget<Text>(line).data!;
          expect(text, s.inputError('VAULT_WRITE_FAILED'));
          expect(text, contains(nothingWritten(lang)));
          expectInView(tester, line, '${sheet.name}: the line after Save');
          expect(slots.map[key], before, reason: 'the store kept its value');
          expect(await recordCount(repo), n, reason: 'never shown saved');
          expect(byKey(sheet.save), findsOneWidget, reason: 'sheet open');

          // Again, still full: still nothing at all reaches the store (an
          // empty line was written here before).
          await pressSave(tester, sheet.save);
          await tester.pump();
          expect(slots.map[key], before, reason: 'second refused save');
          expect(tester.widget<Text>(line).data, text);

          // Room again: the same entry is saved, once.
          slots.quota = null;
          await pressSave(tester, sheet.save);
          await settle(tester);
          expect(byKey(sheet.save), findsNothing, reason: 'sheet closed');
          expect(await recordCount(repo), n + 1);
          await tester.pumpWidget(const SizedBox());
        });
      }
    }
  }

  for (final (choice, lang, _) in langs) {
    final s = S(lang);
    testWidgets('plan pause ${lang.name}: a refused write says "nothing was '
        'written" and the plan stays as it was', (tester) async {
      final slots = QuotaSlots();
      final repo = await startApp(
        tester,
        slots,
        language: choice,
        textScale: 1,
      );
      await seed(tester, plan: true);
      final before = slots.map[key]!;
      final n = await recordCount(repo);
      slots.fill();
      await tapPrefix(tester, 'meds-pause-');
      final bar = byKey('meds-state-error');
      expect(bar, findsOneWidget);
      final text = tester
          .widget<Text>(find.descendant(of: bar, matching: find.byType(Text)))
          .data!;
      expect(text, s.inputError('VAULT_WRITE_FAILED'));
      expect(text, contains(nothingWritten(lang)));
      expect(slots.map[key], before);
      expect(await recordCount(repo), n);
      expect(byPrefixKey('meds-pause-'), findsOneWidget, reason: 'active');
      await tester.pumpWidget(const SizedBox());
    });
  }

  const file =
      'date,kind,value,unit\n'
      '2025-11-30 07:45,Body weight,72.4,kg\n'
      '2025-11-30 07:50,Blood pressure,128/82,mmHg\n'
      '2025-11-30 08:00,body.weight,72.5,kg\n'
      '2025-11-30 08:05,body.weight,72.6,kg\n';
  for (final (_, lang, locale) in langs) {
    final s = S(lang);
    for (final scale in [1.0, 2.0]) {
      testWidgets('import ${lang.name} 320x640 $scale×: a batch the store '
          'refuses is "Nothing was saved (VAULT_WRITE_FAILED)", in view, and '
          'can be added once there is room', (tester) async {
        small(tester);
        final slots = QuotaSlots();
        final repo = browserRepo(slots);
        final services = (await tester.runAsync(() async {
          await repo.open();
          return servicesFor(
            dev,
            HostPlatform.linux,
            repo,
            backupPicker: FakePicker(file, 'q016-synthetic.csv'),
          );
        }))!;
        await tester.pumpWidget(host(services, locale: locale, text: scale));
        await tap(tester, 'open-import');
        await choose(tester);
        expect(find.text(s.fileImportCounts(4, 0)), findsOneWidget);
        final before = slots.map[key]!;

        slots.fill();
        await tap(tester, 'import-confirm');
        final notice = byKey('import-notice');
        expect(notice, findsOneWidget);
        final shown = tester.widget<Text>(
          find.descendant(of: notice, matching: find.byType(Text)),
        );
        expect(
          plain(shown.data ?? shown.textSpan!.toPlainText()),
          s.fileImportNothingSaved(4, 'VAULT_WRITE_FAILED'),
        );
        expect(
          shown.semanticsLabel ?? shown.data,
          s.fileImportNothingSaved(4, 'VAULT_WRITE_FAILED'),
          reason: 'read out without break points',
        );
        expectInView(tester, notice, 'import notice after Add');
        expectCodeBrokenOnlyAtItsMarks(
          tester,
          find.descendant(of: notice, matching: find.byType(RichText)),
        );
        expect(slots.map[key], before);
        expect(await recordCount(repo), 0);

        slots.quota = null;
        await tap(tester, 'import-confirm');
        expect(find.text(s.fileImportSummary(4, 0)), findsOneWidget);
        expect(await recordCount(repo), 4);
      });
    }
  }
}

/// [t] without the break points and joiners the app adds to a code.
String plain(String t) => t
    .replaceAll('-\n', '')
    .replaceAll(RegExp('[\u200B\u2060]'), '')
    .replaceAll('\u00A0', ' ');

/// No line of [f] ends between two capital letters or numerals: a code
/// such as VAULT_WRITE_FAILED breaks only after its own `_` (U050, U051
/// row 3).
void expectCodeBrokenOnlyAtItsMarks(WidgetTester tester, Finder f) {
  final p = tester.renderObject<RenderParagraph>(f.first);
  final text = p.text.toPlainText();
  // The top of each character's box; a new line starts where it grows.
  double? top(int i) {
    final boxes = p.getBoxesForSelection(
      TextSelection(baseOffset: i, extentOffset: i + 1),
    );
    return boxes.isEmpty ? null : boxes.first.top;
  }

  final ends = <int>{};
  double? last;
  for (var i = 0; i < text.length; i++) {
    final t = top(i);
    if (t == null) continue;
    if (last != null && t > last + 1) ends.add(i);
    last = t;
  }
  bool code(String c) => RegExp('[A-Z0-9]').hasMatch(c);
  String near(int from, int step) {
    for (var i = from; i >= 0 && i < text.length; i += step) {
      if (!'\u200B\u2060 '.contains(text[i])) return text[i];
    }
    return '';
  }

  for (final e in ends) {
    final before = near(e - 1, -1);
    final after = near(e, 1);
    expect(
      code(before) && code(after),
      isFalse,
      reason: 'a line ends inside a code: "$before" | "$after" in "$text"',
    );
  }
}

Finder byPrefixKey(String p) => find.byWidgetPredicate(
  (w) =>
      w.key is ValueKey<String> &&
      (w.key! as ValueKey<String>).value.startsWith(p),
);
