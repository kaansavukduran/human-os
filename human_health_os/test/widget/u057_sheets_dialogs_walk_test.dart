// U057: the Q018 semantics walk on every bottom sheet and dialog, at 2×
// text on a 320x640 phone, EN and TR. Each sheet or dialog is opened as a
// person opens it and walked from its top down in 40 dp steps: every
// tappable control drawn whole in view (its scrolling fields in the
// sheet's view, its fixed buttons in the screen) has a semantics node
// attached to the tree, covering the drawn control and at least 48 tall;
// and each holds at least its floor (`overlayFloors`: controls checked,
// labelled nodes and headings seen), as Q019 gave every page. A row
// taller than the view at 2× meets the Flutter 3.47.6 stale-rect bug
// recorded in Q019: such a row is never drawn whole in the view, so the
// walk does not check it (no app defect is counted for it).
//
// Sheets: the More sheet, Today's night, check-in and every measurement
// kind, Labs (add with its reference-interval part open, a correction)
// and the glossary's short sheet over it, the Timeline's record sheet
// (and with a correction open), the add and correct sheets of Nutrition,
// Activity, Conditions, Preventive and Documents, and the Medications
// item, plan and dose sheets. Dialogs: "Entered in error", "Delete",
// "Stop this plan?". The vault gate's "Start a new vault?" and the Your
// data card's dialogs are in `u057_gate_data_dialogs_walk_test.dart`.
// No drop was found in any of them (EN and TR): nothing in `lib` changed
// for the walk. Synthetic data only.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/app_services.dart';
import 'package:human_health_os/src/domain/records/health_record.dart';
import 'package:human_health_os/src/features/today/measurements_card.dart';
import 'package:human_health_os/src/navigation/destinations.dart';

import 'f007_measurements_test.dart' show launch, settle;
import 'q018_semantics_walk_test.dart'
    show Floor, faults, readable, reveal, seed;
import 'u035_text_fit_test.dart' show en, tr;
import 'u052_review_medications_test.dart' show byPrefix;
import 'u052_screen_save_states_test.dart' show openArea;

const _small = Size(320, 640);

/// The screen (the walk's view for a sheet's or a dialog's fixed buttons).
final _screen = Offset.zero & _small;

