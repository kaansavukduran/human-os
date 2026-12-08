// Q018: every tappable row is in the semantics tree where it is drawn, on
// every screen, at 2× text on a 320x640 phone (EN and TR).
//
// The Q017 review found the Today discovery card's rows missing from the
// semantics tree at 2× (a tall card, its own semantics container, partly
// scrolled in: its rows were dropped and never added back). This walks each
// screen from the top down in 40 dp steps, as a person scrolls, and at
// every step checks each tappable control drawn whole inside the page's
// view: its semantics node hangs from the root, its rect covers the drawn
// control (±1) and it is at least 48 tall (where its node is not cut by
// the view's edge).
//
// On the code before Q018 it found three more cards with the same fault,
// each its own semantics container: the Sleep card ("Add a night" not in
// the tree; Today, EN and TR), a Medications item ("I took it" and "I
// skipped it" read shorter than drawn, "Write the plan" not in the tree;
// EN and TR) and a record area's entry card ("Correct" 24 dp short;
// Conditions EN, Preventive TR). It also finds the discovery rows of the
// Q017 review when that fix is undone.
//
// Q019: each page must also hold at least its floor (`floors`): distinct
// tappable controls checked, labelled semantics nodes and headings seen on
// the way down, so a page that lost its controls or came up empty fails
// instead of passing with nothing to check.
//
// U059: the control check also sees a bare `GestureDetector` with a tap
// or long press (not part of an ink response, a toggle or a text field):
// its node must carry its action and be its own, not the node of a
// control around it or beside it (merged into one node). A checkbox,
// switch or radio read as a tile around it must have its state said by
// that node. Proved by mutation (a gesture row left out of semantics, the
// same beside a button in one merged node, a switch under
// `ExcludeSemantics` in a pressable `ListTile`: each fails here and passed
// the U058 check). Synthetic data only.
import 'dart:ui' show CheckedState, Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/app_services.dart';
import 'package:human_health_os/src/application/heartbeat_service.dart';
import 'package:human_health_os/src/domain/records/health_record.dart';
import 'package:human_health_os/src/navigation/destinations.dart';

import 'about_helper.dart' show openAbout;
import 'f007_measurements_test.dart' show launch, settle, tapKey;
import 'q017_refusal_in_view_test.dart' show semanticsRect;
import 'q017_review_discovery_semantics_test.dart' show inTree;
import 'u034_learn_test.dart' show openLearn;
import 'u035_text_fit_test.dart' show en, mainScroll, tr;
import 'u052_screen_save_states_test.dart' show openArea;

const _small = Size(320, 640);

/// Enough of every kind that each record screen has cards and scrolls.
Future<void> seed(AppServices s) async {
  final me = s.self.id;
  final h = s.heartbeat;
  for (var i = 0; i < 3; i++) {
    await h.recordWeightKg(profileId: me, input: '${70 + i}');
    await h.recordMeasurement(
      profileId: me,
      kind: RecordKind.bloodPressure,
      input: MeasurementInput(systolic: '${120 + i}', diastolic: '79'),
    );
    await h.recordLab(
      profileId: me,
      input: LabInput(
        analyte: 'HbA1c',
        value: '5,$i',
        notReported: false,
        unit: '%',
        sampleDate: '2026-0${1 + i}-1$i',
        specimen: 'Kan',
        laboratory: 'Lab A',
        sourceFlag: '',
        referenceText: '4,0 - 6,0',
        method: 'HPLC',
      ),
    );
    await h.addMedication(
      profileId: me,
      name: 'Medicine $i',
      category: MedicationCategory.medicine,
    );
    await h.recordFood(profileId: me, what: 'Soup $i');
    await h.recordActivity(profileId: me, what: 'Walk $i', minutes: '30');
    await h.recordCondition(
      profileId: me,
      name: 'Condition $i',
      nature: ConditionType.condition,
      time: ConditionTime.current,
      source: ConditionSource.selfReported,
    );
    await h.recordPreventive(
      profileId: me,
      name: 'Check-up $i',
      nature: PreventiveType.checkup,
      status: PreventiveStatus.done,
      source: ConditionSource.selfReported,
    );
    await h.recordDocument(
      profileId: me,
      title: 'Letter $i',
      nature: DocumentType.letter,
    );
  }
}

