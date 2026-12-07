// Q017 review: the discovery card's rows ("Open Settings" / "Ayarları aç",
// the glossary and the how-to) are in the semantics tree where they are
// drawn, at 2× text on a 320x640 phone.
//
// The Q017 screen matrix saw "Ayarları aç" only 17–27 px tall (touch_targets
// FAIL, 2× TR). In the widget tree the cause is not the web engine: the card
// was its own semantics container, and at 2× (one card taller than the
// view) its three rows were dropped from the semantics tree while the card
// was partly scrolled in, and never added back when scrolled into view
// (their nodes kept a stale clip, a negative height). A screen reader could
// not reach them. The card no longer groups its children into one node; each
// row is a node of the page's list, as the tool rows above it are. Fails on
// the code before this fix (2×; TR and EN). Synthetic data only.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';

import 'q017_refusal_in_view_test.dart' show semanticsRect;
import 'u052_screen_save_states_test.dart' show byKey;
import 'u054_refusal_said_again_test.dart';

/// Whether [n] hangs from the root of the semantics tree.
bool inTree(SemanticsNode n) {
  var p = n;
  while (p.parent != null) {
    p = p.parent!;
  }
  return p.id == 0 && p.attached;
}

void main() {
  for (final language in [LanguageChoice.en, LanguageChoice.tr]) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets('the discovery rows are in the semantics tree where they '
          'are drawn (${language.name}, ${scale}x)', (tester) async {
        final handle = tester.ensureSemantics();
        await startRig(tester, language, textScale: scale);
        final page = find
            .descendant(
              of: byKey('screen-today'),
              matching: find.byType(Scrollable),
            )
            .first;
        final position = tester.state<ScrollableState>(page).position;
        for (final key in const [
          'discovery-settings',
          'discovery-glossary',
          'discovery-howTo',
          'discovery-hide',
        ]) {
          final row = find.byKey(ValueKey(key), skipOffstage: false);
          // From the top down in 40 px steps, as a person scrolls, until
          // the row's middle reaches the middle of the view.
          position.jumpTo(0);
          await tester.pumpAndSettle();
          while (row.evaluate().isEmpty ||
              tester.getRect(row).center.dy > 320) {
            if (position.pixels >= position.maxScrollExtent) break;
            position.jumpTo(
              (position.pixels + 40).clamp(0, position.maxScrollExtent),
            );
            await tester.pump();
          }
          final drawn = tester.getRect(row);
          final node = tester.getSemantics(row);
          expect(inTree(node), isTrue, reason: '$key: in the tree');
          final said = semanticsRect(node);
          final view = tester.getRect(page);
          final seen = drawn.intersect(view);
          expect(
            (said.top - seen.top).abs() <= 1 &&
                (said.bottom - seen.bottom).abs() <= 1,
            isTrue,
            reason: '$key: semantics $said, drawn $drawn in view $view',
          );
          expect(said.height, greaterThanOrEqualTo(48), reason: key);
        }
        handle.dispose();
      });
    }
  }
}