/// What each sheet and dialog holds at least (U057), as Q019's page
/// floors: 85 % of what it holds today at 320x640, 2× text, the lower of
/// EN and TR, rounded down, at least 1 where it has any. A dialog's
/// controls are its exact count instead ([exactControls], U058).
const overlayFloors = <String, Floor>{
  // Seen: 7 controls, 8 labels, 1 headings.
  'more': (controls: 5, labels: 6, headings: 1),
  // Seen: 14 controls, 16 labels, 1 headings.
  'sleep': (controls: 11, labels: 13, headings: 1),
  // Seen: 11 controls, 16 labels, 1 headings.
  'feeling': (controls: 9, labels: 13, headings: 1),
  // Seen: 10 controls, 6 labels, 1 headings.
  'measure vital.blood_pressure': (controls: 8, labels: 5, headings: 1),
  // Seen: 9 controls, 6 labels, 1 headings.
  'measure vital.resting_heart_rate': (controls: 7, labels: 5, headings: 1),
  // Seen: 9 controls, 7 labels, 1 headings.
  'measure vital.body_temperature': (controls: 7, labels: 5, headings: 1),
  // Seen: 9 controls, 7 labels, 1 headings.
  'measure vital.oxygen_saturation': (controls: 7, labels: 5, headings: 1),
  // Seen: 9 controls, 6 labels, 1 headings.
  'measure vital.respiratory_rate': (controls: 7, labels: 5, headings: 1),
  // Seen: 14 controls, 16 labels, 1 headings.
  'measure glucose.capillary': (controls: 11, labels: 13, headings: 1),
  // Seen: 7 controls, 5 labels, 1 headings.
  'measure body.waist_circumference': (controls: 5, labels: 4, headings: 1),
  // Seen: 7 controls, 6 labels, 1 headings.
  'measure body.height': (controls: 5, labels: 5, headings: 1),
  // Seen: 7 controls, 6 labels, 1 headings.
  'measure body.fat_percentage': (controls: 5, labels: 5, headings: 1),
  // Seen: 31 controls, 34 labels, 3 headings.
  'lab add': (controls: 26, labels: 28, headings: 2),
  // Seen: 1 controls, 3 labels, 1 headings.
  'term': (controls: 1, labels: 2, headings: 1),
  // Seen: 31 controls, 34 labels, 3 headings.
  'lab correct': (controls: 26, labels: 28, headings: 2),
  // Seen: 4 controls, 9 labels, 1 headings.
  'timeline record': (controls: 3, labels: 7, headings: 1),
  // Seen: 4 controls, 9 labels, 1 headings.
  'timeline correction': (controls: 3, labels: 7, headings: 1),
  // Seen: 2 controls, 4 labels, 0 headings.
  'entered in error': (controls: 2, labels: 3, headings: 0),
  // Seen: 2 controls, 4 labels, 0 headings.
  'delete': (controls: 2, labels: 3, headings: 0),
  // Seen: 21 controls, 17 labels, 2 headings.
  'food add': (controls: 17, labels: 14, headings: 1),
  // Seen: 21 controls, 17 labels, 2 headings.
  'food correct': (controls: 17, labels: 14, headings: 1),
  // Seen: 10 controls, 8 labels, 1 headings.
  'act add': (controls: 8, labels: 6, headings: 1),
  // Seen: 10 controls, 8 labels, 1 headings.
  'act correct': (controls: 8, labels: 6, headings: 1),
  // Seen: 12 controls, 15 labels, 1 headings.
  'cond add': (controls: 10, labels: 12, headings: 1),
  // Seen: 12 controls, 15 labels, 1 headings.
  'cond correct': (controls: 10, labels: 12, headings: 1),
  // Seen: 14 controls, 16 labels, 1 headings.
  'prev add': (controls: 11, labels: 13, headings: 1),
  // Seen: 14 controls, 16 labels, 1 headings.
  'prev correct': (controls: 11, labels: 13, headings: 1),
  // Seen: 12 controls, 10 labels, 1 headings.
  'doc add': (controls: 10, labels: 8, headings: 1),
  // Seen: 12 controls, 10 labels, 1 headings.
  'doc correct': (controls: 10, labels: 8, headings: 1),
  // Seen: 9 controls, 10 labels, 2 headings.
  'meds item': (controls: 7, labels: 8, headings: 1),
  // Seen: 10 controls, 12 labels, 1 headings.
  'meds dose': (controls: 8, labels: 10, headings: 1),
  // Seen: 10 controls, 12 labels, 1 headings.
  'meds skip': (controls: 8, labels: 10, headings: 1),
  // Seen: 6 controls, 8 labels, 1 headings.
  'meds plan': (controls: 5, labels: 6, headings: 1),
  // Seen: 2 controls, 4 labels, 0 headings.
  'stop plan': (controls: 2, labels: 3, headings: 0),
  // The vault gate and the Your data card
  // (`u057_gate_data_dialogs_walk_test.dart`).
  // Seen: 2 controls, 4 labels, 0 headings.
  'start new vault': (controls: 2, labels: 3, headings: 0),
  // Seen: 2 controls, 4 labels, 0 headings.
  'restore backup': (controls: 2, labels: 3, headings: 0),
  // Seen: 5 controls, 5 labels, 0 headings.
  'backup key': (controls: 5, labels: 4, headings: 0),
  // Seen: 2 controls, 6 labels, 0 headings.
  'export warning': (controls: 2, labels: 5, headings: 0),
  // Seen: 2 controls, 5 labels, 0 headings.
  'restore preview': (controls: 2, labels: 4, headings: 0),
};

/// The dialogs (U058): each holds exactly its floor's controls, not at
/// least 85 % of them (a two-button dialog had a floor of one, so a lost
/// Cancel or Save still passed). Their labels and headings keep a floor.
const exactControls = {
  'entered in error',
  'delete',
  'stop plan',
  'start new vault',
  'restore backup',
  'backup key',
  'export warning',
  'restore preview',
};

/// The last bottom sheet or dialog on screen.
Finder lastSheet() => find.byType(BottomSheet).last;
Finder lastDialog() => find.byType(AlertDialog).last;

