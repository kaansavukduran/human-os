// U055: no line that says a save did not land, or may not have landed, is
// cut. U054 found the weight card's refusal cut after three lines with an
// ellipsis at 320 dp and 2× text, hiding "Nothing was written"
// (`FieldRefusal`'s `maxLines`); a field's own error line (`errorMaxLines`)
// is cut the same way. Each line below is laid out whole at 320x640, EN and
// TR, 1× and 2× text: no ellipsis (`didExceedMaxLines` false), as tall as
// the whole text at its width, inside the screen, no other text on screen
// cut and nothing overflowing.
//
// The store's refusal on all ten screens of U054; on the weight card and a
// Timeline correction also the unknown outcome ("may or may not be saved"),
// the refusal after it (`STORAGE_STOPPED`), the "Still saving" and "Saving
// stopped" banners, a save refused because Human OS was locked, and a
// record rule's refusal ("Not saved … Nothing was written") in the field's
// own error line; on the measurement sheet a typed value refused with
// "Nothing was saved" in the field's error line. Synthetic data only.
import 'dart:async' show Completer;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/app/bootstrap.dart';
import 'package:human_health_os/src/app/human_os_app.dart';
import 'package:human_health_os/src/core/capabilities.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart'
    show StorageDurability;
import 'package:human_health_os/src/domain/records/health_record.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import '../data/s003_hanging_write_test.dart' show HangingSink;
import 'f007_measurements_test.dart' show dev, settle;
import 'i001_import_screen_test.dart' show cutTexts, small;
import 'q016_full_store_test.dart' show QuotaSlots;
import 'u052_screen_save_states_test.dart'
    show byKey, pressSave, tapKey, tapOn, type;
import 'u054_refusal_said_again_test.dart';

/// A store that refuses the next record with a record rule
/// (`VALUE_NOT_FINITE`) while [refuse] is set: the rule's own words, which
/// say nothing was written, go in the field's error line.
class RuleRefusingRepo extends LogRepository {
  RuleRefusingRepo(LogSink sink)
    : super(
        sink: sink,
        durability: StorageDurability.localFile,
        location: 'test',
      );

  bool refuse = false;

  @override
  Future<void> appendRecord(HealthRecord record) {
    if (refuse) {
      throw const RecordValidationError('VALUE_NOT_FINITE', 'stand-in');
    }
    return super.appendRecord(record);
  }
}

/// The app on [repo] at 320x640 in [language] and [scale], one weight
/// recorded (its id in the rig, for the Timeline).
Future<Rig> startOn(
  WidgetTester tester,
  LanguageChoice language,
  double scale,
  LogRepository repo,
) async {
  small(tester);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final (services, weight) = (await tester.runAsync(() async {
    final report = await repo.open();
    final services = await servicesFor(
      dev,
      HostPlatform.linux,
      repo,
      report: report,
    );
    final w = await services.heartbeat.recordWeightKg(
      profileId: services.self.id,
      input: '72.4',
    );
    return (services, w);
  }))!;
  final c = AppearanceController(
    MemoryAppearanceStore(),
    AppearanceSettings(language: language),
  );
  await tester.pumpWidget(HumanOsApp(services: services, appearance: c));
  await settle(tester);
  return Rig(QuotaSlots(), RefusingFiles(), repo, services, weight.id);
}

/// Every line this FORGE is about, in [s]'s language: the store's
/// answers, the banners, the sheets' own refusals and the typed and rule
/// refusals that say nothing was saved.
List<String> statusTexts(S s) => [
  for (final code in const [
    'VAULT_WRITE_FAILED',
    'VAULT_LOCKED',
    'VAULT_MISSING',
    'VAULT_CHANGED',
    'VAULT_WRITE_REFUSED',
    'VAULT_READ_ONLY',
    'STORAGE_NOT_RESPONDING',
    'STORAGE_STOPPED',
    'SAVE_FAILED',
    'CHECKPOINT_FAILED',
    'RESTART_REQUIRED',
    'VALUE_NOT_FINITE',
    'NOT_POSITIVE',
    'OUT_OF_DEFINITION',
    'EMPTY',
  ])
    s.inputError(code),
  s.saveSlow,
  s.saveStopped(storageGiveUpAfter.inSeconds),
  s.saveFailed,
  s.sleepSaveFailed,
];