/// A control a person taps: an ink response with a tap, a toggle or a text
/// field.
bool _tappable(Widget w) =>
    (w is InkResponse && (w.onTap != null || w.onLongPress != null)) ||
    _toggle(w) ||
    w is EditableText;

/// A checkbox, switch or radio.
bool _toggle(Widget w) => w is Checkbox || w is Switch || w is Radio;

/// A bare gesture control (U059): a `GestureDetector` with a tap or a long
/// press of its own. It has no semantics of its own when it is left out
/// (`excludeFromSemantics`, `ExcludeSemantics`); before U059 the walk never
/// looked at it.
bool _gesture(Widget w) =>
    w is GestureDetector && (w.onTap != null || w.onLongPress != null);

/// The controls the walk checks under [scroller]: every [_tappable] one,
/// and every bare [_gesture] control that is not part of one (inside it, as
/// an ink response's own detector, or around it, as a chip's taller
/// target: the control's node is checked for both).
List<Element> _controls(Finder scroller) {
  final controls = find
      .descendant(of: scroller, matching: find.byWidgetPredicate(_tappable))
      .evaluate()
      .toList();
  final around = <Element>{};
  for (final c in controls) {
    c.visitAncestorElements((a) {
      if (_gesture(a.widget)) around.add(a);
      return true;
    });
  }
  bool partOfControl(Element g) {
    var inside = false;
    g.visitAncestorElements((a) {
      if (_tappable(a.widget)) {
        inside = true;
        return false;
      }
      return true;
    });
    return inside || around.contains(g);
  }

  return [
    ...controls,
    ...find
        .descendant(of: scroller, matching: find.byWidgetPredicate(_gesture))
        .evaluate()
        .where((g) => !partOfControl(g)),
  ];
}

/// The semantics node a screen reader gives [o]: the nearest node of [o]
/// or above it (as `tester.getSemantics`), or the node it is merged into
/// (a switch in a SwitchListTile is read as the tile).
SemanticsNode? _nodeOf(RenderObject o) => _ownerOf(o)?.$2;

/// The render object that holds the nearest node of [o] or above it, and
/// the node a screen reader gives [o] (that node, or the one it is merged
/// into).
(RenderObject, SemanticsNode)? _ownerOf(RenderObject o) {
  RenderObject? p = o;
  while (p != null && p.debugSemantics == null) {
    p = p.parent;
  }
  var node = p?.debugSemantics;
  if (p == null || node == null) return null;
  while (node!.isMergedIntoParent && node.parent != null) {
    node = node.parent;
  }
  return (p, node);
}

/// Whether [data] is what a screen reader can press as [w] is pressed
/// (U058): a text field for a text field, a long press for a control with
/// only a long press, a tap for every other. A node from a container
/// around the control (a sheet, a dialog, the page) has none of these, so
/// a Save or Cancel left out of the semantics tree is no longer counted as
/// read because the sheet's node covers it.
bool _pressable(Widget w, SemanticsData data) {
  if (w is EditableText) return data.flagsCollection.isTextField;
  // A toggle that is off limits (a lock option while there is no lock) has
  // nothing to press, for a screen reader or a finger.
  if ((w is Switch && w.onChanged == null) ||
      (w is Checkbox && w.onChanged == null)) {
    return true;
  }
  if ((w is InkResponse && w.onTap == null) ||
      (w is GestureDetector && w.onTap == null)) {
    return data.hasAction(SemanticsAction.longPress);
  }
  return data.hasAction(SemanticsAction.tap);
}

/// Whether [data] says the state of the toggle [w] (U059): checked or not
/// for a checkbox or a radio, on or off for a switch. A toggle left out of
/// the semantics tree inside a pressable tile was read as the tile, which
/// can be pressed but does not say what the toggle is; one merged into its
/// list tile (`CheckboxListTile`, `SwitchListTile`) gives the tile its
/// state.
bool _saysState(Widget w, SemanticsData data) => w is Switch
    ? data.flagsCollection.isToggled != Tristate.none
    : data.flagsCollection.isChecked != CheckedState.none;