/// Whether [e] lies under [ancestor].
bool _under(Element e, Element ancestor) {
  var found = false;
  e.visitAncestorElements((a) {
    if (a == ancestor) {
      found = true;
      return false;
    }
    return true;
  });
  return found;
}

/// Seen on each walk, by name (to set the floors).
final seenCounts = <String, (int, int, int)>{};

/// Walks the sheet or dialog [root] as `walk` walks a page: its scrolling
/// fields (its first vertical scroll view) from the top down in 40 dp
/// steps, its fixed parts in the screen at each step. Returns every fault,
/// each once, and a shortfall against [name]'s floor.
Future<Set<String>> walkOverlay(
  WidgetTester tester,
  String name,
  Finder root,
) async {
  expect(root, findsOneWidget, reason: name);
  final rootElement = root.evaluate().single;
  final fixed = find.byElementPredicate((e) => e == rootElement);
  final scrolls = find.descendant(
    of: fixed,
    matching: find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    ),
  );
  final scrollElement = scrolls.evaluate().firstOrNull;
  bool inScroll(Element e) => scrollElement != null && _under(e, scrollElement);
  final scroller = scrollElement == null
      ? null
      : find.byElementPredicate((e) => e == scrollElement);
  final position = scroller == null
      ? null
      : tester.state<ScrollableState>(scroller).position;
  position?.jumpTo(0);
  await tester.pump();
  final first = <String, String>{};
  final checked = <Element>{};
  final labels = <String>{};
  final headings = <String>{};
  for (var i = 0; i < 2000; i++) {
    final at = position?.pixels.toStringAsFixed(0) ?? '0';
    void note(List<(String, String)> found) {
      for (final (fault, detail) in found) {
        first.putIfAbsent('$name: $fault', () => 'at $at: $detail');
      }
    }

    note(faults(tester, fixed, _screen, checked: checked, skip: inScroll));
    readable(fixed, _screen, labels, headings, skip: inScroll);
    if (scroller != null) {
      final view = tester.getRect(scroller).intersect(_screen);
      note(faults(tester, scroller, view, checked: checked));
      readable(scroller, view, labels, headings);
    }
    if (position == null || position.pixels >= position.maxScrollExtent) {
      break;
    }
    position.jumpTo((position.pixels + 40).clamp(0, position.maxScrollExtent));
    await tester.pump();
  }
  position?.jumpTo(0);
  await tester.pump();
  final was = seenCounts[name];
  seenCounts[name] = was == null
      ? (checked.length, labels.length, headings.length)
      : (
          was.$1 < checked.length ? was.$1 : checked.length,
          was.$2 < labels.length ? was.$2 : labels.length,
          was.$3 < headings.length ? was.$3 : headings.length,
        );
  final floor = overlayFloors[name];
  final short = floor == null
      ? ['$name: no floor set in `overlayFloors`']
      : [
          if (exactControls.contains(name) && checked.length != floor.controls)
            '${checked.length} tappable controls checked, exactly '
                '${floor.controls} expected'
          else if (checked.length < floor.controls)
            '${checked.length} tappable controls checked, at least '
                '${floor.controls} expected',
          if (labels.length < floor.labels)
            '${labels.length} labelled nodes, at least ${floor.labels} '
                'expected',
          if (headings.length < floor.headings)
            '${headings.length} headings, at least ${floor.headings} '
                'expected',
        ].map((m) => '$name: $m');
  return {for (final e in first.entries) '${e.key} (${e.value})', ...short};
}

/// Closes the sheet or dialog [root] as its barrier or Back does.
Future<void> close(WidgetTester tester, Finder root) async {
  Navigator.of(tester.element(root)).pop();
  await settle(tester);
}

/// Scrolls the page [screenKey] from its top until [target] is built,
/// brings it into view and taps it.
Future<void> openOn(
  WidgetTester tester,
  String screenKey,
  Finder target,
) async {
  final scroll = find
      .descendant(
        of: find.byKey(ValueKey(screenKey)),
        matching: find.byType(Scrollable),
      )
      .first;
  tester.state<ScrollableState>(scroll).position.jumpTo(0);
  await tester.pump();
  await reveal(tester, screenKey, target);
  await tester.ensureVisible(target.first);
  await tester.pumpAndSettle();
  await tester.tap(target.first);
  await settle(tester);
}

Finder byKey(String key) => find.byKey(ValueKey(key));

