// U057: a line left on a sheet or a page, then something opened over it
// and closed again. While a bottom sheet, a dialog or the glossary's short
// sheet covers a route, that route is out of the semantics tree; when the
// cover goes, every line on it is a new node, and a live region still
// there was read out again as if it were a new answer, though nothing had
// been pressed but Cancel. U056 cleared a page's line before its own
// dialog-confirmed actions; the same was left in four places, found here:
//
// 1. The Labs sheet: a refused Save (or an error on the value field), then
//    "What is a reference interval?" (the glossary's short sheet over the
//    Labs sheet) opened and closed: the refusal was heard again.
// 2. The Medications page: a refused pause, then the dose sheet ("I took
//    it", "I skipped it") opened and cancelled: heard again.
// 3. Today: the weight card's refusal, then a measurement sheet opened
//    and cancelled: heard again.
// 4. The Timeline's record sheet with versions that disagree: a refused
//    correction of one, then "Entered in error" on the other, cancelled:
//    heard again; confirmed and refused, its answer was shown under the
//    correction's field as if the correction had been refused.
//
// Each page or sheet now drops its last answer when anything covers it
// (`ClearsWhenCovered`); a later answer is a new line, read once by its
// live region. Each case fails on the code before U057 (lib put back,
// tests kept). What a screen reader is handed is modelled by `Ear`
// (`said_again.dart`): live-region nodes that are new or whose label
// changed, after every 16 ms frame, and the announcements sent. Real screen
// readers were not run. EN and TR at 320x640, 1× text, both platform paths
// (announcements on and off). Synthetic data only.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/domain/records/health_record.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';
import 'package:human_health_os/src/navigation/destinations.dart';

import 'said_again.dart';
import 'u052_screen_save_states_test.dart'
    show byKey, openArea, pressSave, tapKey, type;
import 'u054_refusal_said_again_test.dart'
    show Rig, answered, openTimelineEntry, startRig;
import 'u056_meds_said_again_test.dart' show changes, press, seedPlan;

