// Q017 (screen matrix after S004, U053–U056): a line that says a save did
// not land is kept in view, with its field where both fit, and its place
// in the semantics tree is where it is drawn.
//
// Found by the Chromium screen matrix at 320x640:
// - A Timeline correction's refusal of a finger-prick glucose (a long
//   sheet: Save correction at its end) was brought into view a frame after
//   it appeared, and then the value field above it shrank when its helper
//   text finished fading out (InputDecorator, 167 ms): the line moved back
//   out of the view, 36 dp of it left, and its field above the view.
// - The line under "Entered in error" (and a plan's line after "Stop this
//   plan?") joined the semantics tree only once the dialog had gone, with
//   a stale place: its node lay 84 dp below the drawn line, cut by the
//   window to 16 dp, so a screen reader was handed a sliver.
//
// Each case below fails on the code before Q017. Synthetic data only.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/application/heartbeat_service.dart'
    show MeasurementInput;
import 'package:human_health_os/src/domain/records/health_record.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';
import 'package:human_health_os/src/navigation/destinations.dart';
import 'package:human_health_os/src/presentation/widgets/whole_label_field.dart';

import 'u052_review_medications_test.dart' show seed, tapPrefix;
import 'u052_screen_save_states_test.dart' show byKey, openArea, tapKey, tapOn;
import 'u054_refusal_said_again_test.dart';

/// [n]'s box on the screen, through every transform above it.
Rect semanticsRect(SemanticsNode n) {
  var r = n.rect;
  for (SemanticsNode? p = n; p != null; p = p.parent) {
    final t = p.transform;
    if (t != null) r = MatrixUtils.transformRect(t, r);
  }
  return r;
}

/// The one live-region node that says [words]: on the screen where its
/// text [key] is drawn, and not hidden.
void expectSemanticsWhereDrawn(
  WidgetTester tester,
  String key,
  String words,
  String why,
) {
  final found = <SemanticsNode>[];
  bool visit(SemanticsNode n) {
    final d = n.getSemanticsData();
    if (d.flagsCollection.isLiveRegion && d.label.contains(words)) found.add(n);
    n.visitChildren(visit);
    return true;
  }

  for (final view in tester.binding.renderViews) {
    final root = view.owner?.semanticsOwner?.rootSemanticsNode;
    if (root != null) visit(root);
  }
  expect(found, hasLength(1), reason: '$why: one node');
  final node = found.single;
  expect(
    node.getSemanticsData().flagsCollection.isHidden,
    isFalse,
    reason: '$why: not hidden',
  );
  final drawn = tester.getRect(byKey(key));
  final said = semanticsRect(node);
  // The node holds the drawn text and at most its line's padding (4 dp
  // above a FieldRefusal) around it.
  expect(
    said.top <= drawn.top + 1 &&
        said.bottom >= drawn.bottom - 1 &&
        said.top >= drawn.top - 8 &&
        said.bottom <= drawn.bottom + 8,
    isTrue,
    reason: '$why: semantics $said, drawn $drawn',
  );
}

/// The view of [f]'s nearest scrolling ancestor.
Rect viewOf(WidgetTester tester, Finder f) => tester.getRect(
  find.ancestor(of: f, matching: find.byType(Scrollable)).first,
);

/// The whole field around the text box [key]: its label (drawn above the
/// box when it does not fit in it) and the box.
Finder fieldOf(String key) =>
    find.ancestor(of: byKey(key), matching: find.byType(WholeLabelField)).first;

