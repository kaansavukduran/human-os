// U052 (S003 "not verified"): Activity, Conditions, Nutrition, Medications
// and the feeling check-in on Today caught only input errors. A write that
// hangs showed the banner above the pages and nothing on the sheet; a
// refused write (`STORAGE_STOPPED`, `VAULT_LOCKED`) was an uncaught error
// and the sheet said nothing at all. Each sheet now says, in its own error
// line and in the words S003 gave the other screens: "may or may not be
// saved" for a write whose outcome is unknown, "nothing was written" for a
// refused one; never "saved", and the entry is not shown as saved. EN and
// TR at 320x640, 1× and 2× text. The hang is a never-completing future in
// a memory store; synthetic data only.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/app/bootstrap.dart';
import 'package:human_health_os/src/app/human_os_app.dart';
import 'package:human_health_os/src/core/capabilities.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';
import 'package:human_health_os/src/navigation/destinations.dart';

import '../data/s003_hanging_write_test.dart' show HangingSink;
import 'f007_measurements_test.dart' show dev, settle;
import 's003_hanging_save_test.dart' show expectBannerWhole;

Finder byKey(String key) => find.byKey(ValueKey(key));

/// One sheet: how to reach it, what to fill in, its Save and its error line.
class Sheet {
  const Sheet(this.name, this.open, this.fill, this.save, this.error);

  final String name;
  final Future<void> Function(WidgetTester tester) open;
  final Future<void> Function(WidgetTester tester) fill;
  final String save;
  final String error;
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(byKey(key));
  await tester.pump();
  await tester.tap(byKey(key));
  await settle(tester);
}

Future<void> type(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(byKey(key));
  await tester.pump();
  await tester.enterText(byKey(key), text);
  await tester.pump();
}

/// Scrolls the page [screen] until [key] is built and in view, then taps it.
Future<void> tapOn(WidgetTester tester, String screen, String key) async {
  await tester.scrollUntilVisible(
    byKey(key),
    100,
    scrollable: find
        .descendant(of: byKey(screen), matching: find.byType(Scrollable))
        .first,
  );
  await tapKey(tester, key);
}

/// Opens [id] the way a phone does: from the bar, or from the More sheet.
Future<void> openArea(WidgetTester tester, DestinationId id) async {
  final d = destinations.firstWhere((d) => d.id == id);
  final bar = byKey('nav-bar');
  final onBar = find.descendant(of: bar, matching: find.byIcon(d.icon));
  if (onBar.evaluate().isNotEmpty) {
    await tester.tap(onBar);
  } else {
    await tester.tap(
      find.descendant(of: bar, matching: find.byIcon(Icons.more_horiz)),
    );
    await settle(tester);
    final tile = find.descendant(
      of: byKey('more-sheet'),
      matching: find.byIcon(d.icon),
    );
    await tester.ensureVisible(tile);
    await tester.pump();
    await tester.tap(tile);
  }
  await settle(tester);
  expect(byKey('screen-${id.name}'), findsOneWidget);
}

final sheets = [
  Sheet(
    'activity',
    (t) async {
      await openArea(t, DestinationId.activity);
      await tapOn(t, 'screen-activity', 'act-add');
    },
    (t) => type(t, 'act-what', 'Walk'),
    'act-save',
    'act-error',
  ),
  Sheet(
    'conditions',
    (t) async {
      await openArea(t, DestinationId.conditions);
      await tapOn(t, 'screen-conditions', 'cond-add');
    },
    (t) async {
      await type(t, 'cond-name', 'Cough');
      await tapKey(t, 'cond-nature-symptom');
      await tapKey(t, 'cond-source-selfReported');
    },
    'cond-save',
    'cond-error',
  ),
  Sheet(
    'nutrition',
    (t) async {
      await openArea(t, DestinationId.nutrition);
      await tapOn(t, 'screen-nutrition', 'food-add');
    },
    (t) => type(t, 'food-what', 'Lentil soup'),
    'food-save',
    'food-error',
  ),
  Sheet(
    'medications',
    (t) async {
      await openArea(t, DestinationId.medications);
      await tapOn(t, 'screen-medications', 'meds-add');
    },
    (t) => type(t, 'meds-name', 'Vitamin D3'),
    'meds-item-save',
    'meds-error',
  ),
  Sheet(
    'feeling',
    (t) async {
      await tapOn(t, 'screen-today', 'feel-open');
    },
    (t) => tapKey(t, 'feel-energy-low'),
    'feel-save',
    'feel-error',
  ),
];