/// Whether one of [a] and [b] is inside the other.
bool _within(Element a, Element b) {
  bool under(Element x, Element y) {
    var found = false;
    x.visitAncestorElements((p) {
      found = identical(p, y);
      return !found;
    });
    return found;
  }

  return under(a, b) || under(b, a);
}

/// A name for [e] in a failure: its nearest string key and its first text.
String _describe(Element e) {
  String? key;
  e.visitAncestorElements((a) {
    final k = a.widget.key;
    if (k is ValueKey<String>) {
      key = k.value;
      return false;
    }
    return true;
  });
  final own = e.widget.key;
  if (own is ValueKey<String>) key = own.value;
  String? words;
  void visit(Element c) {
    if (words != null) return;
    final w = c.widget;
    if (w is RichText) {
      words = w.text.toPlainText();
      return;
    }
    c.visitChildren(visit);
  }

  visit(e);
  final text = (words ?? '').replaceAll('\n', ' ');
  return '${e.widget.runtimeType} [${key ?? '-'}] '
      '"${text.length > 40 ? text.substring(0, 40) : text}"';
}

/// Every tappable control drawn whole inside [view] whose semantics node
/// is missing, detached, not where it is drawn or under 48 tall: the
/// control and its fault, and what was measured.
///
/// Each control checked (drawn whole in [view]) is added to [checked];
/// controls for which [skip] holds are left out (U057: a sheet's buttons
/// outside its scrolling fields).
List<(String, String)> faults(
  WidgetTester tester,
  Finder scroller,
  Rect view, {
  Set<Element>? checked,
  bool Function(Element e)? skip,
}) {
  final found = <(String, String)>[];
  final controls = _controls(scroller);
  // Each control's own render object, to tell a node of the control from
  // one of a control around it (U058).
  final boxes = <RenderObject, Element>{
    for (final c in controls) ?c.renderObject: c,
  };
  // The first non-toggle control read as each node (U059).
  final nodes = <SemanticsNode, Element>{};
  for (final e in controls) {
    if (skip != null && skip(e)) continue;
    final o = e.renderObject;
    if (o is! RenderBox || !o.attached || !o.hasSize) continue;
    final drawn = o.localToGlobal(Offset.zero) & o.size;
    if (drawn.height <= 0 || drawn.width <= 0) continue;
    if (drawn.top < view.top - 0.5 ||
        drawn.bottom > view.bottom + 0.5 ||
        drawn.left < view.left - 0.5 ||
        drawn.right > view.right + 0.5) {
      continue;
    }
    checked?.add(e);
    final owner = _ownerOf(o);
    final name = _describe(e);
    if (owner == null) {
      found.add(('$name: no semantics node', 'drawn $drawn'));
      continue;
    }
    final (holder, node) = owner;
    if (!inTree(node)) {
      found.add(('$name: not in the semantics tree', 'drawn $drawn'));
      continue;
    }
    // U058: no credit from a node around the control. Its node must be one
    // a screen reader can press as the control is pressed, and must not be
    // the node of another control around it (an inner button left out of
    // the tree, read as the row it sits in). A switch merged into its list
    // tile is read as the tile by design.
    if (!_pressable(e.widget, node.getSemanticsData())) {
      found.add((
        '$name: read only as a node around it (cannot be pressed there)',
        'drawn $drawn, node "${node.getSemanticsData().label}"',
      ));
      continue;
    }
    // U059: a toggle inside a control around it (a list tile) may be read
    // as that control only if the node says the toggle's state.
    if (_toggle(e.widget) && !_saysState(e.widget, node.getSemanticsData())) {
      found.add((
        '$name: its state is not said (read as a node around it)',
        'drawn $drawn, node "${node.getSemanticsData().label}"',
      ));
      continue;
    }
    if (!_toggle(e.widget)) {
      Element? around;
      for (
        var p = identical(o, holder) ? null : o.parent;
        p != null;
        p = p.parent
      ) {
        around = boxes[p];
        if (around != null || identical(p, holder)) break;
      }
      if (around != null && around != e) {
        found.add((
          '$name: read only as the control around it',
          'around ${_describe(around)}',
        ));
        continue;
      }
      // U059: nor the node of a control beside it (a bare gesture control
      // left out, merged into the node of a button next to it): its tap
      // has no node of its own.
      final other = nodes[node];
      if (other != null && other != e && !_within(e, other)) {
        found.add((
          '$name: read only as the control beside it',
          'beside ${_describe(other)}',
        ));
        continue;
      }
      nodes[node] ??= e;
    }
    final said = semanticsRect(node);
    if (said.top > drawn.top + 1 ||
        said.bottom < drawn.bottom - 1 ||
        said.left > drawn.left + 1 ||
        said.right < drawn.right - 1) {
      found.add(('$name: not where drawn', 'semantics $said, drawn $drawn'));
      continue;
    }
    // A 48 dp target around a smaller control can reach past the view's
    // edge and be cut there; it is measured where it is whole.
    final atEdge =
        said.top <= view.top + 0.5 || said.bottom >= view.bottom - 0.5;
    if (!atEdge && said.height < 48 - 0.5) {
      found.add(('$name: under 48 tall', 'semantics $said, drawn $drawn'));
    }
  }
  return found;
}

