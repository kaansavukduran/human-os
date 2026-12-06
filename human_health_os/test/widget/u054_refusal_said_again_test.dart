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
// frame, and the announcements sent. Real screen readers were not run. EN
// and TR at 320x640, 1× text; nine screens, both platform paths, plus a
// save that takes frames on five of them (56 cases). Synthetic data only.
import 'dart:io' show FileSystemException;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/app_services.dart';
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
}

/// One test's app: the browser store with a quota, the summary's files,
/// and the weight seeded before the screen opens (its id).
class Rig {
  Rig(this.slots, this.files, this.repo, this.services, this.weightId);

  final QuotaSlots slots;
  final RefusingFiles files;
  final LogRepository repo;
  final AppServices services;
  final String weightId;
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
    required this.landed,
  });

  final String name;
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

/// The app on the browser store at 320x640 1×, with one weight recorded;
/// [slow]: each write answers [SlowSink.delay] later, so a save takes
/// frames, as a vault's does.
Future<Rig> startRig(
  WidgetTester tester,
  LanguageChoice language, {
  bool slow = false,
}) async {
  small(tester);
  tester.platformDispatcher.textScaleFactorTestValue = 1;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final slots = QuotaSlots();
  final files = RefusingFiles();
  final repo = slow
      ? LogRepository(
          sink: SlowSink(slots),
          durability: StorageDurability.browserStorage,
          location: 'browser storage ($key)',
        )
      : browserRepo(slots);
  final (services, weight) = (await tester.runAsync(() async {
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
    return (services, w);
  }))!;
  final c = AppearanceController(
    MemoryAppearanceStore(),
    AppearanceSettings(language: language),
  );
  await tester.pumpWidget(HumanOsApp(services: services, appearance: c));
  await settle(tester);
  return Rig(slots, files, repo, services, weight.id);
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
    landed: closes('correct-save'),
  ),
  Screen(
    'timeline entered in error',
    open: openTimelineEntry,
    press: (t, rig) async {
      await tapKey(t, 'action-error-${rig.weightId}');
      await t.tap(byKey('confirm-${AmendReason.enteredInError.code}'));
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
  ),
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

/// Long enough for a field's error to fade in (Flutter's own error line
/// has no semantics while it is fully transparent) and for a dialog to
/// close.
const fadeIn = Duration(milliseconds: 300);

/// The answer and the frames after it (a save that takes frames answers
/// within the first): the line faded in, the view moved to it and laid
/// out.
Future<void> answered(WidgetTester tester) async {
  await tester.pump(fadeIn);
  await tester.pump(fadeIn);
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
  await tester.pumpWidget(const SizedBox());
  semantics.dispose();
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
}
