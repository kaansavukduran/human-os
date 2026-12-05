// Q015 (by eye, OpenDyslexic at 2× text on a 320 dp phone): the title
// "Conditions and symptoms" broke as "sympto- / ms". "symptoms" has no
// vowel before its consonants but its "y", so it had no syllable break and
// broke between letters, two letters left on the last line. A "y" after a
// consonant now counts as the vowel before a break: "symp- / toms". TR is
// the control: "Durumlar ve belirtiler" breaks as before ("belirti- /
// ler"); a Turkish "y" always follows a vowel.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/l10n/strings.dart';
import 'package:human_health_os/src/presentation/widgets/whole_words.dart';

const _style = TextStyle(fontSize: 14);

double _width(String text, double scale) {
  final p = TextPainter(
    text: TextSpan(text: text, style: _style),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.linear(scale),
    maxLines: 1,
  )..layout();
  final w = p.width;
  p.dispose();
  return w;
}

void main() {
  for (final lang in AppLang.values) {
    final s = S(lang);
    testWidgets('${lang.name}: the area title\'s last word breaks between '
        'syllables at the floor', (tester) async {
      final title = s.condTitle;
      final word = title.split(' ').last;
      // TR "belirtiler": "belirti-" / "ler"; EN "symptoms": "symp-" /
      // "toms" (before: "sympto-" / "ms").
      final (first, rest) = lang == AppLang.tr
          ? ('belirti-', 'ler')
          : ('symp-', 'toms');
      // Room for all but the last two letters and a hyphen: a break
      // between letters would leave two letters on the last line.
      final width = _width('${word.substring(0, word.length - 2)}-', 1.6) + 1;
      expect(_width(word, 1.6), greaterThan(width));
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(2),
          ),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: WholeWordText(word, style: _style),
              ),
            ),
          ),
        ),
      );
      final text = tester.widget<Text>(find.byType(Text));
      expect(text.textScaler!.scale(14), closeTo(14 * 2 * wordFloor, 0.01));
      expect(text.data, '$first\n$rest');
      expect(text.semanticsLabel, word);
    });
  }
}