/// Where [scroller] can be seen: its rect above the navigation bar.
Rect visible(WidgetTester tester, Finder scroller) {
  final view = tester.getRect(scroller);
  final bar = find.byKey(const ValueKey('nav-bar'));
  if (bar.evaluate().isEmpty) return view;
  final top = tester.getRect(bar).top;
  return top < view.bottom
      ? Rect.fromLTRB(view.left, view.top, view.right, top)
      : view;
}

/// What a page holds at least, so a page that lost its controls, or was
/// left empty, fails the walk instead of passing with nothing to check.
typedef Floor = ({int controls, int labels, int headings});

/// Each walked page's floor (Q019). Set from what the page holds today in
/// this walk (320x640, 2× text, the lower of EN and TR, records written
/// after the app is up), a little below it: 85 % rounded down, at least 1
/// where the page has any. Summary, How to and About have no tappable
/// control; their floor is their labelled text and headings.
const floors = <String, Floor>{
  // Seen: 17 controls, 38 labels, 9 headings.
  'screen-today': (controls: 14, labels: 32, headings: 7),
  // Seen: 0 controls, 15 labels, 3 headings.
  'screen-summary': (controls: 0, labels: 12, headings: 2),
  // Seen: 2 controls, 12 labels, 4 headings.
  'screen-derived': (controls: 1, labels: 10, headings: 3),
  // Seen: 1 controls, 2 labels, 0 headings.
  'screen-phyto': (controls: 1, labels: 1, headings: 0),
  // Seen: 2 controls, 9 labels, 1 headings.
  'screen-genetics': (controls: 1, labels: 7, headings: 1),
  // Seen: 24 controls, 38 labels, 5 headings.
  'screen-timeline': (controls: 20, labels: 32, headings: 4),
  // Seen: 13 controls, 21 labels, 2 headings.
  'screen-labs': (controls: 11, labels: 17, headings: 1),
  // Seen: 4 controls, 12 labels, 1 headings.
  'screen-lab-group': (controls: 3, labels: 10, headings: 1),
  // Seen: 11 controls, 15 labels, 4 headings.
  'screen-medications': (controls: 9, labels: 12, headings: 3),
  // Seen: 5 controls, 10 labels, 1 headings.
  'screen-nutrition': (controls: 4, labels: 8, headings: 1),
  // Seen: 5 controls, 10 labels, 1 headings.
  'screen-activity': (controls: 4, labels: 8, headings: 1),
  // Seen: 5 controls, 10 labels, 1 headings.
  'screen-conditions': (controls: 4, labels: 8, headings: 1),
  // Seen: 5 controls, 10 labels, 1 headings.
  'screen-preventive': (controls: 4, labels: 8, headings: 1),
  // Seen: 5 controls, 10 labels, 1 headings.
  'screen-documents': (controls: 4, labels: 8, headings: 1),
  // Seen: 2 controls, 8 labels, 1 headings.
  'screen-learn': (controls: 1, labels: 6, headings: 1),
  // Seen: 7 controls, 17 labels, 0 headings.
  'screen-glossary': (controls: 5, labels: 14, headings: 0),
  // Seen: 13 controls, 18 labels, 1 headings.
  'screen-guide': (controls: 11, labels: 15, headings: 1),
  // Seen: 0 controls, 13 labels, 6 headings.
  'screen-howto': (controls: 0, labels: 11, headings: 5),
  // Seen: 97 controls, 99 labels, 16 headings.
  'screen-settings': (controls: 82, labels: 84, headings: 13),
  // Seen: 0 controls, 26 labels, 2 headings.
  'screen-about': (controls: 0, labels: 22, headings: 1),
};

