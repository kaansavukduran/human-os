// U056: the Medications plan's pause, stop and resume answer on a line
// under the plan's actions (U055 review, key `meds-state-error`) that now
// behaves as every other refusal line: brought into view, the first
// refusal and new words left to its live region alone, an identical
// repeat said again exactly once per press (an announcement where the
// platform takes them, else a fresh live region), and no refusal said
// after a change that lands. EN and TR at 320x640, 1× text; both platform
// paths; a store that refuses before the next frame (the browser store)
// and a save that takes several frames (a vault's), so the line is gone
// while the change is saved; a disk that does not answer, then refuses
// ("may or may not be saved", then "Saving stopped", then the same words
// again under the banner). Review: "Stop this plan?" and the Timeline's
// "Entered in error" cancelled after a refusal read nothing stale.
//
// What a screen reader is handed is modelled by `Ear` (`said_again.dart`):
// live-region nodes that are new or whose label changed, after every 16 ms
// frame, and the announcements sent. Real screen readers were not run.
// Synthetic data only.
import 'dart:async' show Completer;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/domain/records/health_record.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';
import 'package:human_health_os/src/navigation/destinations.dart';

import '../data/s003_hanging_write_test.dart' show HangingSink;
import 'f007_measurements_test.dart' show settle;
import 'q016_full_store_test.dart' show expectInView, recordCount;
import 'said_again.dart';
import 'u052_screen_save_states_test.dart' show byKey, openArea, tapKey;
import 'u054_refusal_said_again_test.dart'
    show Rig, answered, openTimelineEntry, startRig;

/// The line's text.
Finder lineText() =>
    find.descendant(of: byKey('meds-state-error'), matching: find.byType(Text));

/// One change of the plan: the button pressed (and, for stop, the
/// confirmation), and the plan's state before it.
class Change {
  const Change(this.name, this.button, this.to, {required this.from});

  final String name;
  final String button;
  final PlanState to;
  final PlanState from;
}

const changes = [
  Change('pause', 'meds-pause', PlanState.paused, from: PlanState.active),
  Change('stop', 'meds-stop', PlanState.stopped, from: PlanState.active),
  Change('resume', 'meds-resume', PlanState.active, from: PlanState.paused),
];

/// One item with a plan in [from], written before the page opens; its id.
Future<String> seedPlan(WidgetTester tester, Rig rig, PlanState from) async {
  final id = (await tester.runAsync(() async {
    final hb = rig.services.heartbeat;
    final me = rig.services.self.id;
    final item = await hb.addMedication(
      profileId: me,
      name: 'Vitamin D3',
      category: MedicationCategory.supplement,
    );
    await hb.planMedication(
      profileId: me,
      itemRootId: item.id,
      schedule: '1 capsule every morning',
    );
    if (from != PlanState.active) {
      await hb.setPlanState(profileId: me, itemRootId: item.id, state: from);
    }
    return item.id;
  }))!;
  await openArea(tester, DestinationId.medications);
  await settle(tester);
  return id;
}

/// Scrolls the page until [button] is built, then just far enough that it
/// is the last thing in view: the line that appears under it is below the
/// view, as on a phone where the plan's actions are at the bottom edge.
Future<void> buttonAtBottom(WidgetTester tester, String button) async {
  final page = find
      .descendant(
        of: byKey('screen-medications'),
        matching: find.byType(Scrollable),
      )
      .first;
  await tester.scrollUntilVisible(byKey(button), 100, scrollable: page);
  await tester.pump();
  // By the difference only: a jump far up would drop the card from the
  // lazy list, and its line would come back as a new node.
  final position = tester.state<ScrollableState>(page).position;
  final view = tester.getRect(page);
  final at = tester.getRect(byKey(button));
  position.jumpTo(position.pixels + at.bottom - view.bottom);
  await tester.pump();
}

/// Presses [change]'s button with it at the bottom edge of the view (the
/// line, not the button, must come into view), confirms a stop, and lets
/// the answer's frames run.
Future<void> press(WidgetTester tester, Change change, String id) async {
  final button = '${change.button}-$id';
  await buttonAtBottom(tester, button);
  final line = byKey('meds-state-error');
  if (line.evaluate().isNotEmpty) {
    final view = tester.getRect(
      find.ancestor(of: line, matching: find.byType(Scrollable)).first,
    );
    expect(
      tester.getRect(line).bottom,
      greaterThan(view.bottom + 1),
      reason: 'the line is below the view before the press',
    );
  }
  await tester.tap(byKey(button));
  await tester.pump();
  if (change.to == PlanState.stopped) {
    await settle(tester);
    await tester.tap(byKey('meds-stop-confirm'));
    await tester.pump();
  }
  await answered(tester);
}

/// The plan's state on the page: its change button is there.
void expectState(WidgetTester tester, String id, PlanState state, String why) {
  final there = state == PlanState.active ? 'meds-pause' : 'meds-resume';
  expect(byKey('$there-$id'), findsOneWidget, reason: why);
}

