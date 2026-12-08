// U058: two controls a screen reader could find but not press, found by
// the stricter Q018 control check (a control's node must carry the
// control's own action, not be a node around it). Each gives its words in
// a `Semantics(button: true, excludeSemantics: true)`, which left out the
// button's tap with its words: the node said "button" and had nothing to
// press. Now that node carries the tap.
//
// 1. Settings, the accent colour swatches (Blue, Green, …).
// 2. The number pad's keys (the weight card's, opened with "Show number
//    pad"; the same pad as the measurement sheets').
//
// Each case presses the node as a screen reader does (the semantics tap
// action) and checks what changed. Both fail on the code before U058.
// Synthetic data only. EN and TR at 320x640.
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';

import 'u052_screen_save_states_test.dart' show byKey, tapKey;
import 'u054_refusal_said_again_test.dart' show startRig;
import 'u057_covered_line_test.dart' show scrollTo;

/// The node a screen reader is given for the control under [control].
SemanticsNode nodeOf(WidgetTester tester, Finder control) {
  final node = tester.getSemantics(control);
  expect(node.getSemanticsData().flagsCollection.isButton, isTrue);
  return node;
}

/// Presses [node] as a screen reader does (double tap, Enter).
Future<void> pressAsScreenReader(
  WidgetTester tester,
  SemanticsNode node,
) async {
  expect(
    node.getSemanticsData().hasAction(SemanticsAction.tap),
    isTrue,
    reason: 'the node "${node.label}" says button but has no tap',
  );
  node.owner!.performAction(node.id, SemanticsAction.tap);
  await tester.pumpAndSettle();
}

void main() {
  for (final choice in [LanguageChoice.en, LanguageChoice.tr]) {
    final lang = choice.name;

    testWidgets('$lang: an accent swatch in Settings can be pressed with a '
        'screen reader', (tester) async {
      final semantics = tester.ensureSemantics();
      await startRig(tester, choice);
      await tapKey(tester, 'open-settings');
      final green = byKey('set-accent-${AccentChoice.green.name}');
      await tester.ensureVisible(green);
      await tester.pumpAndSettle();
      expect(
        nodeOf(tester, green).getSemanticsData().flagsCollection.isSelected,
        isNot(Tristate.isTrue),
        reason: 'green is not the accent yet',
      );
      await pressAsScreenReader(tester, nodeOf(tester, green));
      expect(
        nodeOf(tester, green).getSemanticsData().flagsCollection.isSelected,
        Tristate.isTrue,
        reason: 'green is now the accent',
      );
      await tester.pumpWidget(const SizedBox());
      semantics.dispose();
    });

    testWidgets('$lang: the number pad\'s keys can be pressed with a screen '
        'reader', (tester) async {
      final semantics = tester.ensureSemantics();
      await startRig(tester, choice);
      await scrollTo(tester, 'screen-today', 'weight-pad-toggle');
      await tapKey(tester, 'weight-pad-toggle');
      for (final k in ['7', '1', 'dec', '5', 'del', '4']) {
        final key = find.descendant(
          of: byKey('wpad-$k'),
          matching: find.byType(OutlinedButton),
        );
        await tester.ensureVisible(key);
        await tester.pumpAndSettle();
        await pressAsScreenReader(tester, nodeOf(tester, key));
      }
      final typed = tester.widget<TextField>(byKey('weight-input'));
      expect(
        typed.controller!.text,
        choice == LanguageChoice.tr ? '71,4' : '71.4',
      );
      await tester.pumpWidget(const SizedBox());
      semantics.dispose();
    });
  }
}
