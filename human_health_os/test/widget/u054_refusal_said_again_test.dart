// U054: every other line about a save that did not land behaves as U053
// made the sheets' lines behave. Sleep, Preventive, Documents, the
// measurement sheet, the weight card, and (found by searching for the
// same words) the Labs sheet, a Timeline correction, a Timeline "Entered in
// error" and the summary's Save: a refused Save brings the line into view,
// and the same refusal pressed again is said again, exactly once per press
// (the first by its live region, a repeat by an announcement where the
// platform takes them, else by a fresh live region); a save that lands
// says no refusal. Before, an identical repeat was silent (except on the
// measurement sheet with a save that takes frames), the weight card's and
// a correction's refusal was a field error, no live region where the
// platform takes announcements, the line under "Entered in error" was no
// live region at all, and nothing brought a line back into view.
//
// What a screen reader is handed is modelled by `Ear` (`said_again.dart`,
// U053): live-region nodes that are new or whose label changed, after every
// frame (16 ms frames, as a phone draws them), and the announcements sent.
// Real screen readers were not run. EN and TR at 320x640, 1× text; nine
// screens and the Timeline's "Delete", both platform paths, plus a save
// that takes frames on six of them; on a correction, a store refusal
// followed by an error about another field, and a disk that does not
// answer (72 cases). The weight card and a correction also carry the
// refusal as their field's semantic hint while it is shown (U054 review).
// Synthetic data only.
import 'dart:async' show Completer;
import 'dart:io' show FileSystemException;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/app_services.dart';
import 'package:human_health_os/src/application/heartbeat_service.dart'
    show MeasurementInput;
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/app/bootstrap.dart';
import 'package:human_health_os/src/app/human_os_app.dart';
import 'package:human_health_os/src/core/capabilities.dart';
import 'package:human_health_os/src/data/backup/data_files.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart'
    show StorageDurability;
import 'package:human_health_os/src/domain/records/health_record.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';
import 'package:human_health_os/src/navigation/destinations.dart';

import '../data/s003_hanging_write_test.dart' show HangingSink;
import 'f007_measurements_test.dart' show dev, settle;
import 'i001_import_screen_test.dart' show small;
import 'q016_full_store_test.dart'
    show QuotaSlots, browserRepo, expectInView, key, recordCount;
import 'said_again.dart';
import 'u052_screen_save_states_test.dart'
    show byKey, openArea, pressSave, tapKey, tapOn, type;

/// Where the summary page is written: refuses while [refuse] is set (a
/// full or read-only disk).
class RefusingFiles extends MemoryDataFiles {
  bool refuse = false;

  @override
  Future<String> save(DataFileKind kind, String fileName, String text) async {
    if (refuse) throw const FileSystemException('disk full (stand-in)');
    return super.save(kind, fileName, text);
  }

  /// How long a backup takes to be read (U056 review: a read slower than
  /// the closing dialog).
  Duration readDelay = Duration.zero;

  @override
  Future<String> read(SavedFile file) async {
    if (readDelay > Duration.zero) await Future<void>.delayed(readDelay);
    return super.read(file);
  }
}

/// One test's app: the browser store with a quota, the summary's files,
/// and the weight (and, when asked, a blood pressure) seeded before the
/// screen opens (their ids).
class Rig {
  Rig(
    this.slots,
    this.files,
    this.repo,
    this.services,
    this.weightId, {
    this.pressureId,
  });

  final QuotaSlots slots;
  final RefusingFiles files;
  final LogRepository repo;
  final AppServices services;
  final String weightId;
  final String? pressureId;
}

/// One screen: how to reach it, fill it in and press Save, the key of the
/// text of its refusal, the refusal's words, and how a refused or a landed
/// save is made.
class Screen {
  const Screen(
    this.name, {
    required this.open,
    required this.press,
    required this.error,
    required this.words,
    this.fill,
    this.refuseByFiles = false,
    this.repeatIsNewLine = false,
    this.clears = false,
    this.field,
    required this.landed,
  });

