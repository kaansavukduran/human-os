// U055: no line that says a save did not land, or may not have landed, is
// cut. U054 found the weight card's refusal cut after three lines with an
// ellipsis at 320 dp and 2× text, hiding "Nothing was written"
// (`FieldRefusal`'s `maxLines`); a field's own error line (`errorMaxLines`)
// is cut the same way. Each line below is laid out whole at 320x640, EN and
// TR, 1× and 2× text: no ellipsis (`didExceedMaxLines` false), as tall as
// the whole text at its width, within the screen's width, its first and its
// last line each scrolled into the visible part of the screen, no other
// status line on screen cut and nothing overflowing.
//
// The store's refusal on all ten screens of U054; on the weight card and a
// Timeline correction also the unknown outcome ("may or may not be saved"),
// the refusal after it (`STORAGE_STOPPED`), the "Still saving" and "Saving
// stopped" banners, a save refused because Human OS was locked, and a
// record rule's refusal ("Not saved … Nothing was written") in the field's
// own error line; on the measurement sheet a typed value refused with
// "Nothing was saved" in the field's error line.
//
// U055 review, at 2× in EN and TR: every other sheet's field error (Sleep
// TIME_FORMAT and EMPTY, Activity, Nutrition and a Medications dose
// TIME_FORMAT, Conditions, Preventive and Documents EMPTY), which were cut
// after 4 lines and now take the theme's `errorMaxLines`; TIME_AMBIGUOUS
// (the longest, which needs a clock change this host's UTC zone has not)
// under a field in the app's theme; the vault's "Start a new vault?" and
// the Medications "Stop" dialogs; and a refused pause of a Medications
// plan (`STORAGE_NOT_RESPONDING`, then `STORAGE_STOPPED`), now a line under
// the plan's actions instead of a snack bar. Synthetic data only.
import 'dart:async' show Completer, unawaited;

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
import 'package:human_health_os/src/presentation/theme/human_os_theme.dart';
import 'package:human_health_os/src/presentation/widgets/sheet_parts.dart'
    show wholeErrorLines;

import '../data/s003_hanging_write_test.dart' show HangingSink;
import 'f006_vault_gate_test.dart' as gate;
import 'f007_measurements_test.dart' show dev, settle;
import 'i001_import_screen_test.dart' show cutTexts, small;
import 'q016_full_store_test.dart' show QuotaSlots;
import 'u052_review_medications_test.dart' show seed, tapPrefix;
import 'u052_screen_save_states_test.dart'
    show byKey, pressSave, sheets, start, tapKey, tapOn, type;
import 'u051_word_floor_test.dart' show asWritten, findWritten;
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
    'TIME_FORMAT',
    'TIME_AMBIGUOUS',
  ])
    s.inputError(code),
  s.saveSlow,
  s.saveStopped(storageGiveUpAfter.inSeconds),
  s.saveFailed,
  s.sleepSaveFailed,
];

/// The part of the screen in which [text] can be seen: the screen
/// (320x640) cut down to every vertical [Scrollable] around it.
Rect seenIn(WidgetTester tester, Finder text) {
  var seen = Offset.zero & const Size(320, 640);
  final views = find.ancestor(
    of: text,
    matching: find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    ),
  );
  for (final e in views.evaluate()) {
    final box = e.renderObject! as RenderBox;
    seen = seen.intersect(box.localToGlobal(Offset.zero) & box.size);
  }
  return seen;
}

