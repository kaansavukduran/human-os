// U054 review: where the store's refusal is drawn under the weight card's
// field and under a Timeline correction's field. Since the review it is a
// line of its own under the field (not the field's `InputDecoration.error`,
// whose fade rebuilt it as a new live region); it must stay where and as
// it was. Expected: the line's place relative to its field's top left
// corner and its size, measured on e1b1f5e (the refusal as the field's
// error, itself measured identical to the older `errorText`), EN and TR at
// 1× and 2× text on 320x640; the field error style of the theme
// (`bodySmall` in the scheme's error colour) at the screen's text size.
// Since U055 the line wraps in full, with no line limit and no ellipsis:
// the weight card's heights below were measured at U055 (on e1b1f5e it was
// cut after 3 lines, 48 dp at 1× and 96 dp at 2×, hiding "Nothing was
// written"); a correction's were never cut (at most 15 of its then 20
// lines) and are unchanged. Synthetic data.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f007_measurements_test.dart' show settle;
import 'u052_screen_save_states_test.dart' show byKey;
import 'u054_refusal_said_again_test.dart';

typedef Box = ({double dx, double dy, double w, double h});

/// Measured on e1b1f5e, the weight card's heights at U055: (screen,
/// language, text scale) → the refusal's offset from its field's top left
/// corner and its size.
/// The field is 248 dp wide on the weight card and 288 dp in a correction;
/// the line starts 16 dp in (the field's 12 dp padding and 4 dp gap) and
/// 4 dp under the field's box, which is 56 dp high at 1× and 80 dp at 2×.
/// The test font draws every letter one em wide, so the weight card's
/// refusal takes 8 lines at 1× and 19 (EN) or 15 (TR) at 2×.
final expected = <(String, AppLang, double), Box>{
  ('weight', AppLang.en, 1.0): (dx: 16, dy: 60, w: 216, h: 128),
  ('weight', AppLang.en, 2.0): (dx: 16, dy: 84, w: 216, h: 608),
  ('weight', AppLang.tr, 1.0): (dx: 16, dy: 60, w: 216, h: 128),
  ('weight', AppLang.tr, 2.0): (dx: 16, dy: 84, w: 216, h: 480),
  ('timeline correction', AppLang.en, 1.0): (dx: 16, dy: 60, w: 256, h: 112),
  ('timeline correction', AppLang.en, 2.0): (dx: 16, dy: 84, w: 256, h: 480),
  ('timeline correction', AppLang.tr, 1.0): (dx: 16, dy: 60, w: 256, h: 112),
  ('timeline correction', AppLang.tr, 2.0): (dx: 16, dy: 84, w: 256, h: 416),
};

void main() {
  const langs = [
    (LanguageChoice.en, AppLang.en),
    (LanguageChoice.tr, AppLang.tr),
  ];
  final cases = [
    ('weight', 'weight-input'),
    ('timeline correction', 'correct-input'),
  ];
  for (final (name, field) in cases) {
    final screen = screens.firstWhere((s) => s.name == name);
    for (final (choice, lang) in langs) {
      for (final scale in const [1.0, 2.0]) {
        testWidgets(
          '$name ${lang.name} ${scale.toStringAsFixed(0)}×: the store\'s '
          'refusal is drawn where and as it was',
          (tester) async {
            final rig = await startRig(tester, choice, textScale: scale);
            await screen.open(tester, rig);
            await screen.fill?.call(tester);
            screen.refuse(rig);
            await screen.press(tester, rig);
            await settle(tester);

            final line = byKey(screen.error);
            expect(
              tester.widget<Text>(line).data,
              screen.words(S(lang)),
              reason: 'the refusal is shown',
            );
            final at =
                tester.getTopLeft(line) - tester.getTopLeft(byKey(field));
            final size = tester.getSize(line);
            final got = (dx: at.dx, dy: at.dy, w: size.width, h: size.height);
            final want = expected[(name, lang, scale)];
            expect(want, isNotNull, reason: 'a measured value');
            expect(got.dx, moreOrLessEquals(want!.dx), reason: 'start');
            expect(got.dy, moreOrLessEquals(want.dy), reason: 'top');
            expect(got.w, moreOrLessEquals(want.w), reason: 'width');
            expect(got.h, moreOrLessEquals(want.h), reason: 'height');

            final p = tester.renderObject<RenderParagraph>(
              find.descendant(of: line, matching: find.byType(RichText)),
            );
            expect(p.maxLines, isNull, reason: 'no line limit (U055)');
            expect(p.overflow, TextOverflow.clip, reason: 'no ellipsis');
            expect(p.didExceedMaxLines, isFalse, reason: 'laid out whole');
            expect(p.textAlign, TextAlign.start, reason: 'alignment');
            final context = tester.element(line);
            final theme = Theme.of(context);
            final style = p.text.style!;
            final error = theme.textTheme.bodySmall!;
            expect(style.color, theme.colorScheme.error, reason: 'colour');
            expect(style.fontSize, error.fontSize, reason: 'size');
            expect(style.height, error.height, reason: 'line height');
            expect(style.fontWeight, error.fontWeight, reason: 'weight');
            expect(style.letterSpacing, error.letterSpacing, reason: 'spacing');
            expect(style.fontFamily, error.fontFamily, reason: 'family');
            expect(
              p.textScaler,
              MediaQuery.textScalerOf(context),
              reason: 'the screen\'s text size',
            );
            await tester.pumpWidget(const SizedBox());
          },
        );
      }
    }
  }
}