  final String name;

  /// The text field the refusal is about (the weight card, a correction):
  /// it carries the refusal as its semantic hint while it is shown.
  final String? field;
  final Future<void> Function(WidgetTester tester, Rig rig) open;
  final Future<void> Function(WidgetTester tester)? fill;
  final Future<void> Function(WidgetTester tester, Rig rig) press;
  final String error;
  final String Function(S s) words;

  /// The summary's Save writes a file, not a record.
  final bool refuseByFiles;

  /// The answer comes while a dialog hides the page from screen readers:
  /// the line is a new live region when it closes, on every platform.
  final bool repeatIsNewLine;

  /// The line goes while a save is in progress (only seen when the save
  /// takes frames).
  final bool clears;

  /// After a save that landed: what shows it (the sheet closed, "Saved").
  final Future<void> Function(WidgetTester tester, Rig rig, int before, S s)
  landed;

  void refuse(Rig rig) =>
      refuseByFiles ? rig.files.refuse = true : rig.slots.fill();

  void allow(Rig rig) =>
      refuseByFiles ? rig.files.refuse = false : rig.slots.quota = null;
}

/// The app on the browser store at 320x640 at [textScale] (1× unless
/// given), with one weight recorded (and a blood pressure, [pressure]);
/// [slow]: each write answers [SlowSink.delay] later, so a save takes
/// frames, as a vault's does; [sink]: this store instead (a disk that
/// does not answer).
Future<Rig> startRig(
  WidgetTester tester,
  LanguageChoice language, {
  bool slow = false,
  double textScale = 1,
  bool pressure = false,
  LogSink? sink,
}) async {
  small(tester);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final slots = QuotaSlots();
  final files = RefusingFiles();
  final repo = sink != null
      ? LogRepository(
          sink: sink,
          durability: StorageDurability.localFile,
          location: 'test',
        )
      : slow
      ? LogRepository(
          sink: SlowSink(slots),
          durability: StorageDurability.browserStorage,
          location: 'browser storage ($key)',
        )
      : browserRepo(slots);
  final (services, weight, bp) = (await tester.runAsync(() async {
    final report = await repo.open();
    final services = await servicesFor(
      dev,
      HostPlatform.linux,
      repo,
      report: report,
      files: files,
    );
    final w = await services.heartbeat.recordWeightKg(
      profileId: services.self.id,
      input: '72.4',
    );
    final bp = pressure
        ? await services.heartbeat.recordMeasurement(
            profileId: services.self.id,
            kind: RecordKind.bloodPressure,
            input: const MeasurementInput(systolic: '121', diastolic: '79'),
          )
        : null;
    return (services, w, bp);
  }))!;
  final c = AppearanceController(
    MemoryAppearanceStore(),
    AppearanceSettings(language: language),
  );
  await tester.pumpWidget(HumanOsApp(services: services, appearance: c));
  await settle(tester);
  return Rig(slots, files, repo, services, weight.id, pressureId: bp?.id);
}

Future<void> pressKey(WidgetTester tester, Rig rig, String key) =>
    pressSave(tester, key);

/// A sheet that closes when its save lands: one more record, no line.
Future<void> Function(WidgetTester, Rig, int, S) closes(String save) =>
    (tester, rig, before, s) async {
      expect(byKey(save), findsNothing, reason: 'saved, closed');
      expect(await recordCount(rig.repo), before + 1);
    };

Future<void> openTimelineEntry(WidgetTester tester, Rig rig) async {
  await openArea(tester, DestinationId.timeline);
  await tapOn(tester, 'screen-timeline', 'timeline-entry-${rig.weightId}');
}