/// [text] (a [Text], or a widget holding one) says [words], laid out whole:
/// not cut after a line limit, as tall as all of its lines at its width,
/// within the screen's width, and its first line and then its last line
/// each scrolled into the part of the screen where it can be seen; no
/// other status line on screen cut, nothing overflowing.
Future<void> expectWhole(
  WidgetTester tester,
  Finder text,
  String words,
  String why,
  S s,
) async {
  expect(text, findsOneWidget, reason: '$why: shown');
  final p = tester.renderObject<RenderParagraph>(
    find.descendant(of: text, matching: find.byType(RichText)).first,
  );
  // As written: a dialog's texts keep words whole (Q017) and may break a
  // word wider than the line between syllables, with a hyphen (U051).
  expect(asWritten(p.text.toPlainText()), words, reason: why);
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
  // The first line, then the last, brought into view as a person scrolls.
  for (final alignment in const [0.0, 1.0]) {
    unawaited(
      Scrollable.ensureVisible(tester.element(text), alignment: alignment),
    );
    await tester.pump();
    final r = tester.getRect(text);
    final seen = seenIn(tester, text);
    expect(r.left, greaterThanOrEqualTo(0), reason: '$why: start');
    expect(r.right, lessThanOrEqualTo(320.5), reason: '$why: end');
    if (alignment == 0) {
      expect(r.top, greaterThanOrEqualTo(seen.top - 0.5), reason: '$why: top');
      expect(r.top, lessThan(seen.bottom), reason: '$why: first line seen');
    } else {
      expect(
        r.bottom,
        lessThanOrEqualTo(seen.bottom + 0.5),
        reason: '$why: bottom',
      );
      expect(r.bottom, greaterThan(seen.top), reason: '$why: last line seen');
    }
  }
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
          await expectWhole(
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
          await expectWhole(
            tester,
            byKey('save-status-text'),
            s.saveSlow,
            'still saving',
            s,
          );
          await tester.pump(storageGiveUpAfter);
          await tester.pump();
          expect(byKey('save-status-stopped'), findsOneWidget);
          await expectWhole(
            tester,
            byKey('save-status-text'),
            s.saveStopped(storageGiveUpAfter.inSeconds),
            'saving stopped',
            s,
          );
          await tester.ensureVisible(byKey(screen.error));
          await tester.pump();
          await expectWhole(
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
          await expectWhole(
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
          await expectWhole(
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
          await expectWhole(tester, line, words, 'record rule', s);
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
          await expectWhole(tester, line, words, code, S(lang));
          expect(await rig.repo.records(rig.services.self.id), hasLength(1));
          await tester.pumpWidget(const SizedBox());
        });
      }
    }
  }

  // U055 review: every other sheet's own field error, which was cut after 4
  // lines (`errorMaxLines: 4`), at 2× in EN and TR: the theme now sets
  // `errorMaxLines` for every field.
  for (final c in fieldCases) {
    for (final (choice, lang) in langs) {
      testWidgets('${c.name} ${lang.name} 320x640 2×: ${c.code} under the '
          'field is laid out whole', (tester) async {
        final rig = await startRig(tester, choice, textScale: 2);
        await c.open(tester, rig);
        await c.fill(tester);
        await pressSave(tester, c.save);
        await settle(tester);
        final s = S(lang);
        final words = s.inputError(c.code);
        final line = fieldError(c.field, words);
        await expectWhole(tester, line, words, '${c.name} ${c.code}', s);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }

  // The longest field error, TIME_AMBIGUOUS, needs a clock that moves back
  // (this host's zone is UTC): under a field in the app's theme, at 2×.
  for (final (_, lang) in langs) {
    testWidgets('theme ${lang.name} 320x640 2×: TIME_AMBIGUOUS under a field '
        'is laid out whole', (tester) async {
      small(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final s = S(lang);
      final words = s.inputError('TIME_AMBIGUOUS');
      final theme = buildHumanOsTheme(Brightness.light);
      expect(theme.inputDecorationTheme.errorMaxLines, wholeErrorLines);
      expect(theme.inputDecorationTheme.filled, isTrue, reason: 'merged');
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TextField(
                  key: const ValueKey('when'),
                  decoration: InputDecoration(
                    labelText: 'When',
                    errorText: words,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await expectWhole(
        tester,
        fieldError('when', words),
        words,
        'TIME_AMBIGUOUS',
        s,
      );
    });
  }

  // The vault's "Start a new vault?" dialog: taller than the screen at 2×.
  for (final (_, lang) in langs) {
    testWidgets('vault ${lang.name} 320x640 2×: "Start a new vault?" is '
        'scrolled, not overflowing', (tester) async {
      final locale = lang == AppLang.tr ? const Locale('tr') : null;
      final disk = gate.Disk();
      await gate.launch(tester, disk, locale: locale);
      await gate.createThroughGate(tester);
      await gate.launch(tester, disk, locale: locale);
      await gate.tapKey(tester, 'gate-use-recovery');
      await gate.tapKey(tester, 'gate-lost-both');
      small(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await settle(tester);
      await tester.scrollUntilVisible(
        byKey('gate-start-new'),
        100,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first,
      );
      await tapKey(tester, 'gate-start-new');
      final s = S(lang);
      final dialog = find.byType(AlertDialog);
      expect(dialog, findsOneWidget);
      Finder inDialog(String t) =>
          find.descendant(of: dialog, matching: findWritten(t));
      await expectWhole(
        tester,
        inDialog(s.startNewTitle),
        s.startNewTitle,
        'title',
        s,
      );
      await expectWhole(
        tester,
        inDialog(s.startNewBody),
        s.startNewBody,
        'body',
        s,
      );
      await expectWhole(
        tester,
        inDialog(s.startNewVault),
        s.startNewVault,
        'confirm',
        s,
      );
      await expectWhole(tester, inDialog(s.cancel), s.cancel, 'cancel', s);
      await tester.pumpWidget(const SizedBox());
    });
  }

  // The Medications "Stop this plan?" dialog at 2×.
  for (final (choice, lang) in langs) {
    testWidgets('medications ${lang.name} 320x640 2×: "Stop this plan?" is '
        'laid out whole', (tester) async {
      await startRig(tester, choice, textScale: 2);
      await seed(tester, plan: true);
      await tapPrefix(tester, 'meds-stop-');
      final s = S(lang);
      final dialog = find.byType(AlertDialog);
      expect(dialog, findsOneWidget);
      Finder inDialog(String t) =>
          find.descendant(of: dialog, matching: findWritten(t));
      for (final t in [
        s.medsStopConfirmTitle,
        s.medsStopConfirmBody,
        s.medsStop,
        s.cancel,
      ]) {
        await expectWhole(tester, inDialog(t), t, t, s);
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  // A refused pause of a Medications plan: once the store did not answer
  // ("may or may not be saved"), then refused at once ("Saving stopped"),
  // each on the line under the plan's actions, at 2×.
  for (final (choice, lang) in langs) {
    testWidgets('medications ${lang.name} 320x640 2×: a refused pause is '
        'laid out whole under the plan', (tester) async {
      final sink = HangingSink();
      await start(tester, sink, language: choice, textScale: 2);
      await seed(tester, plan: true);
      final s = S(lang);
      final hang = sink.gate = Completer<void>();
      await pressPrefix(tester, 'meds-pause-');
      await tester.pump(const Duration(milliseconds: 2100));
      await tester.pump(storageGiveUpAfter);
      await tester.pump();
      await tester.pump();
      await expectWhole(
        tester,
        byKey('meds-state-error'),
        s.inputError('STORAGE_NOT_RESPONDING'),
        'the unknown outcome',
        s,
      );
      await pressPrefix(tester, 'meds-pause-');
      await tester.pump();
      await tester.pump();
      await expectWhole(
        tester,
        byKey('meds-state-error'),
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
  }
}

/// A field's own error on one sheet: how to reach the sheet and fill it so
/// that Save is refused with [code] under the field [field].
class FieldCase {
  const FieldCase(
    this.name,
    this.code,
    this.field,
    this.save, {
    required this.open,
    required this.fill,
  });

  final String name;
  final String code;
  final String field;
  final String save;
  final Future<void> Function(WidgetTester tester, Rig rig) open;
  final Future<void> Function(WidgetTester tester) fill;
}

Future<void> Function(WidgetTester, Rig) sheetNamed(String name) =>
    (t, _) => sheets.firstWhere((s) => s.name == name).open(t);

/// A time typed with a dot, not a colon: TIME_FORMAT, 10 or more lines at
/// 2× in the test font.
const badTime = '7.30';

final fieldCases = [
  FieldCase(
    'sleep',
    'TIME_FORMAT',
    'sleep-bed',
    'sleep-save',
    open: screenNamed('sleep').open,
    fill: (t) => type(t, 'sleep-bed', badTime),
  ),
  FieldCase(
    'sleep',
    'EMPTY',
    'sleep-bed',
    'sleep-save',
    open: screenNamed('sleep').open,
    fill: (t) async {},
  ),
  FieldCase(
    'activity',
    'TIME_FORMAT',
    'act-when',
    'act-save',
    open: sheetNamed('activity'),
    fill: (t) async {
      await type(t, 'act-what', 'Walk');
      await type(t, 'act-when', badTime);
    },
  ),
  FieldCase(
    'nutrition',
    'TIME_FORMAT',
    'food-when',
    'food-save',
    open: sheetNamed('nutrition'),
    fill: (t) async {
      await type(t, 'food-what', 'Lentil soup');
      await type(t, 'food-when', badTime);
    },
  ),
  FieldCase(
    'medications dose',
    'TIME_FORMAT',
    'meds-when',
    'meds-dose-save',
    open: (t, _) async {
      await seed(t);
      await tapPrefix(t, 'meds-dose-');
    },
    fill: (t) => type(t, 'meds-when', badTime),
  ),
  FieldCase(
    'conditions',
    'EMPTY',
    'cond-name',
    'cond-save',
    open: sheetNamed('conditions'),
    fill: (t) => tapKey(t, 'cond-nature-symptom'),
  ),
  FieldCase(
    'preventive',
    'EMPTY',
    'prev-name',
    'prev-save',
    open: screenNamed('preventive').open,
    fill: (t) async {},
  ),
  FieldCase(
    'documents',
    'EMPTY',
    'doc-title',
    'doc-save',
    open: screenNamed('documents').open,
    fill: (t) async {},
  ),
];

/// Scrolls the Medications page to the first widget whose key starts with
/// [prefix] and presses it, without waiting for the store to answer.
Future<void> pressPrefix(WidgetTester tester, String prefix) async {
  final f = find.byWidgetPredicate(
    (w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith(prefix),
  );
  await tester.scrollUntilVisible(
    f,
    100,
    scrollable: find
        .descendant(
          of: byKey('screen-medications'),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pump();
  tester.widget<ButtonStyleButton>(f).onPressed!();
  await tester.pump();
  await tester.pump();
}