/// The app on a memory store that can hang, at 320x640 in [language] and
/// [textScale].
Future<LogRepository> start(
  WidgetTester tester,
  HangingSink sink, {
  required LanguageChoice language,
  required double textScale,
}) async {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final repo = LogRepository(
    sink: sink,
    durability: StorageDurability.localFile,
    location: 'test',
  );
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

/// Presses Save as a tap or a key would (where it lands depends on the
/// text size).
Future<void> pressSave(WidgetTester tester, String key) async {
  await tester.ensureVisible(byKey(key));
  await tester.pump();
  tester.widget<ButtonStyleButton>(byKey(key)).onPressed!();
  // The answer arrives a few microtasks later; then the frame it asks for.
  await tester.pump();
  await tester.pump();
}

/// The sheet's error line says [text], drawn whole (no line cut, inside
/// the screen's width), and every line of it can be scrolled into the
/// sheet's view: at 2× on 320x640, under the banner, the message is
/// taller than what the sheet can show at once.
Future<void> expectError(WidgetTester tester, Sheet sheet, String text) async {
  final line = byKey(sheet.error);
  expect(line, findsOneWidget, reason: '${sheet.name}: no message');
  expect(tester.widget<Text>(line).data, text, reason: sheet.name);
  final p = tester.renderObject<RenderParagraph>(
    find.descendant(of: line, matching: find.byType(RichText)).first,
  );
  expect(p.didExceedMaxLines, isFalse, reason: p.text.toPlainText());
  final view = tester.getRect(
    find.ancestor(of: line, matching: find.byType(Scrollable)).first,
  );
  expect(view.top, greaterThanOrEqualTo(0));
  expect(view.bottom, lessThanOrEqualTo(640));
  await tester.ensureVisible(line);
  await tester.pump();
  var r = tester.getRect(line);
  expect(r.left, greaterThanOrEqualTo(0));
  expect(r.right, lessThanOrEqualTo(320));
  expect(r.top, greaterThanOrEqualTo(view.top - 0.5), reason: 'first line');
  expect(r.top, lessThan(view.bottom));
  unawaited(Scrollable.ensureVisible(tester.element(line), alignment: 1));
  await tester.pump();
  r = tester.getRect(line);
  expect(r.bottom, lessThanOrEqualTo(view.bottom + 0.5), reason: 'last line');
  expect(r.bottom, greaterThan(view.top));
}

Future<void> records(WidgetTester tester, LogRepository repo, int n) async {
  final me = (await repo.profiles()).single.id;
  expect(await repo.records(me), hasLength(n), reason: 'never shown saved');
}

void main() {
  const langs = [
    (LanguageChoice.en, AppLang.en),
    (LanguageChoice.tr, AppLang.tr),
  ];
  for (final sheet in sheets) {
    for (final (choice, lang) in langs) {
      final s = S(lang);
      for (final scale in [1.0, 2.0]) {
        testWidgets('${sheet.name} ${lang.name} 320x640 $scale×: a save that '
            'hangs "may or may not be saved"; the next one "nothing was '
            'written"', (tester) async {
          final sink = HangingSink();
          final repo = await start(
            tester,
            sink,
            language: choice,
            textScale: scale,
          );
          await sheet.open(tester);
          await sheet.fill(tester);
          final hang = sink.gate = Completer<void>();
          await pressSave(tester, sheet.save);

          await tester.pump(const Duration(milliseconds: 2100));
          expect(byKey('save-status-slow'), findsOneWidget);
          expect(byKey(sheet.error), findsNothing, reason: 'still waiting');
          await tester.pump(storageGiveUpAfter);
          expect(byKey('save-status-stopped'), findsOneWidget);
          expectBannerWhole(tester, byKey('save-status-text'));
          await expectError(
            tester,
            sheet,
            s.inputError('STORAGE_NOT_RESPONDING'),
          );
          await records(tester, repo, 0);

          // Refused at once: nothing reached the disk, and it says so.
          await pressSave(tester, sheet.save);
          await expectError(tester, sheet, s.inputError('STORAGE_STOPPED'));
          expect(
            tester.widget<Text>(byKey(sheet.error)).data,
            contains(
              lang == AppLang.en
                  ? 'Nothing was written'
                  : 'Hiçbir şey '
                        'yazılmadı',
            ),
          );
          await records(tester, repo, 0);

          sink.gate = null;
          hang.complete();
          await tester.pump();
          await tester.pumpWidget(const SizedBox());
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
        });

        testWidgets('${sheet.name} ${lang.name} 320x640 $scale×: refused '
            'because the vault was locked: "nothing was written"', (
          tester,
        ) async {
          final sink = HangingSink();
          final repo = await start(
            tester,
            sink,
            language: choice,
            textScale: scale,
          );
          await sheet.open(tester);
          await sheet.fill(tester);
          repo.lock('VAULT_LOCKED');
          await pressSave(tester, sheet.save);
          await tester.pump();
          await expectError(tester, sheet, s.inputError('VAULT_LOCKED'));
          expect(
            tester.widget<Text>(byKey(sheet.error)).data,
            contains(
              lang == AppLang.en
                  ? 'Nothing was written'
                  : 'Hiçbir şey '
                        'yazılmadı',
            ),
          );
          expect(byKey('save-status-slow'), findsNothing);
          await records(tester, repo, 0);
          await tester.pumpWidget(const SizedBox());
        });
      }
    }
  }
}