/// "Entered in error" or "Delete" on the Timeline: confirmed in a dialog,
/// answered on the line under the buttons; one that lands closes the entry
/// with one more record (the marker).
Screen timelineChange(String name, AmendReason reason) => Screen(
  name,
  open: openTimelineEntry,
  press: (t, rig) async {
    final action = reason == AmendReason.deleted ? 'delete' : 'error';
    await tapKey(t, 'action-$action-${rig.weightId}');
    await t.tap(byKey('confirm-${reason.code}'));
    // The answer arrives a few microtasks later; then its frame.
    await t.pump();
    await t.pump();
  },
  error: 'timeline-error',
  words: (s) => s.inputError('VAULT_WRITE_FAILED'),
  clears: true,
  repeatIsNewLine: true,
  landed: (t, rig, before, s) async {
    expect(byKey('timeline-detail'), findsNothing, reason: 'closed');
    expect(await recordCount(rig.repo), before + 1);
  },
);

final screens = [
  Screen(
    'sleep',
    open: (t, _) => tapOn(t, 'screen-today', 'sleep-add'),
    fill: (t) async {
      await type(t, 'sleep-bed', '2026-11-01 23:10');
      await type(t, 'sleep-woke', '2026-11-02 07:00');
    },
    press: (t, rig) => pressKey(t, rig, 'sleep-save'),
    error: 'sleep-error',
    words: (s) => s.sleepSaveFailed,
    landed: closes('sleep-save'),
  ),
  Screen(
    'preventive',
    open: (t, _) async {
      await openArea(t, DestinationId.preventive);
      await tapOn(t, 'screen-preventive', 'prev-add');
    },
    fill: (t) => type(t, 'prev-name', 'Flu vaccine'),
    press: (t, rig) => pressKey(t, rig, 'prev-save'),
    error: 'prev-error',
    words: (s) => s.saveFailed,
    landed: closes('prev-save'),
  ),
  Screen(
    'documents',
    open: (t, _) async {
      await openArea(t, DestinationId.documents);
      await tapOn(t, 'screen-documents', 'doc-add');
    },
    fill: (t) => type(t, 'doc-title', 'Letter from the clinic'),
    press: (t, rig) => pressKey(t, rig, 'doc-save'),
    error: 'doc-error',
    words: (s) => s.saveFailed,
    landed: closes('doc-save'),
  ),
  Screen(
    'measurement',
    open: (t, _) => tapOn(
      t,
      'screen-today',
      'measure-tile-${RecordKind.bloodPressure.code}',
    ),
    fill: (t) async {
      await type(t, 'measure-systolic', '118');
      await type(t, 'measure-diastolic', '76');
    },
    press: (t, rig) => pressKey(t, rig, 'measure-save'),
    error: 'measure-error',
    words: (s) => s.inputError('VAULT_WRITE_FAILED'),
    clears: true,
    landed: closes('measure-save'),
  ),
  Screen(
    'weight',
    open: (t, _) async {
      await t.scrollUntilVisible(
        byKey('weight-input'),
        100,
        scrollable: find
            .descendant(
              of: byKey('screen-today'),
              matching: find.byType(Scrollable),
            )
            .first,
      );
    },
    fill: (t) => type(t, 'weight-input', '71.8'),
    press: (t, rig) => pressKey(t, rig, 'weight-save'),
    error: 'weight-error',
    words: (s) => s.inputError('VAULT_WRITE_FAILED'),
    clears: true,
    field: 'weight-input',
    landed: (t, rig, before, s) async {
      expect(byKey('weight-saved'), findsOneWidget, reason: 'says "Saved"');
      expect(await recordCount(rig.repo), before + 1);
    },
  ),
  Screen(
    'labs',
    open: (t, _) async {
      await openArea(t, DestinationId.labs);
      await tapOn(t, 'screen-labs', 'lab-add');
    },
    fill: (t) async {
      await type(t, 'lab-analyte', 'HbA1c');
      await type(t, 'lab-value', '5,4');
      await type(t, 'lab-unit', '%');
    },
    press: (t, rig) => pressKey(t, rig, 'lab-save'),
    error: 'lab-error',
    words: (s) => s.inputError('VAULT_WRITE_FAILED'),
    clears: true,
    landed: closes('lab-save'),
  ),
  Screen(
    'timeline correction',
    open: (t, rig) async {
      await openTimelineEntry(t, rig);
      await tapKey(t, 'action-correct-${rig.weightId}');
    },
    fill: (t) => type(t, 'correct-input', '71.9'),
    press: (t, rig) => pressKey(t, rig, 'correct-save'),
    error: 'correct-error',
    words: (s) => s.inputError('VAULT_WRITE_FAILED'),
    field: 'correct-input',
    landed: closes('correct-save'),
  ),
  timelineChange('timeline entered in error', AmendReason.enteredInError),
  timelineChange('timeline delete', AmendReason.deleted),
  Screen(
    'summary',
    open: (t, _) => tapOn(t, 'screen-today', 'tool-summary'),
    press: (t, rig) => pressKey(t, rig, 'summary-save'),
    error: 'summary-message',
    words: (s) => s.inputError('SAVE_FAILED'),
    refuseByFiles: true,
    landed: (t, rig, before, s) async {
      final page = rig.files.files.keys.where((k) => k.endsWith('.html'));
      expect(page, hasLength(1), reason: 'the page was written');
      expect(
        t.widget<Text>(byKey('summary-message')).data,
        s.savedTo('memory:${page.single}'),
      );
    },
  ),
];