/// What each walk saw (the lower of EN and TR), printed after the tests to
/// set the floors again: flutter test --dart-define=U057_SEEN=true.
void printSeenWhenAsked() {
  if (!const bool.fromEnvironment('U057_SEEN')) return;
  tearDownAll(() {
    for (final e in seenCounts.entries) {
      // ignore: avoid_print
      print('SEEN ${e.key}: ${e.value}');
    }
  });
}

/// Whether [target] is built somewhere on the page [screenKey], scrolled
/// from its top down.
Future<bool> builtOn(
  WidgetTester tester,
  String screenKey,
  Finder target,
) async {
  final position = tester
      .state<ScrollableState>(
        find
            .descendant(
              of: find.byKey(ValueKey(screenKey)),
              matching: find.byType(Scrollable),
            )
            .first,
      )
      .position;
  position.jumpTo(0);
  await tester.pump();
  while (target.evaluate().isEmpty &&
      position.pixels < position.maxScrollExtent) {
    position.jumpTo((position.pixels + 100).clamp(0, position.maxScrollExtent));
    await tester.pump();
  }
  return target.evaluate().isNotEmpty;
}

/// The app at 320x640, 2× text, in [locale], with records of every kind
/// and an active plan on the first medicine.
Future<AppServices> start(WidgetTester tester, Locale locale) async {
  final s = await launch(tester, locale: locale, size: _small, textScale: 2.0);
  await tester.runAsync(() async {
    await seed(s);
    final me = s.self.id;
    final items = await s.heartbeat.medications(me);
    await s.heartbeat.planMedication(
      profileId: me,
      itemRootId: items.first.rootId,
      schedule: '1 tablet every morning',
    );
  });
  await settle(tester);
  return s;
}

/// Opens [target] on [screenKey], walks the sheet it opens as [name] and
/// closes it.
Future<Set<String>> sheetOn(
  WidgetTester tester,
  String screenKey,
  Finder target,
  String name,
) async {
  await openOn(tester, screenKey, target);
  final seen = await walkOverlay(tester, name, lastSheet());
  await close(tester, lastSheet());
  return seen;
}