/// [text] (a [Text]) says [words], laid out whole: not cut after a line
/// limit, as tall as all of its lines at its width, inside the screen; no
/// other status line on screen cut, nothing overflowing.
void expectWhole(
  WidgetTester tester,
  Finder text,
  String words,
  String why,
  S s,
) {
  expect(text, findsOneWidget, reason: '$why: shown');
  final p = tester.renderObject<RenderParagraph>(
    find.descendant(of: text, matching: find.byType(RichText)).first,
  );
  expect(p.text.toPlainText(), words, reason: why);
  expect(p.didExceedMaxLines, isFalse, reason: '$why: cut ($words)');
  final whole = TextPainter(
    text: p.text,
    textDirection: p.textDirection,
    textAlign: p.textAlign,
    textScaler: p.textScaler,
    locale: p.locale,
    strutStyle: p.strutStyle,
    textHeightBehavior: p.textHeightBehavior,
  )..layout(maxWidth: p.constraints.maxWidth);
  expect(
    p.size.height,
    moreOrLessEquals(whole.height, epsilon: 0.5),
    reason: '$why: every line laid out',
  );
  whole.dispose();
  final r = tester.getRect(text);
  expect(r.left, greaterThanOrEqualTo(0), reason: '$why: start');
  expect(r.right, lessThanOrEqualTo(320.5), reason: '$why: end');
  final status = statusTexts(s);
  expect(
    cutTexts(tester).where(status.contains),
    isEmpty,
    reason: '$why: no status line cut',
  );
  expect(tester.takeException(), isNull, reason: '$why: no overflow');
}

/// The line under the field [field] that says [words]: its own error.
Finder fieldError(String field, String words) =>
    find.descendant(of: byKey(field), matching: find.text(words));

Screen screenNamed(String name) => screens.firstWhere((s) => s.name == name);

/// Opens [screen]; the summary through the Today page's own vertical list
/// (at 2x its first scrollable is a sideways row, which `tapOn` drags).
Future<void> open(WidgetTester tester, Screen screen, Rig rig) async {
  if (screen.name != 'summary') return screen.open(tester, rig);
  await tester.scrollUntilVisible(
    byKey('tool-summary'),
    200,
    scrollable: find
        .descendant(
          of: byKey('screen-today'),
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        )
        .first,
  );
  await tapKey(tester, 'tool-summary');
}