/// One frame at 60 Hz: the line is checked after each, as a screen reader
/// is handed each frame's semantics (two long jumps would hide a line
/// that is rebuilt as a new node half way through a fade).
const frame = Duration(milliseconds: 16);

/// Long enough for a field's error to fade in (Flutter's own error line
/// has no semantics while it is fully transparent), for a dialog to close
/// and for the view to move to the line: about 600 ms.
const answerFrames = 38;

/// The answer and the frames after it (a save that takes frames answers
/// within the first ones), one 16 ms frame at a time.
Future<void> answered(WidgetTester tester) async {
  for (var i = 0; i < answerFrames; i++) {
    await tester.pump(frame);
  }
}

/// Scrolls the view around [line] back to its start, as a person who
/// scrolled up to check the form would, so the next answer must bring the
/// line into view again.
Future<void> scrollToStart(WidgetTester tester, Finder line) async {
  final view = find.ancestor(of: line, matching: find.byType(Scrollable));
  tester.state<ScrollableState>(view.first).position.jumpTo(0);
  await tester.pump();
}

/// One screen, refused twice with the same words, then saved.
Future<void> refusedTwiceThenSaved(
  WidgetTester tester,
  Screen screen,
  LanguageChoice choice,
  S s, {
  required bool viaAnnounce,
  bool slow = false,
}) async {
  final refusal = screen.words(s);
  final semantics = tester.ensureSemantics();
  announcing(tester, viaAnnounce);
  final rig = await startRig(tester, choice, slow: slow);
  await screen.open(tester, rig);
  await screen.fill?.call(tester);
  final before = await recordCount(rig.repo);
  screen.refuse(rig);
  final ear = Ear(tester);
  final line = byKey(screen.error);

  await screen.press(tester, rig);
  await answered(tester);
  expect(tester.widget<Text>(line).data, refusal);
  expectInView(tester, line, '${screen.name}: the first refusal');
  expectSaidOnce(
    ear.said(),
    refusal,
    viaAnnounce: false,
    why: '${screen.name}: first refusal, by its live region',
  );
  if (screen.field case final field?) {
    expectHint(tester, field, refusal, '${screen.name}: on the field');
  }

  await scrollToStart(tester, line);
  expectNotSaid(ear.said(), refusal, '${screen.name}: scrolling says nothing');
  await screen.press(tester, rig);
  await answered(tester);
  expect(tester.widget<Text>(line).data, refusal);
  expectInView(tester, line, '${screen.name}: the same refusal again');
  expectSaidOnce(
    ear.said(),
    refusal,
    // A line cleared while the save takes frames comes back as a new live
    // region; so does one hidden behind a dialog.
    viaAnnounce:
        viaAnnounce && !screen.repeatIsNewLine && !(slow && screen.clears),
    why: '${screen.name}: the same refusal again',
  );
  await tester.pump(const Duration(seconds: 2));
  expectNotSaid(ear.said(), refusal, '${screen.name}: said only once');
  expect(await recordCount(rig.repo), before, reason: 'never shown saved');

  screen.allow(rig);
  await screen.press(tester, rig);
  await settle(tester);
  expect(find.text(refusal), findsNothing, reason: '${screen.name}: saved');
  await screen.landed(tester, rig, before, s);
  expectNotSaid(ear.said(), refusal, '${screen.name}: after saving');
  if (screen.field case final field? when byKey(field).evaluate().isNotEmpty) {
    expectHint(tester, field, null, '${screen.name}: saved, no hint');
  }
  await tester.pumpWidget(const SizedBox());
  semantics.dispose();
}