/// Frames for [ms] milliseconds, 16 ms apart.
Future<void> frames(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

const langs = [
  (LanguageChoice.en, AppLang.en),
  (LanguageChoice.tr, AppLang.tr),
];

void main() {
  for (final (choice, lang) in langs) {
    final s = S(lang);
    for (final scale in const [1.0, 2.0]) {
      testWidgets(
        'a correction of a glucose refused at the end of its sheet stays in '
        'view with its field (${lang.name}, ${scale}x)',
        (tester) async {
          final handle = tester.ensureSemantics();
          final rig = await startRig(tester, choice, textScale: scale);
          final glucose = (await tester.runAsync(
            () => rig.services.heartbeat.recordMeasurement(
              profileId: rig.services.self.id,
              kind: RecordKind.capillaryGlucose,
              input: const MeasurementInput(value: '6', unit: 'mmol/L'),
            ),
          ))!;
          await openArea(tester, DestinationId.timeline);
          await tapOn(
            tester,
            'screen-timeline',
            'timeline-entry-${glucose.id}',
          );
          await tapKey(tester, 'action-correct-${glucose.id}');
          await tester.enterText(byKey('correct-input'), '6.5');
          await tester.pump();
          // As a person reaches Save correction: at the sheet's end.
          await tester.ensureVisible(byKey('correct-save'));
          await tester.pumpAndSettle();
          rig.slots.fill();
          await tester.tap(byKey('correct-save'));
          await frames(tester, 700);
          final line = byKey('correct-error');
          expect(
            (tester.widget<Text>(line)).data,
            s.inputError('VAULT_WRITE_FAILED'),
          );
          final view = viewOf(tester, line);
          final r = tester.getRect(line);
          expect(
            r.top,
            greaterThanOrEqualTo(view.top - 0.5),
            reason: 'line $r, view $view: its start',
          );
          if (r.height <= view.height) {
            expect(
              r.bottom,
              lessThanOrEqualTo(view.bottom + 0.5),
              reason: 'line $r, view $view: its end',
            );
          }
          // Its field: the line's companion, wholly in view where both fit.
          final field = tester.getRect(fieldOf('correct-input'));
          if (r.bottom - field.top <= view.height) {
            expect(
              field.top,
              greaterThanOrEqualTo(view.top - 0.5),
              reason: 'field $field, view $view',
            );
          }
          expectSemanticsWhereDrawn(
            tester,
            'correct-error',
            s.inputError('VAULT_WRITE_FAILED'),
            'correction',
          );
          handle.dispose();
        },
      );
    }

    // Found by the screen matrix at 2× text: Save correction pressed with
    // nothing changed answered "Nothing to change." under the value field,
    // 1,000 px above Save, and nothing brought it into view (the entry
    // sheets' fields do it, G-73; the correction did not): Save seemed to
    // do nothing.
    for (final scale in const [1.0, 2.0]) {
      testWidgets(
        'a correction\'s field error is brought into view with its field '
        '(${lang.name}, ${scale}x)',
        (tester) async {
          final rig = await startRig(tester, choice, textScale: scale);
          final glucose = (await tester.runAsync(
            () => rig.services.heartbeat.recordMeasurement(
              profileId: rig.services.self.id,
              kind: RecordKind.capillaryGlucose,
              input: const MeasurementInput(value: '6', unit: 'mmol/L'),
            ),
          ))!;
          await openArea(tester, DestinationId.timeline);
          await tapOn(
            tester,
            'screen-timeline',
            'timeline-entry-${glucose.id}',
          );
          await tapKey(tester, 'action-correct-${glucose.id}');
          // Nothing typed: the value as stored.
          await tester.ensureVisible(byKey('correct-save'));
          await tester.pumpAndSettle();
          await tester.tap(byKey('correct-save'));
          await tester.pumpAndSettle();
          final words = s.inputError('NO_CHANGE');
          final error = find.text(words);
          expect(error, findsOneWidget);
          final view = viewOf(tester, error);
          final r = tester.getRect(error);
          expect(
            r.top >= view.top - 0.5 && r.bottom <= view.bottom + 0.5,
            isTrue,
            reason: 'error $r, view $view',
          );
          // The text box itself (its name may be drawn above it, G-73
          // brings the box into view).
          final field = tester.getRect(byKey('correct-input'));
          expect(
            field.top,
            greaterThanOrEqualTo(view.top - 0.5),
            reason: 'field $field, view $view',
          );
          final focused = FocusManager.instance.primaryFocus?.context;
          expect(
            focused != null &&
                find
                    .ancestor(
                      of: find.byElementPredicate((e) => e == focused),
                      matching: byKey('correct-input'),
                    )
                    .evaluate()
                    .isNotEmpty,
            isTrue,
            reason: 'the value field has focus',
          );
        },
      );
    }

    testWidgets(
      'the weight card shows its field with its refusal (${lang.name})',
      (tester) async {
        final handle = tester.ensureSemantics();
        final rig = await startRig(tester, choice);
        await tester.enterText(byKey('weight-input'), '70');
        await tester.pump();
        rig.slots.fill();
        await tester.ensureVisible(byKey('weight-save'));
        await tester.pumpAndSettle();
        // Scrolled on, so the field is above the view and the line below.
        final page = find
            .descendant(
              of: byKey('screen-today'),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.drag(page, const Offset(0, -300));
        await tester.pumpAndSettle();
        tester.widget<ButtonStyleButton>(byKey('weight-save')).onPressed!();
        await frames(tester, 700);
        final view = viewOf(tester, byKey('weight-error'));
        final field = tester.getRect(fieldOf('weight-input'));
        final line = tester.getRect(byKey('weight-error'));
        expect(line.bottom, lessThanOrEqualTo(view.bottom + 0.5));
        expect(
          field.top,
          greaterThanOrEqualTo(view.top - 0.5),
          reason: 'field $field, line $line, view $view',
        );
        expectSemanticsWhereDrawn(
          tester,
          'weight-error',
          s.inputError('VAULT_WRITE_FAILED'),
          'weight',
        );
        handle.dispose();
      },
    );

    testWidgets(
      '"Entered in error" refused: the line is in the semantics tree where '
      'it is drawn once the dialog has gone (${lang.name})',
      (tester) async {
        final handle = tester.ensureSemantics();
        final rig = await startRig(tester, choice);
        await openTimelineEntry(tester, rig);
        await tapKey(tester, 'action-error-${rig.weightId}');
        rig.slots.fill();
        await tester.tap(byKey('confirm-entered_in_error'));
        await frames(tester, 700);
        expectSemanticsWhereDrawn(
          tester,
          'timeline-error',
          s.inputError('VAULT_WRITE_FAILED'),
          'entered in error',
        );
        handle.dispose();
      },
    );

    // Found by the screen matrix at 2× text: the Medications page is a
    // lazy list, so a plan's card scrolled far enough away is dropped and
    // built afresh when scrolled back to. Its refusal line was then "shown"
    // again and pulled the page to itself: scrolling toward the item above
    // it jumped the page down to the line, and "I took it" on the new item
    // could not be reached. U057: a sheet opened over the page now clears
    // the line (`ClearsWhenCovered`), so the items above it are added
    // before the refusal; the line is still built afresh when scrolled
    // back to from the top.
    testWidgets(
      'a refusal line built again by a lazy list does not move the page '
      '(${lang.name}, 2x)',
      (tester) async {
        final rig = await startRig(tester, choice, textScale: 2);
        await seed(tester, plan: true);
        ScrollableState listOf() => tester.state<ScrollableState>(
          find
              .descendant(
                of: byKey('screen-medications'),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        for (final name in const ['Synthetic tablet B', 'Synthetic tablet C']) {
          listOf().position.jumpTo(0);
          await tester.pumpAndSettle();
          await tapPrefix(tester, 'meds-add');
          await tester.enterText(byKey('meds-name'), name);
          await tapKey(tester, 'meds-item-save');
        }
        rig.slots.fill();
        await tapPrefix(tester, 'meds-pause-');
        await frames(tester, 700);
        expect(byKey('meds-state-error'), findsOneWidget);
        rig.slots.quota = null;
        final list = listOf();
        final line = find.byKey(
          const ValueKey('meds-state-error'),
          skipOffstage: false,
        );
        Future<void> jump(double to) async {
          list.position.jumpTo(to);
          await tester.pump();
          await frames(tester, 100);
        }

        // To the top, far from the line (on the code before Q017 its card
        // was dropped there: the items added above it had moved it), then
        // back down toward it in steps, as a person scrolls: the page
        // stays where each step put it, up to the line and past it.
        await jump(0);
        final view = viewOf(tester, byKey('screen-medications'));
        var reached = false;
        var past = 0;
        for (var i = 0; i < 400 && past < 10; i++) {
          final want = list.position.pixels + 60;
          if (want > list.position.maxScrollExtent) break;
          await jump(want);
          expect(
            list.position.pixels,
            moreOrLessEquals(want, epsilon: 0.5),
            reason: 'step $i: the page moved by itself',
          );
          if (line.evaluate().isNotEmpty &&
              tester.getRect(line).top < view.bottom) {
            reached = true;
          }
          if (reached) past++;
        }
        expect(reached, isTrue, reason: 'the line was scrolled to');
      },
    );

    testWidgets(
      '"Stop this plan?" refused: the plan\'s line is in the semantics tree '
      'where it is drawn once the dialog has gone (${lang.name})',
      (tester) async {
        final handle = tester.ensureSemantics();
        final rig = await startRig(tester, choice);
        await seed(tester, plan: true);
        await tapPrefix(tester, 'meds-stop-');
        rig.slots.fill();
        await tester.tap(byKey('meds-stop-confirm'));
        await frames(tester, 700);
        expectSemanticsWhereDrawn(
          tester,
          'meds-state-error',
          s.inputError('VAULT_WRITE_FAILED'),
          'stop',
        );
        handle.dispose();
      },
    );
  }
}