/// Labelled semantics nodes in view on [scroller]: each text drawn (at
/// least partly) inside [view] whose node is in the tree, by its label;
/// headings also by label in [headings]; texts for which [skip] holds are
/// left out.
void readable(
  Finder scroller,
  Rect view,
  Set<String> labels,
  Set<String> headings, {
  bool Function(Element e)? skip,
}) {
  for (final e
      in find
          .descendant(of: scroller, matching: find.byType(RichText))
          .evaluate()) {
    if (skip != null && skip(e)) continue;
    final o = e.renderObject;
    if (o is! RenderBox || !o.attached || !o.hasSize) continue;
    final drawn = o.localToGlobal(Offset.zero) & o.size;
    if (!drawn.overlaps(view)) continue;
    final node = _nodeOf(o);
    if (node == null || !inTree(node)) continue;
    final data = node.getSemanticsData();
    if (data.label.trim().isEmpty) continue;
    labels.add(data.label);
    if (data.flagsCollection.isHeader) headings.add(data.label);
  }
}

/// Walks the page [screenKey] from the top down in 40 dp steps and returns
/// every fault seen, each once, with where it was first seen.
///
/// The page must also hold at least [floor] (by default its entry in
/// [floors]): distinct tappable controls
/// checked, distinct labelled semantics nodes and headings seen in view on
/// the way down (Q019). A shortfall is returned as a fault.
Future<Set<String>> walk(
  WidgetTester tester,
  String screenKey, {
  Floor? floor,
}) async {
  expect(find.byKey(ValueKey(screenKey)), findsOneWidget, reason: screenKey);
  floor ??= floors[screenKey];
  if (floor == null) fail('$screenKey: no floor set in `floors`');
  final element = mainScroll(screenKey).evaluate().first;
  final scroller = find.byElementPredicate((e) => e == element);
  final position = tester.state<ScrollableState>(scroller).position;
  position.jumpTo(0);
  await tester.pumpAndSettle();
  final first = <String, String>{};
  final checked = <Element>{};
  final labels = <String>{};
  final headings = <String>{};
  for (var i = 0; i < 2000; i++) {
    final view = visible(tester, scroller);
    for (final (fault, detail) in faults(
      tester,
      scroller,
      view,
      checked: checked,
    )) {
      first.putIfAbsent(
        '$screenKey: $fault',
        () => 'at ${position.pixels.toStringAsFixed(0)}: $detail',
      );
    }
    readable(scroller, view, labels, headings);
    if (position.pixels >= position.maxScrollExtent) break;
    position.jumpTo((position.pixels + 40).clamp(0, position.maxScrollExtent));
    await tester.pump();
  }
  // The whole page was walked.
  expect(position.pixels, closeTo(position.maxScrollExtent, 1));
  position.jumpTo(0);
  await tester.pumpAndSettle();
  final short = [
    if (checked.length < floor.controls)
      '${checked.length} tappable controls checked, at least '
          '${floor.controls} expected',
    if (labels.length < floor.labels)
      '${labels.length} labelled nodes, at least ${floor.labels} expected',
    if (headings.length < floor.headings)
      '${headings.length} headings, at least ${floor.headings} expected',
  ];
  return {
    for (final e in first.entries) '${e.key} (${e.value})',
    for (final m in short) '$screenKey: $m',
  };
}

/// Scrolls the page [screenKey] down until [target] is built.
Future<void> reveal(
  WidgetTester tester,
  String screenKey,
  Finder target,
) async {
  final position = tester
      .state<ScrollableState>(mainScroll(screenKey))
      .position;
  while (target.evaluate().isEmpty &&
      position.pixels < position.maxScrollExtent) {
    position.jumpTo((position.pixels + 100).clamp(0, position.maxScrollExtent));
    await tester.pump();
  }
  expect(target, findsWidgets, reason: '$screenKey: $target');
}