/// The text field [field]'s semantic hint (what a screen reader says with
/// the field when it takes focus) holds [words]; null: it holds no hint.
void expectHint(WidgetTester tester, String field, String? words, String why) {
  final hint = tester.getSemantics(byKey(field)).getSemanticsData().hint;
  if (words == null) {
    expect(hint, isEmpty, reason: why);
  } else {
    expect(hint, contains(words), reason: why);
  }
}

void main() {
  const langs = [
    (LanguageChoice.en, AppLang.en),
    (LanguageChoice.tr, AppLang.tr),
  ];
  // Android takes no announcements (a fresh live region); iOS and web do.
  const modes = [(false, 'fresh live region'), (true, 'announcement')];

  for (final screen in screens) {
    for (final (choice, lang) in langs) {
      for (final (viaAnnounce, how) in modes) {
        testWidgets(
          '${screen.name} ${lang.name} ($how): a refused save is in view and '
          'said; the same refusal again is said once more; a save that lands '
          'says no refusal',
          (tester) => refusedTwiceThenSaved(
            tester,
            screen,
            choice,
            S(lang),
            viaAnnounce: viaAnnounce,
          ),
        );
      }
    }
  }

  // A save that takes frames, as a vault's does. The weight card, the
  // measurement and Labs sheets and the Timeline's change clear their line
  // while saving: each refusal is a new line, read out once by its live
  // region, never announced as well. A Timeline correction keeps its line:
  // the repeat is said again as on the other screens.
  for (final name in [
    'weight',
    'measurement',
    'labs',
    'timeline correction',
    'timeline entered in error',
    'timeline delete',
  ]) {
    final screen = screens.firstWhere((s) => s.name == name);
    for (final (choice, lang) in langs) {
      for (final (viaAnnounce, how) in modes) {
        testWidgets(
          '$name ${lang.name} ($how, a save that takes frames): each refusal '
          'is said once; a save that lands says no refusal',
          (tester) => refusedTwiceThenSaved(
            tester,
            screen,
            choice,
            S(lang),
            viaAnnounce: viaAnnounce,
            slow: true,
          ),
        );
      }
    }
  }

  for (final (choice, lang) in langs) {
    for (final (viaAnnounce, how) in modes) {
      testWidgets(
        'timeline correction ${lang.name} ($how): a store refusal, then an '
        'error about what was typed in another field: the refusal is not '
        'said again',
        (tester) =>
            refusalThenTypingError(tester, choice, S(lang), viaAnnounce),
      );
      testWidgets(
        'timeline correction ${lang.name} ($how): a disk that does not '
        'answer: "may or may not be saved" in view and said once; the next '
        'answer said once, the first not again',
        (tester) =>
            notRespondingThenStopped(tester, choice, S(lang), viaAnnounce),
      );
    }
  }
}