void main() {
  const langs = [
    (LanguageChoice.en, AppLang.en),
    (LanguageChoice.tr, AppLang.tr),
  ];
  const scales = [1.0, 2.0];
  String x(double scale) => '${scale.toStringAsFixed(0)}×';

  // The store's refusal on every screen of U054.
  for (final screen in screens) {
    for (final (choice, lang) in langs) {
      for (final scale in scales) {
        testWidgets('${screen.name} ${lang.name} 320x640 ${x(scale)}: the '
            'store\'s refusal is laid out whole', (tester) async {
          final rig = await startRig(tester, choice, textScale: scale);
          await open(tester, screen, rig);
          await screen.fill?.call(tester);
          screen.refuse(rig);
          await screen.press(tester, rig);
          await settle(tester);
          await tester.ensureVisible(byKey(screen.error));
          await tester.pump();
          expectWhole(
            tester,
            byKey(screen.error),
            screen.words(S(lang)),
            screen.name,
            S(lang),
          );
          await tester.pumpWidget(const SizedBox());
        });
      }
    }
  }

  // The weight card and a correction: the line of their own under a field.
  final fields = [
    (screenNamed('weight'), 'weight-input'),
    (screenNamed('timeline correction'), 'correct-input'),
  ];
  for (final (screen, field) in fields) {
    for (final (choice, lang) in langs) {
      final s = S(lang);
      for (final scale in scales) {
        testWidgets('${screen.name} ${lang.name} 320x640 ${x(scale)}: "Still '
            'saving", "Saving stopped", "may or may not be saved" and '
            '"Nothing was written" are laid out whole', (tester) async {
          final sink = HangingSink();
          final rig = await startOn(
            tester,
            choice,
            scale,
            LogRepository(
              sink: sink,
              durability: StorageDurability.localFile,
              location: 'test',
            ),
          );
          await screen.open(tester, rig);
          await screen.fill?.call(tester);
          final hang = sink.gate = Completer<void>();
          await screen.press(tester, rig);

          await tester.pump(const Duration(milliseconds: 2100));
          expect(byKey('save-status-slow'), findsOneWidget);
          expectWhole(
            tester,
            byKey('save-status-text'),
            s.saveSlow,
            'still saving',
            s,
          );
          await tester.pump(storageGiveUpAfter);
          await tester.pump();
          expect(byKey('save-status-stopped'), findsOneWidget);
          expectWhole(
            tester,
            byKey('save-status-text'),
            s.saveStopped(storageGiveUpAfter.inSeconds),
            'saving stopped',
            s,
          );
          await tester.ensureVisible(byKey(screen.error));
          await tester.pump();
          expectWhole(
            tester,
            byKey(screen.error),
            s.inputError('STORAGE_NOT_RESPONDING'),
            'the unknown outcome',
            s,
          );

          await screen.press(tester, rig);
          await tester.pump();
          await tester.ensureVisible(byKey(screen.error));
          await tester.pump();
          expectWhole(
            tester,
            byKey(screen.error),
            s.inputError('STORAGE_STOPPED'),
            'refused at once',
            s,
          );

          sink.gate = null;
          hang.complete();
          await tester.pump();
          await tester.pumpWidget(const SizedBox());
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
        });

        testWidgets('${screen.name} ${lang.name} 320x640 ${x(scale)}: '
            'refused because Human OS was locked, laid out whole', (
          tester,
        ) async {
          final repo = LogRepository(
            sink: MemoryLogSink(),
            durability: StorageDurability.localFile,
            location: 'test',
          );
          final rig = await startOn(tester, choice, scale, repo);
          await screen.open(tester, rig);
          await screen.fill?.call(tester);
          repo.lock('VAULT_LOCKED');
          await screen.press(tester, rig);
          await settle(tester);
          await tester.ensureVisible(byKey(screen.error));
          await tester.pump();
          expectWhole(
            tester,
            byKey(screen.error),
            s.inputError('VAULT_LOCKED'),
            'locked',
            s,
          );
          await tester.pumpWidget(const SizedBox());
        });

        testWidgets('${screen.name} ${lang.name} 320x640 ${x(scale)}: a '
            'record rule\'s refusal in the field\'s error line is laid out '
            'whole', (tester) async {
          final repo = RuleRefusingRepo(MemoryLogSink());
          final rig = await startOn(tester, choice, scale, repo);
          await screen.open(tester, rig);
          await screen.fill?.call(tester);
          repo.refuse = true;
          await screen.press(tester, rig);
          await settle(tester);
          final words = s.inputError('VALUE_NOT_FINITE');
          final line = fieldError(field, words);
          await tester.ensureVisible(line);
          await tester.pump();
          expectWhole(tester, line, words, 'record rule', s);
          await tester.pumpWidget(const SizedBox());
        });
      }
    }
  }

  // The measurement sheet: a typed value refused with "Nothing was saved",
  // in the field's own error line.
  final typed = [('0', 'NOT_POSITIVE'), ('101', 'OUT_OF_DEFINITION')];
  for (final (value, code) in typed) {
    for (final (choice, lang) in langs) {
      for (final scale in scales) {
        testWidgets('measurement ${lang.name} 320x640 ${x(scale)}: $code '
            '("Nothing was saved") under the field is laid out whole', (
          tester,
        ) async {
          final rig = await startRig(tester, choice, textScale: scale);
          await tapOn(
            tester,
            'screen-today',
            'measure-tile-${RecordKind.oxygenSaturation.code}',
          );
          await type(tester, 'measure-value', value);
          await pressSave(tester, 'measure-save');
          await settle(tester);
          final words = S(lang).inputError(code);
          final line = fieldError('measure-value', words);
          await tester.ensureVisible(line);
          await tester.pump();
          expectWhole(tester, line, words, code, S(lang));
          expect(await rig.repo.records(rig.services.self.id), hasLength(1));
          await tester.pumpWidget(const SizedBox());
        });
      }
    }
  }
}
