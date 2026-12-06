// U056: the two field helpers U055 left with their own line limit, the
// vault gate's recovery-key group (2 lines: "4 characters, like K7QM") and
// the measurement sheet's (6 lines: the kind's own hint, "When" and
// "Note"), measured at 320x640, EN and TR, 1× and 2× text. Each helper:
// its words, not cut (`didExceedMaxLines` false), as tall as the whole
// text at its width, within the screen's width; the layout stable: the
// helper sits under its own field's box and above the next widget (no
// overlap), nothing overflows. In the test font every letter is one em
// wide, wider than in Roboto or the bundled fonts, so a helper takes more
// lines here than on a phone; real fonts were not measured. Synthetic data
// only.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/domain/records/health_record.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f006_vault_gate_test.dart' as gate;
import 'f007_measurements_test.dart' as m show settle, showAllMeasurements;
import 'i001_import_screen_test.dart' show small;
import 'u052_screen_save_states_test.dart' show byKey, tapKey;
import 'u054_refusal_said_again_test.dart' show startRig;

/// The helper [words] under the field [field] is laid out whole and in
/// place: under the field's box, above whatever follows the field.
void expectHelperWhole(
  WidgetTester tester,
  String field,
  String words,
  String why,
) {
  // A field draws its helper inside its own decorator.
  final inField = find.descendant(of: byKey(field), matching: find.text(words));
  expect(inField, findsOneWidget, reason: '$why: shown');
  final p = tester.renderObject<RenderParagraph>(
    find.descendant(of: inField, matching: find.byType(RichText)).first,
  );
  expect(p.text.toPlainText(), words, reason: why);
  expect(p.didExceedMaxLines, isFalse, reason: '$why: cut');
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
  expect(
    whole.computeLineMetrics().length,
    lessThan(20),
    reason: '$why: room left under the limit',
  );
  whole.dispose();
  final r = tester.getRect(inField);
  expect(r.left, greaterThanOrEqualTo(0), reason: '$why: start');
  expect(r.right, lessThanOrEqualTo(320.5), reason: '$why: end');
  // Under the field's text box, inside the field's own area: whatever
  // follows the field starts below the helper's last line.
  final box = tester.getRect(
    find.descendant(of: byKey(field), matching: find.byType(EditableText)),
  );
  expect(r.top, greaterThanOrEqualTo(box.bottom), reason: '$why: under box');
  final area = tester.getRect(byKey(field));
  expect(r.bottom, lessThanOrEqualTo(area.bottom + 0.5), reason: why);
  expect(tester.takeException(), isNull, reason: '$why: no overflow');
}

/// The first vertical scrolling view on screen (the gate's page, Today).
final down = find
    .byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    )
    .first;

/// Opens the entry sheet of [kind] from its tile on Today, scrolling to it
/// and opening "More measurements" first when it is listed there.
Future<void> openMeasurement(WidgetTester tester, RecordKind kind) async {
  final tile = byKey('measure-tile-${kind.code}');
  final today = find
      .descendant(
        of: byKey('screen-today'),
        matching: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
      )
      .first;
  await tester.scrollUntilVisible(
    find.byKey(const ValueKey('measurements-more')),
    100,
    scrollable: today,
  );
  await m.showAllMeasurements(tester);
  await tester.scrollUntilVisible(tile, 100, scrollable: today);
  await tapKey(tester, 'measure-tile-${kind.code}');
}

void main() {
  const langs = [
    (LanguageChoice.en, AppLang.en, null),
    (LanguageChoice.tr, AppLang.tr, Locale('tr')),
  ];
  const scales = [1.0, 2.0];

  // The vault gate: after the recovery key is written down, two of its
  // groups are typed back; each field's helper gives the form.
  for (final (_, lang, locale) in langs) {
    for (final scale in scales) {
      testWidgets('vault gate ${lang.name} 320x640 $scale×: the recovery key '
          'group helper is whole', (tester) async {
        final disk = gate.Disk();
        await gate.launch(tester, disk, locale: locale);
        await gate.type(tester, 'gate-passphrase', gate.pass);
        await gate.type(tester, 'gate-passphrase-confirm', gate.pass);
        await gate.tapKey(tester, 'gate-continue');
        await gate.tapKey(tester, 'gate-key-written');
        small(tester);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await m.settle(tester);
        final s = S(lang);
        final fields = find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith(
                'gate-confirm-group-',
              ),
        );
        final keys = <String>{};
        for (var i = 0; i < 2; i++) {
          final next = find.byWidgetPredicate(
            (w) =>
                w.key is ValueKey<String> &&
                (w.key! as ValueKey<String>).value.startsWith(
                  'gate-confirm-group-',
                ) &&
                !keys.contains((w.key! as ValueKey<String>).value),
          );
          for (var n = 0; n < 60 && next.evaluate().isEmpty; n++) {
            await tester.drag(down, const Offset(0, -100));
            await tester.pump();
          }
          await tester.ensureVisible(next.first);
          await tester.pump();
          final key =
              (tester.widget(next.first).key! as ValueKey<String>).value;
          keys.add(key);
          expectHelperWhole(tester, key, s.confirmGroupHint, key);
        }
        expect(fields, findsNWidgets(2));
      });
    }
  }

  // The measurement sheet: the kind's own hint under the value, and under
  // "More details" the "When" and "Note" helpers.
  const kinds = [
    RecordKind.height,
    RecordKind.bodyTemperature,
    RecordKind.oxygenSaturation,
    RecordKind.capillaryGlucose,
    RecordKind.bodyFatPercentage,
  ];
  for (final (choice, lang, _) in langs) {
    for (final scale in scales) {
      for (final kind in kinds) {
        testWidgets('measurement ${kind.code} ${lang.name} 320x640 $scale×: '
            'the helpers are whole', (tester) async {
          await startRig(tester, choice, textScale: scale);
          await openMeasurement(tester, kind);
          final s = S(lang);
          await tester.ensureVisible(byKey('measure-value'));
          await tester.pump();
          expectHelperWhole(
            tester,
            'measure-value',
            s.measurementHint(kind)!,
            '${kind.code} hint',
          );
          if (kind != RecordKind.capillaryGlucose) return;
          // Once is enough for the two helpers every kind shares.
          await tapKey(tester, 'measure-more');
          for (final (field, words) in [
            ('measure-when', s.whenHint),
            ('measure-context', s.contextHelp),
          ]) {
            await tester.ensureVisible(byKey(field));
            await tester.pump();
            expectHelperWhole(tester, field, words, field);
          }
        });
      }
    }
  }
}