/// A blood-pressure correction refused by the full store (said under
/// "Systolic"), then a "When" that is not a time: the new error is about
/// that field; the refusal goes without being heard again (Flutter's own
/// error faded out over the helper text was a new live region with it).
Future<void> refusalThenTypingError(
  WidgetTester tester,
  LanguageChoice choice,
  S s,
  bool viaAnnounce,
) async {
  final refusal = s.inputError('VAULT_WRITE_FAILED');
  final semantics = tester.ensureSemantics();
  announcing(tester, viaAnnounce);
  final rig = await startRig(tester, choice, pressure: true);
  await openArea(tester, DestinationId.timeline);
  await tapOn(tester, 'screen-timeline', 'timeline-entry-${rig.pressureId}');
  await tapKey(tester, 'action-correct-${rig.pressureId}');
  await type(tester, 'correct-input-systolic', '118');
  rig.slots.fill();
  final ear = Ear(tester);

  await pressSave(tester, 'correct-save');
  await answered(tester);
  expect(tester.widget<Text>(byKey('correct-error')).data, refusal);
  expectSaidOnce(ear.said(), refusal, viaAnnounce: false, why: 'refused');
  expectHint(tester, 'correct-input-systolic', refusal, 'on the field');

  await type(tester, 'correct-input-when', 'not a time');
  await pressSave(tester, 'correct-save');
  await answered(tester);
  final field = tester.widget<TextField>(byKey('correct-input-when'));
  expect(field.decoration?.errorText, isNotNull, reason: 'about "When"');
  expect(byKey('correct-error'), findsNothing, reason: 'the refusal went');
  expectNotSaid(ear.said(), refusal, 'the refusal, as it went');
  expectHint(tester, 'correct-input-systolic', null, 'no longer on it');
  await tester.pump(const Duration(seconds: 2));
  expectNotSaid(ear.said(), refusal, 'the refusal, later');
  await tester.pumpWidget(const SizedBox());
  semantics.dispose();
}

/// A correction whose disk write never returns: after
/// [storageGiveUpAfter] the outcome is unknown ("may or may not be
/// saved"), in view and said once; the next press is refused at once
/// ("nothing was written"), said once, and the first is not said again.
Future<void> notRespondingThenStopped(
  WidgetTester tester,
  LanguageChoice choice,
  S s,
  bool viaAnnounce,
) async {
  final unknown = s.inputError('STORAGE_NOT_RESPONDING');
  final stopped = s.inputError('STORAGE_STOPPED');
  final semantics = tester.ensureSemantics();
  announcing(tester, viaAnnounce);
  final sink = HangingSink();
  final rig = await startRig(tester, choice, sink: sink);
  await openTimelineEntry(tester, rig);
  await tapKey(tester, 'action-correct-${rig.weightId}');
  await type(tester, 'correct-input', '71.9');
  final before = await recordCount(rig.repo);
  final hang = sink.gate = Completer<void>();
  final ear = Ear(tester);
  final line = byKey('correct-error');

  await pressSave(tester, 'correct-save');
  await tester.pump(const Duration(milliseconds: 2100));
  expect(line, findsNothing, reason: 'still waiting');
  await tester.pump(storageGiveUpAfter);
  await answered(tester);
  expect(tester.widget<Text>(line).data, unknown);
  expectInView(tester, line, 'the unknown outcome');
  expectSaidOnce(ear.said(), unknown, viaAnnounce: false, why: 'unknown');
  expectHint(tester, 'correct-input', unknown, 'on the field');

  await scrollToStart(tester, line);
  await pressSave(tester, 'correct-save');
  await answered(tester);
  expect(tester.widget<Text>(line).data, stopped);
  expectInView(tester, line, 'refused at once');
  final heard = ear.said();
  expectSaidOnce(heard, stopped, viaAnnounce: false, why: 'new words');
  expectNotSaid(heard, unknown, 'the unknown outcome, again');
  await tester.pump(const Duration(seconds: 2));
  expectNotSaid(ear.said(), unknown, 'the unknown outcome, later');
  expect(await recordCount(rig.repo), before, reason: 'never shown saved');

  sink.gate = null;
  hang.complete();
  await tester.pump();
  await tester.pumpWidget(const SizedBox());
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  semantics.dispose();
}
