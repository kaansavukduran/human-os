// Q012 (screen matrix, by eye): the interface-scale note in Settings ended
// "Text size below is independent." / "Aşağıdaki yazı boyutu ayarı
// bağımsızdır.", but since U038 the text-size section comes before the
// interface scale (the most used first), so the setting it points to is
// above it. A person new to the page looks below and finds fonts and
// units. The note now says "above" / "Yukarıdaki". The test reads where
// the two are drawn and checks that the note's word matches. EN and TR.
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f007_measurements_test.dart' show tapKey;
import 'u005_settings_test.dart' show launchWith;

void main() {
  for (final (choice, lang, above, below) in const [
    (LanguageChoice.en, AppLang.en, 'above', 'below'),
    (LanguageChoice.tr, AppLang.tr, 'Yukarıdaki', 'Aşağıdaki'),
  ]) {
    testWidgets('${lang.name}: the scale note points to the text size '
        'setting where it is drawn', (tester) async {
      final s = S(lang);
      await launchWith(tester, initial: AppearanceSettings(language: choice));
      await tapKey(tester, 'open-settings');
      final title = find.text(s.settingsTextSize);
      final note = find.text(s.interfaceScaleNote);
      expect(title, findsOneWidget);
      expect(note, findsOneWidget);
      final titleTop = tester.getRect(title).top;
      final noteTop = tester.getRect(note).top;
      // The order of U038: text size first, the interface scale after it.
      expect(titleTop, lessThan(noteTop));
      final said = s.interfaceScaleNote;
      expect(said, contains(above));
      expect(said, isNot(contains(below)));
      expect(tester.takeException(), isNull);
    });
  }
}