void main() {
  printSeenWhenAsked();

  for (final locale in [en, tr]) {
    final name = locale.languageCode;

    testWidgets('$name, 320x640, 2×: the More sheet and Today\'s sheets '
        'keep every tappable control in the semantics tree', (tester) async {
      final handle = tester.ensureSemantics();
      await start(tester, locale);
      final seen = <String>{};
      await tester.tap(
        find.descendant(
          of: byKey('nav-bar'),
          matching: find.byIcon(Icons.more_horiz),
        ),
      );
      await settle(tester);
      seen.addAll(await walkOverlay(tester, 'more', lastSheet()));
      await close(tester, lastSheet());
      seen.addAll(
        await sheetOn(tester, 'screen-today', byKey('sleep-add'), 'sleep'),
      );
      seen.addAll(
        await sheetOn(tester, 'screen-today', byKey('feel-open'), 'feeling'),
      );
      for (final kind in MeasurementsCard.kinds) {
        final tile = byKey('measure-tile-${kind.code}');
        if (!await builtOn(tester, 'screen-today', tile)) {
          await openOn(tester, 'screen-today', byKey('measurements-more'));
        }
        seen.addAll(
          await sheetOn(tester, 'screen-today', tile, 'measure ${kind.code}'),
        );
      }
      expect(seen, isEmpty, reason: seen.join('\n'));
      handle.dispose();
    });

    testWidgets('$name, 320x640, 2×: the Labs sheets and the glossary sheet '
        'over them keep every tappable control in the semantics tree', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await start(tester, locale);
      await openArea(tester, DestinationId.labs);
      final seen = <String>{};
      await openOn(tester, 'screen-labs', byKey('lab-add'));
      await tester.ensureVisible(byKey('lab-more'));
      await tester.pumpAndSettle();
      await tester.tap(byKey('lab-more'));
      await settle(tester);
      seen.addAll(await walkOverlay(tester, 'lab add', lastSheet()));
      final term = byKey('term-reference_interval').last;
      await tester.ensureVisible(term);
      await tester.pumpAndSettle();
      await tester.tap(term);
      await settle(tester);
      seen.addAll(await walkOverlay(tester, 'term', lastSheet()));
      await close(tester, lastSheet());
      await close(tester, lastSheet());
      // A correction, from a result on the Labs page.
      await openOn(tester, 'screen-labs', byPrefix('lab-correct-'));
      seen.addAll(await walkOverlay(tester, 'lab correct', lastSheet()));
      await close(tester, lastSheet());
      expect(seen, isEmpty, reason: seen.join('\n'));
      handle.dispose();
    });

    testWidgets('$name, 320x640, 2×: the Timeline\'s record sheet, its '
        'correction and its dialogs keep every tappable control in the '
        'semantics tree', (tester) async {
      final handle = tester.ensureSemantics();
      final services = await start(tester, locale);
      await openArea(tester, DestinationId.timeline);
      final seen = <String>{};
      // A weight: a record with Correct, Entered in error and Delete.
      final weightId = (await tester.runAsync(() async {
        final me = services.self.id;
        final all = await services.heartbeat.repository.records(me);
        return all.lastWhere((r) => r.kind == RecordKind.bodyWeight).id;
      }))!;
      await openOn(
        tester,
        'screen-timeline',
        byKey('timeline-entry-$weightId'),
      );
      seen.addAll(await walkOverlay(tester, 'timeline record', lastSheet()));
      final correct = byKey('action-correct-$weightId');
      {
        await tester.ensureVisible(correct);
        await tester.pumpAndSettle();
        await tester.tap(correct);
        await settle(tester);
        expect(byKey('correct-input'), findsOneWidget);
        seen.addAll(
          await walkOverlay(tester, 'timeline correction', lastSheet()),
        );
        await tester.ensureVisible(byKey('correct-cancel'));
        await tester.pumpAndSettle();
        await tester.tap(byKey('correct-cancel'));
        await settle(tester);
      }
      for (final (action, dialog) in const [
        ('action-error-', 'entered in error'),
        ('action-delete-', 'delete'),
      ]) {
        await tester.ensureVisible(byPrefix(action).first);
        await tester.pumpAndSettle();
        await tester.tap(byPrefix(action).first);
        await settle(tester);
        seen.addAll(await walkOverlay(tester, dialog, lastDialog()));
        await close(tester, lastDialog());
      }
      await close(tester, lastSheet());
      expect(seen, isEmpty, reason: seen.join('\n'));
      handle.dispose();
    });

    for (final (id, key) in const [
      (DestinationId.nutrition, 'food'),
      (DestinationId.activity, 'act'),
      (DestinationId.conditions, 'cond'),
      (DestinationId.preventive, 'prev'),
      (DestinationId.documents, 'doc'),
    ]) {
      testWidgets('$name, 320x640, 2×: ${id.name}\'s add and correct sheets '
          'keep every tappable control in the semantics tree', (tester) async {
        final handle = tester.ensureSemantics();
        await start(tester, locale);
        await openArea(tester, id);
        final screen = 'screen-${id.name}';
        final seen = {
          ...await sheetOn(tester, screen, byKey('$key-add'), '$key add'),
          ...await sheetOn(
            tester,
            screen,
            byPrefix('$key-correct-'),
            '$key correct',
          ),
        };
        expect(seen, isEmpty, reason: seen.join('\n'));
        handle.dispose();
      });
    }

    testWidgets('$name, 320x640, 2×: the Medications sheets and "Stop this '
        'plan?" keep every tappable control in the semantics tree', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await start(tester, locale);
      await openArea(tester, DestinationId.medications);
      const screen = 'screen-medications';
      final seen = {
        ...await sheetOn(tester, screen, byKey('meds-add'), 'meds item'),
        ...await sheetOn(tester, screen, byPrefix('meds-dose-'), 'meds dose'),
        ...await sheetOn(tester, screen, byPrefix('meds-skip-'), 'meds skip'),
        ...await sheetOn(
          tester,
          screen,
          byPrefix('meds-plan-add-'),
          'meds plan',
        ),
      };
      await openOn(tester, screen, byPrefix('meds-stop-'));
      seen.addAll(await walkOverlay(tester, 'stop plan', lastDialog()));
      await close(tester, lastDialog());
      expect(seen, isEmpty, reason: seen.join('\n'));
      handle.dispose();
    });
  }
}