Future<void> refusedTwiceThenSaved(
  WidgetTester tester,
  Change change,
  LanguageChoice choice,
  S s, {
  required bool viaAnnounce,
  required bool slow,
}) async {
  final refusal = s.inputError('VAULT_WRITE_FAILED');
  final semantics = tester.ensureSemantics();
  announcing(tester, viaAnnounce);
  final rig = await startRig(tester, choice, slow: slow);
  final id = await seedPlan(tester, rig, change.from);
  final before = await recordCount(rig.repo);
  rig.slots.fill();
  final ear = Ear(tester);
  final line = byKey('meds-state-error');
  final why = '${change.name}${slow ? ' (frames)' : ''}';

  await press(tester, change, id);
  expect(tester.widget<Text>(lineText()).data, refusal, reason: why);
  expectInView(tester, line, '$why: the first refusal');
  expectInSemantics(tester, refusal, '$why: first');
  expectSaidOnce(
    ear.said(),
    refusal,
    viaAnnounce: false,
    why: '$why: first refusal, by its live region',
  );
  expectState(tester, id, change.from, '$why: unchanged');

  await buttonAtBottom(tester, '${change.button}-$id');
  expectNotSaid(ear.said(), refusal, '$why: scrolling says nothing');
  await press(tester, change, id);
  expect(tester.widget<Text>(lineText()).data, refusal, reason: why);
  expectInView(tester, line, '$why: the same refusal again');
  expectInSemantics(tester, refusal, '$why: again');
  expectSaidOnce(
    ear.said(),
    refusal,
    // Gone while the save takes frames, or hidden behind the closing "Stop
    // this plan?" dialog, it comes back as a new live region.
    viaAnnounce: viaAnnounce && !slow && change.to != PlanState.stopped,
    why: '$why: the same refusal again',
  );
  await tester.pump(const Duration(seconds: 2));
  expectNotSaid(ear.said(), refusal, '$why: said only once');
  expect(await recordCount(rig.repo), before, reason: 'never shown saved');

  rig.slots.quota = null;
  await press(tester, change, id);
  await settle(tester);
  expect(line, findsNothing, reason: '$why: saved, no line');
  expectState(tester, id, change.to, '$why: saved');
  expect(await recordCount(rig.repo), before + 1);
  await tester.pump(const Duration(seconds: 2));
  expectNotSaid(ear.said(), refusal, '$why: after saving');
  await tester.pumpWidget(const SizedBox());
  semantics.dispose();
}

/// A pause whose disk write never returns: after [storageGiveUpAfter] the
/// outcome is unknown, in view and said once; the next press is refused at
/// once ("Saving stopped"), new words, said once by the live region, and
/// the first is not said again.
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
  final id = await seedPlan(tester, rig, PlanState.active);
  final before = await recordCount(rig.repo);
  final hang = sink.gate = Completer<void>();
  final ear = Ear(tester);
  final line = byKey('meds-state-error');
  final pause = changes.first;

  await buttonAtBottom(tester, 'meds-pause-$id');
  await tester.tap(byKey('meds-pause-$id'));
  await tester.pump(const Duration(milliseconds: 2100));
  expect(line, findsNothing, reason: 'still waiting');
  await tester.pump(storageGiveUpAfter);
  await answered(tester);
  expect(tester.widget<Text>(lineText()).data, unknown);
  expectInView(tester, line, 'the unknown outcome');
  expectInSemantics(tester, unknown, 'the unknown outcome under the banner');
  expectSaidOnce(ear.said(), unknown, viaAnnounce: false, why: 'unknown');

  await press(tester, pause, id);
  expect(tester.widget<Text>(lineText()).data, stopped);
  expectInView(tester, line, 'refused at once');
  expectInSemantics(tester, stopped, 'refused at once');
  final heard = ear.said();
  expectSaidOnce(heard, stopped, viaAnnounce: false, why: 'new words');
  expectNotSaid(heard, unknown, 'the unknown outcome, again');

  // The same words again while "Saving stopped" is up (U056 review): the
  // banner shrank the page, the line is brought into view under an old
  // clip, and the repeat is heard exactly once (said again; not also as a
  // new node).
  await press(tester, pause, id);
  expect(tester.widget<Text>(lineText()).data, stopped);
  expectInView(tester, line, 'the same words under the banner');
  expectInSemantics(tester, stopped, 'the same words under the banner');
  final again = ear.said();
  expectSaidOnce(
    again,
    stopped,
    viaAnnounce: viaAnnounce,
    why: 'the same words again under the banner',
  );
  expectNotSaid(again, unknown, 'the unknown outcome, with the repeat');
  await tester.pump(const Duration(seconds: 2));
  final later = ear.said();
  expectNotSaid(later, unknown, 'the unknown outcome, later');
  expectNotSaid(later, stopped, 'the refusal, later');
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

