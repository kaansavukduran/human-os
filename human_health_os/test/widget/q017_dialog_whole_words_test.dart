// Q017 (screen matrix after S004, U053–U056): a dialog's title,
// explanation and buttons wrap between words, never inside one.
//
// Found by the Chromium screen matrix at 320x640 and 2× text: an
// [AlertDialog] sizes itself by its children's intrinsic widths, so its
// texts were plain [Text], and a word wider than the dialog's ~192 dp text
// width ("işaretlensin" in "Yanlışlıkla girildi olarak işaretlensin mi?")
// broke inside it. They are now [WholeWordText], which answers the
// dialog's intrinsic sizes as a plain text would (`TextIntrinsics`).
//
// "Entered in error" (Timeline), "Stop this plan?" (Medications) and
// "Start a new vault?" (the vault gate, which the web build does not
// show), EN and TR, at 320x640 and 2× text, in the bundled reading font.
// Each fails on the code before Q017. Synthetic data only.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/domain/records/health_record.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f006_vault_gate_test.dart' as gate;
import 'f007_measurements_test.dart' show settle;
import 'i001_import_screen_test.dart' show small;
import 'u048_genetics_clinvar_new_file_test.dart' show loadBundledFonts;
import 'u052_review_medications_test.dart' show seed, tapPrefix;
import 'u052_screen_save_states_test.dart' show byKey, tapKey;
import 'u054_refusal_said_again_test.dart';

/// The places where [p] breaks a line inside a word, as "left|right": a
/// character drawn left of the one before it, with no space or break
/// point between them and no hyphen (a word's own, or one the layout
/// added) before the break (as in U051's tiles check).
List<String> innerBreaks(RenderParagraph p) {
  final text = p.text.toPlainText();
  double? left(int i) => p
      .getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1))
      .map((b) => b.left)
      .firstOrNull;
  final out = <String>[];
  for (var i = 0; i + 1 < text.length; i++) {
    final a = text[i], b = text[i + 1];
    if (a.trim().isEmpty || b.trim().isEmpty) continue;
    const marks = '​⁠';
    if (marks.contains(a) || marks.contains(b) || '-/'.contains(a)) {
      continue;
    }
    final la = left(i), lb = left(i + 1);
    if (la == null || lb == null) continue;
    if (lb < la - 0.5) {
      out.add(
        '${text.substring((i - 10).clamp(0, i), i + 1)}|'
        '${text.substring(i + 1, (i + 11).clamp(0, text.length))}',
      );
    }
  }
  return out;
}

/// The open dialog's texts [want] are each drawn, and none breaks inside a
/// word; nothing overflows.
void expectDialogWhole(WidgetTester tester, List<String> want, String why) {
  final dialog = find.byType(AlertDialog);
  expect(dialog, findsOneWidget, reason: why);
  final paragraphs = find
      .descendant(of: dialog, matching: find.byType(RichText))
      .evaluate()
      .map((e) => e.renderObject! as RenderParagraph)
      .toList();
  String flat(String t) =>
      t.replaceAll(RegExp('[­​⁠]'), '').replaceAll('-\n', '');
  final drawn = [for (final p in paragraphs) flat(p.text.toPlainText())];
  for (final t in want) {
    expect(
      drawn.any((d) => d.replaceAll('\n', ' ').contains(t)),
      isTrue,
      reason: '$why: "$t" drawn, in $drawn',
    );
  }
  final broken = [for (final p in paragraphs) ...innerBreaks(p)];
  expect(broken, isEmpty, reason: '$why: broken inside a word');
  expect(tester.takeException(), isNull, reason: why);
}

const langs = [
  (LanguageChoice.en, AppLang.en),
  (LanguageChoice.tr, AppLang.tr),
];

void main() {
  for (final (choice, lang) in langs) {
    final s = S(lang);

    testWidgets('"Entered in error" wraps between words (${lang.name}, '
        '320x640, 2x)', (tester) async {
      await tester.runAsync(loadBundledFonts);
      final rig = await startRig(tester, choice, textScale: 2);
      await openTimelineEntry(tester, rig);
      await tapKey(tester, 'action-error-${rig.weightId}');
      expectDialogWhole(tester, [
        s.amendTitle(AmendReason.enteredInError),
        s.amendExplain(AmendReason.enteredInError),
        s.amendAction(AmendReason.enteredInError),
        s.cancel,
      ], 'entered in error');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('"Stop this plan?" wraps between words (${lang.name}, '
        '320x640, 2x)', (tester) async {
      await tester.runAsync(loadBundledFonts);
      await startRig(tester, choice, textScale: 2);
      await seed(tester, plan: true);
      await tapPrefix(tester, 'meds-stop-');
      expectDialogWhole(tester, [
        s.medsStopConfirmTitle,
        s.medsStopConfirmBody,
        s.medsStop,
        s.cancel,
      ], 'stop');
      await tester.pumpWidget(const SizedBox());
    });

    // The explanation named a "Resume" ("Sürdür") the plan does not offer;
    // it names the button that brings a stopped plan back (Q017).
    testWidgets('"Stop this plan?" names the button that brings the plan '
        'back (${lang.name})', (tester) async {
      await startRig(tester, choice);
      await seed(tester, plan: true);
      await tapPrefix(tester, 'meds-stop-');
      expect(s.medsStopConfirmBody, contains(s.medsResume));
      await tapKey(tester, 'meds-stop-confirm');
      await tester.pumpAndSettle();
      expect(find.text(s.medsResume), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('"Start a new vault?" wraps between words (${lang.name}, '
        '320x640, 2x)', (tester) async {
      await tester.runAsync(loadBundledFonts);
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
      expectDialogWhole(tester, [
        s.startNewTitle,
        s.startNewBody,
        s.startNewVault,
        s.cancel,
      ], 'start a new vault');
      await tester.pumpWidget(const SizedBox());
    });
  }
}