/// Closes the pushed page [screenKey], as its back button does.
Future<void> _back(WidgetTester tester, String screenKey) async {
  await Navigator.of(tester.element(find.byKey(ValueKey(screenKey))))
      .maybePop();
  await settle(tester);
}

/// The app at 320x640, 2× text, in [locale], with records of every kind.
Future<void> start(WidgetTester tester, Locale locale) async {
  final s = await launch(tester, locale: locale, size: _small, textScale: 2.0);
  await tester.runAsync(() => seed(s));
  await settle(tester);
}

/// Opens Today's tool row [key] and walks the page [screenKey] it opens.
Future<Set<String>> _tool(
  WidgetTester tester,
  String key,
  String screenKey,
) async {
  await reveal(tester, 'screen-today', find.byKey(ValueKey(key)));
  await tapKey(tester, key);
  final seen = await walk(tester, screenKey);
  await _back(tester, screenKey);
  return seen;
}

void main() {
  for (final locale in [en, tr]) {
    final name = locale.languageCode;

    testWidgets('$name, 320x640, 2×: Today and its tools keep every tappable '
        'row in the semantics tree where it is drawn', (tester) async {
      final handle = tester.ensureSemantics();
      await start(tester, locale);
      final seen = {
        ...await walk(tester, 'screen-today'),
        ...await _tool(tester, 'tool-summary', 'screen-summary'),
        ...await _tool(tester, 'tool-derived', 'screen-derived'),
        ...await _tool(tester, 'tool-phyto', 'screen-phyto'),
        ...await _tool(tester, 'tool-genetics', 'screen-genetics'),
      };
      expect(seen, isEmpty, reason: seen.join('\n'));
      handle.dispose();
    });

    for (final id in [
      DestinationId.timeline,
      DestinationId.labs,
      DestinationId.medications,
      DestinationId.nutrition,
      DestinationId.activity,
      DestinationId.conditions,
      DestinationId.preventive,
      DestinationId.documents,
    ]) {
      testWidgets('$name, 320x640, 2×: ${id.name} keeps every tappable row '
          'in the semantics tree where it is drawn', (tester) async {
        final handle = tester.ensureSemantics();
        await start(tester, locale);
        await openArea(tester, id);
        final seen = await walk(tester, 'screen-${id.name}');
        if (id == DestinationId.labs) {
          final groups = find.byWidgetPredicate(
            (w) =>
                w.key is ValueKey<String> &&
                RegExp(r'^lab-group-(?!name|rule|row)')
                    .hasMatch((w.key! as ValueKey<String>).value),
          );
          await reveal(tester, 'screen-labs', groups);
          final group = groups.first;
          await tapKey(
            tester,
            (tester.widget(group.first).key! as ValueKey<String>).value,
          );
          seen.addAll(await walk(tester, 'screen-lab-group'));
        }
        expect(seen, isEmpty, reason: seen.join('\n'));
        handle.dispose();
      });
    }

    testWidgets('$name, 320x640, 2×: Learn, the glossary, the body guide and '
        'How to keep every tappable row in the semantics tree', (tester) async {
      final handle = tester.ensureSemantics();
      await start(tester, locale);
      await openLearn(tester);
      final seen = await walk(tester, 'screen-learn');
      for (final (key, screen) in const [
        ('tool-glossary', 'screen-glossary'),
        ('tool-guide', 'screen-guide'),
        ('tool-howto', 'screen-howto'),
      ]) {
        await reveal(tester, 'screen-learn', find.byKey(ValueKey(key)));
        await tapKey(tester, key);
        seen.addAll(await walk(tester, screen));
        await _back(tester, screen);
      }
      expect(seen, isEmpty, reason: seen.join('\n'));
      handle.dispose();
    });

    testWidgets('$name, 320x640, 2×: Settings and About keep every tappable '
        'row in the semantics tree where it is drawn', (tester) async {
      final handle = tester.ensureSemantics();
      await start(tester, locale);
      await tapKey(tester, 'open-settings');
      final seen = await walk(tester, 'screen-settings');
      await _back(tester, 'screen-settings');
      await openAbout(tester);
      seen.addAll(await walk(tester, 'screen-about'));
      expect(seen, isEmpty, reason: seen.join('\n'));
      handle.dispose();
    });
  }
}