/// A pause refused, then "Stop this plan?" cancelled (U056 review): the
/// old refusal goes before the dialog, so nothing is read out again when
/// the page comes back; the next refusal is a new line, said once.
Future<void> cancelledStop(
  WidgetTester tester,
  LanguageChoice choice,
  S s,
  bool viaAnnounce,
) async {
  final refusal = s.inputError('VAULT_WRITE_FAILED');
  final semantics = tester.ensureSemantics();
  announcing(tester, viaAnnounce);
  final rig = await startRig(tester, choice);
  final id = await seedPlan(tester, rig, PlanState.active);
  final before = await recordCount(rig.repo);
  rig.slots.fill();
  final ear = Ear(tester);
  final line = byKey('meds-state-error');
  final pause = changes.first;

  await press(tester, pause, id);
  expect(tester.widget<Text>(lineText()).data, refusal);
  expectSaidOnce(ear.said(), refusal, viaAnnounce: false, why: 'first');

  await buttonAtBottom(tester, 'meds-stop-$id');
  await tester.tap(byKey('meds-stop-$id'));
  await tester.pump();
  await settle(tester);
  await tester.tap(byKey('meds-stop-cancel'));
  await settle(tester);
  await tester.pump(const Duration(seconds: 2));
  expectNotSaid(ear.said(), refusal, 'cancelled stop: nothing stale');
  expect(line, findsNothing, reason: 'the old answer went before the dialog');
  expectState(tester, id, PlanState.active, 'cancelled: unchanged');

  await press(tester, pause, id);
  expect(tester.widget<Text>(lineText()).data, refusal);
  expectInView(tester, line, 'after the cancel');
  expectInSemantics(tester, refusal, 'after the cancel');
  expectSaidOnce(
    ear.said(),
    refusal,
    viaAnnounce: false,
    why: 'after the cancel: a new line, by its live region',
  );
  await tester.pump(const Duration(seconds: 2));
  expectNotSaid(ear.said(), refusal, 'after the cancel: said only once');
  expect(await recordCount(rig.repo), before, reason: 'never shown saved');
  await tester.pumpWidget(const SizedBox());
  semantics.dispose();
}

/// The same dialog pattern on the Timeline (U056 review): "Entered in
/// error" refused, then its dialog cancelled: nothing stale is read out;
/// refused again, said once by the new line.
Future<void> cancelledAmend(
  WidgetTester tester,
  LanguageChoice choice,
  S s,
  bool viaAnnounce,
) async {
  final refusal = s.inputError('VAULT_WRITE_FAILED');
  final semantics = tester.ensureSemantics();
  announcing(tester, viaAnnounce);
  final rig = await startRig(tester, choice);
  await openTimelineEntry(tester, rig);
  rig.slots.fill();
  final ear = Ear(tester);
  final action = 'action-error-${rig.weightId}';
  final confirm = 'confirm-${AmendReason.enteredInError.code}';
  Future<void> refused() async {
    await tapKey(tester, action);
    await tester.tap(byKey(confirm));
    await answered(tester);
    expect(tester.widget<Text>(byKey('timeline-error')).data, refusal);
  }

  await refused();
  expectSaidOnce(ear.said(), refusal, viaAnnounce: false, why: 'first');

  await tapKey(tester, action);
  await tester.tap(
    find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text(s.cancel),
    ),
  );
  await settle(tester);
  await tester.pump(const Duration(seconds: 2));
  expectNotSaid(ear.said(), refusal, 'cancelled amend: nothing stale');
  expect(byKey('timeline-error'), findsNothing, reason: 'the line went');

  await refused();
  expectSaidOnce(
    ear.said(),
    refusal,
    viaAnnounce: false,
    why: 'after the cancel: a new line, by its live region',
  );
  await tester.pump(const Duration(seconds: 2));
  expectNotSaid(ear.said(), refusal, 'after the cancel: said only once');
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

  for (final change in changes) {
    for (final slow in [false, true]) {
      for (final (choice, lang) in langs) {
        for (final (viaAnnounce, how) in modes) {
          final speed = slow ? 'a save that takes frames' : 'refused at once';
          testWidgets(
            'medications ${change.name} ${lang.name} ($how, $speed): a '
            'refusal is in view and said once; the same refusal again is '
            'said once more; a change that lands says no refusal',
            (tester) => refusedTwiceThenSaved(
              tester,
              change,
              choice,
              S(lang),
              viaAnnounce: viaAnnounce,
              slow: slow,
            ),
          );
        }
      }
    }
  }

  for (final (choice, lang) in langs) {
    for (final (viaAnnounce, how) in modes) {
      testWidgets(
        'medications pause ${lang.name} ($how): a disk that does not answer, '
        'then refuses: each answer in view and said once, the first not '
        'again',
        (tester) =>
            notRespondingThenStopped(tester, choice, S(lang), viaAnnounce),
      );
      testWidgets(
        'medications ${lang.name} ($how): a refused pause, then "Stop this '
        'plan?" cancelled: the old refusal is not read again; the next one '
        'is said once',
        (tester) => cancelledStop(tester, choice, S(lang), viaAnnounce),
      );
      testWidgets(
        'timeline ${lang.name} ($how): "Entered in error" refused, then its '
        'dialog cancelled: the old refusal is not read again; the next one '
        'is said once',
        (tester) => cancelledAmend(tester, choice, S(lang), viaAnnounce),
      );
    }
  }
}