/// [n] frames of 16 ms, the semantics checked after each.
Future<void> frames(WidgetTester tester, [int n = 50]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// Scrolls the first scrolling view of [screen] until [key] is built and
/// in view (small steps: the line above stays near the view).
Future<void> scrollTo(WidgetTester tester, String screen, String key) async {
  await tester.scrollUntilVisible(
    byKey(key),
    40,
    scrollable: find
        .descendant(of: byKey(screen), matching: find.byType(Scrollable))
        .first,
  );
  await tester.pump();
}

/// Taps [open] (something opened over the line), lets it come up, then
/// closes it with [close] and lets it go: nothing of [words] is said, and
/// the old line is gone.
Future<void> coveredAndBack(
  WidgetTester tester,
  Ear ear, {
  required Finder open,
  required Future<void> Function() close,
  required String words,
  required Finder line,
  required String why,
}) async {
  await tester.tap(open);
  await frames(tester);
  expectNotSaid(ear.said(), words, '$why: while covered');
  await close();
  await frames(tester, 60);
  expectNotSaid(ear.said(), words, '$why: the old line read again');
  expect(line, findsNothing, reason: '$why: the old line is gone');
}

const _langs = [
  (LanguageChoice.en, AppLang.en),
  (LanguageChoice.tr, AppLang.tr),
];
const _modes = [(false, 'fresh live region'), (true, 'announcement')];

/// The Labs sheet, filled in with [value]; the "reference interval" part
/// open, so its glossary link is built.
Future<void> openLabSheet(WidgetTester tester, String value) async {
  await openArea(tester, DestinationId.labs);
  await scrollTo(tester, 'screen-labs', 'lab-add');
  await tapKey(tester, 'lab-add');
  await type(tester, 'lab-analyte', 'HbA1c');
  await type(tester, 'lab-value', value);
  await type(tester, 'lab-unit', '%');
}

/// The glossary link on the Labs sheet (the Labs page has one too, under
/// the sheet).
Finder sheetTerm() => byKey('term-reference_interval').last;

Future<void> toSheetTerm(WidgetTester tester) async {
  await tester.ensureVisible(byKey('lab-more'));
  await tester.pump();
  await tester.tap(byKey('lab-more'));
  await frames(tester, 20);
  await tester.ensureVisible(sheetTerm());
  await tester.pump();
}

Future<void> closeTermSheet(WidgetTester tester) async {
  Navigator.of(tester.element(byKey('term-sheet-reference_interval'))).pop();
}

/// Two corrections of the rig's weight, versions of one entry that
/// disagree (two devices corrected it independently); their ids.
Future<(String, String)> conflict(WidgetTester tester, Rig rig) async {
  final ids = await tester.runAsync(() async {
    final repo = rig.services.heartbeat.repository;
    final me = rig.services.self.id;
    final w = (await repo.records(me)).firstWhere((r) => r.id == rig.weightId);
    for (final (id, kg) in [('c1', 71.9), ('c2', 72.9)]) {
      await repo.appendRecord(
        HealthRecord(
          id: id,
          profileId: me,
          kind: RecordKind.bodyWeight,
          state: RecordState.observed,
          valueStatus: ValueStatus.present,
          quantity: Quantity(kg, 'kg'),
          originalText: null,
          provenance: const Provenance.manual(),
          observedAt: w.observedAt,
          recordedAt: w.recordedAt.add(Duration(minutes: kg.toInt())),
          supersedesId: w.id,
          amendReason: AmendReason.correction,
        ),
      );
    }
    return ('c1', 'c2');
  });
  return ids!;
}

void main() {
  for (final (choice, lang) in _langs) {
    final s = S(lang);
    final refused = s.inputError('VAULT_WRITE_FAILED');
    for (final (viaAnnounce, how) in _modes) {
      testWidgets('labs ${lang.name} ($how): a refused save, then the '
          'glossary sheet opened and closed: the old refusal is not read '
          'again; the next refusal is a new line, read once', (tester) async {
        final semantics = tester.ensureSemantics();
        announcing(tester, viaAnnounce);
        final rig = await startRig(tester, choice);
        await openLabSheet(tester, '5,4');
        rig.slots.fill();
        final ear = Ear(tester);
        await pressSave(tester, 'lab-save');
        await answered(tester);
        expectSaidOnce(
          ear.said(),
          refused,
          viaAnnounce: false,
          why: 'first refusal',
        );
        await toSheetTerm(tester);
        await coveredAndBack(
          tester,
          ear,
          open: sheetTerm(),
          close: () => closeTermSheet(tester),
          words: refused,
          line: byKey('lab-error'),
          why: 'labs',
        );
        await pressSave(tester, 'lab-save');
        await answered(tester);
        expectSaidOnce(
          ear.said(),
          refused,
          viaAnnounce: false,
          why: 'the next refusal, a new line',
        );
        expect(byKey('lab-error'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        semantics.dispose();
      });

      testWidgets('labs ${lang.name} ($how): an error on the value field, '
          'then the glossary sheet opened and closed: not read again', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        announcing(tester, viaAnnounce);
        await startRig(tester, choice);
        await openLabSheet(tester, 'abc');
        final ear = Ear(tester);
        final words = s.inputError('NOT_A_NUMBER');
        await pressSave(tester, 'lab-save');
        await answered(tester);
        final (live, told) = ear.said();
        expect(
          [
            ...live,
            for (final t in told) t.message,
          ].where((l) => l.contains(words)),
          hasLength(1),
          reason: 'the field error said once: $live $told',
        );
        await toSheetTerm(tester);
        await coveredAndBack(
          tester,
          ear,
          open: sheetTerm(),
          close: () => closeTermSheet(tester),
          words: words,
          line: find.text(words),
          why: 'labs field error',
        );
        await tester.pumpWidget(const SizedBox());
        semantics.dispose();
      });

      for (final dose in ['meds-dose', 'meds-skip']) {
        testWidgets('medications ${lang.name} ($how): a refused pause, then '
            'the dose sheet ($dose) opened and cancelled: the old refusal is '
            'not read again; the next one is a new line, read once', (
          tester,
        ) async {
          final semantics = tester.ensureSemantics();
          announcing(tester, viaAnnounce);
          final rig = await startRig(tester, choice);
          final id = await seedPlan(tester, rig, PlanState.active);
          rig.slots.fill();
          final ear = Ear(tester);
          await press(tester, changes.first, id);
          expectSaidOnce(
            ear.said(),
            refused,
            viaAnnounce: false,
            why: 'first refusal',
          );
          await tester.ensureVisible(byKey('$dose-$id'));
          await tester.pump();
          expectNotSaid(ear.said(), refused, 'scrolling says nothing');
          await coveredAndBack(
            tester,
            ear,
            open: byKey('$dose-$id'),
            close: () async {
              await tester.ensureVisible(byKey('meds-cancel'));
              await tester.pump();
              await tester.tap(byKey('meds-cancel'));
            },
            words: refused,
            line: byKey('meds-state-error'),
            why: 'medications',
          );
          await press(tester, changes.first, id);
          expectSaidOnce(
            ear.said(),
            refused,
            viaAnnounce: false,
            why: 'the next refusal, a new line',
          );
          await tester.pumpWidget(const SizedBox());
          semantics.dispose();
        });
      }

      testWidgets('today ${lang.name} ($how): the weight card\'s refused '
          'save, then a measurement sheet opened and cancelled: not read '
          'again', (tester) async {
        final semantics = tester.ensureSemantics();
        announcing(tester, viaAnnounce);
        final rig = await startRig(tester, choice);
        await scrollTo(tester, 'screen-today', 'weight-input');
        await type(tester, 'weight-input', '71.8');
        rig.slots.fill();
        final ear = Ear(tester);
        await pressSave(tester, 'weight-save');
        await answered(tester);
        final words = refused;
        final line = byKey('weight-error');
        expect(line, findsOneWidget);
        final (live, _) = ear.said();
        expect(
          live.where((l) => l.contains(words)),
          hasLength(1),
          reason: 'said once by its live region: $live',
        );
        // The tile nearest under the card: the line stays within what
        // the lazy list keeps in the semantics tree.
        final tile = 'measure-tile-${RecordKind.bodyTemperature.code}';
        await scrollTo(tester, 'screen-today', tile);
        expectNotSaid(ear.said(), words, 'scrolling says nothing');
        await coveredAndBack(
          tester,
          ear,
          open: byKey(tile),
          close: () async {
            await tester.ensureVisible(byKey('measure-cancel'));
            await tester.pump();
            await tester.tap(byKey('measure-cancel'));
          },
          words: words,
          line: line,
          why: 'today',
        );
        await tester.pumpWidget(const SizedBox());
        semantics.dispose();
      });

      testWidgets('timeline ${lang.name} ($how): versions that disagree; a '
          'refused correction of one, then "Entered in error" on the other '
          'cancelled: not read again; confirmed and refused: said once on '
          'its own line, not under the correction', (tester) async {
        final semantics = tester.ensureSemantics();
        announcing(tester, viaAnnounce);
        final rig = await startRig(tester, choice);
        final (c1, c2) = await conflict(tester, rig);
        await openTimelineEntry(tester, rig);
        await tapKey(tester, 'action-correct-$c1');
        await type(tester, 'correct-input', '71.5');
        rig.slots.fill();
        final ear = Ear(tester);
        await pressSave(tester, 'correct-save');
        await answered(tester);
        expectSaidOnce(
          ear.said(),
          refused,
          viaAnnounce: false,
          why: 'the correction refused',
        );
        await tester.ensureVisible(byKey('action-error-$c2'));
        await tester.pump();
        await coveredAndBack(
          tester,
          ear,
          open: byKey('action-error-$c2'),
          close: () => tester.tap(find.text(s.cancel).last),
          words: refused,
          line: byKey('correct-error'),
          why: 'timeline',
        );
        await tester.ensureVisible(byKey('action-error-$c2'));
        await tester.pump();
        await tester.tap(byKey('action-error-$c2'));
        await frames(tester, 30);
        await tester.tap(byKey('confirm-${AmendReason.enteredInError.code}'));
        await answered(tester);
        expect(byKey('correct-error'), findsNothing, reason: 'not the field');
        expect(tester.widget<Text>(byKey('timeline-error')).data, refused);
        expectSaidOnce(
          ear.said(),
          refused,
          viaAnnounce: false,
          why: 'the change refused, on its own line',
        );
        await tester.pumpWidget(const SizedBox());
        semantics.dispose();
      });
    }
  }
}
