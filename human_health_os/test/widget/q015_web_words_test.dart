// Q015: two faults of U051's word rule that show only in the web build
// (the Chromium screen matrix, About at 2× text on a 320 dp phone), EN
// and TR. Both pass on the Dart VM with the old code too, where the
// engine and `toLowerCase` behave differently; they fail on the old code
// when run in a browser:
//   flutter test --platform chrome test/widget/q015_web_words_test.dart
// 1. A word that needs a line of its own was taken for a broken one: the
//    web engine names the line before when asked at the word's first
//    offset, so the text was drawn smaller than it had to be ("bilinmiyor"
//    shrank to share a line with the probe's "a ").
// 2. On the web "İ".toLowerCase() is "i" plus a combining dot, so "İ" was
//    not a vowel and a capital Turkish word broke between letters
//    ("GELİŞTİR-ME") instead of between syllables ("GELİŞ-TİRME").
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/config/app_config.dart' show BuildProfile;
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

Future<Text> _draw(WidgetTester tester, String data, double width) async {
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
            child: WholeWordText(data, style: _style),
          ),
        ),
      ),
    ),
  );
  return tester.widget<Text>(find.byType(Text));
}

void main() {
  for (final lang in AppLang.values) {
    final s = S(lang);

    testWidgets('${lang.name}: a word on a line of its own keeps the '
        'person\'s size (2×)', (tester) async {
      // "Version unknown" / "Sürüm bilinmiyor": the value fits the line
      // alone, with a little room, but not after the key, nor after "a ".
      final key = s.version;
      final value = s.buildFact('unknown');
      final width = _width(value, 2) + 4;
      expect(_width('$key $value', 2), greaterThan(width));
      expect(_width('a $value', 2), greaterThan(width));
      final text = await _draw(tester, '$key $value', width);
      expect(text.data, '$key $value', reason: 'nothing added');
      expect(
        text.textScaler!.scale(14),
        28,
        reason: 'the person\'s own size: "$value" fits its line whole',
      );
    });

    testWidgets('${lang.name}: a capital word below the floor breaks '
        'between syllables', (tester) async {
      // "DEVELOPMENT" / "GELİŞTİRME", the build profile in About: wider
      // than the line at 0.8 of 2×, so it breaks with a hyphen.
      final word = s.profileName(BuildProfile.development);
      // [room]: two letters past the last syllable break that fits, so a
      // break between letters would land elsewhere ("GELİŞTİ-" / "RME").
      final (first, rest, room) = lang == AppLang.tr
          ? ('GELİŞ-', 'TİRME', 'GELİŞTİ-')
          : ('DEVELOP-', 'MENT', 'DEVELOPM-');
      final width = _width(room, 1.6) + 1;
      expect(_width(word, 1.6), greaterThan(width));
      // One letter more does not fit.
      expect(
        _width('${word.substring(0, room.length)}-', 1.6),
        greaterThan(width),
      );
      final text = await _draw(tester, word, width);
      expect(text.textScaler!.scale(14), closeTo(14 * 2 * wordFloor, 0.01));
      expect(text.data, '$first\n$rest');
      expect(text.semanticsLabel, word, reason: 'read as written');
    });
  }
}
