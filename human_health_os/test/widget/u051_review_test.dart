// U051 independent review.
// 1. Turkish capitals (İ, I, Ö, Ç, Ş, Ğ) break between syllables as the
//    small letters do (checked, kept as a regression test).
// 2. A code in prose (a site address) or a file name was given its break
//    points, and then a letters-only part of it ("phytochem.") was
//    hyphenated as if it were a word, adding a hyphen that is not in the
//    code. A code is never hyphenated (DESIGN U051 rows 1 and 3).
// 3. The search for a size stops at the floor: same result.
// In the test font every letter is as wide as the font size (10 px here),
// so the widths below are exact. Synthetic strings only.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/presentation/widgets/whole_words.dart';

const _style = TextStyle(fontSize: 10);

List<String> _lines(String text, double max) => hyphenateWide(
  text,
  style: _style,
  scaler: TextScaler.noScaling,
  max: max,
).split(RegExp('[\n​]'));

/// The text as written: without the added "-\n" and break points.
String _written(String drawn) =>
    drawn.replaceAll('-\n', '').replaceAll('​', '');

void main() {
  test('Turkish capitals break between syllables', () {
    // Three letters at least after a syllable break: "LERİ" breaks
    // between letters at 30 only as the last resort.
    expect(_lines('ŞİŞELERİ', 30), ['Şİ-', 'ŞE-', 'LE-', 'Rİ']);
    expect(_lines('ÇİÇEKLER', 50), ['Çİ-', 'ÇEK-', 'LER']);
    expect(_lines('İstanbul', 40), ['İs-', 'tan-', 'bul']);
    expect(_lines('İnsülin', 30), ['İn-', 'sü-', 'lin']);
    // As before: the dotless capital and the small letters.
    expect(_lines('Işıklar', 50), ['Işık-', 'lar']);
    expect(_lines('Öğretmen', 40), ['Öğ-', 'ret-', 'men']);
  });

  test('a site address in prose gets break points, never a hyphen', () {
    const text = 'See phytochem.nal.usda.gov now';
    final r = wholeWordLayout(
      text: text,
      style: _style,
      base: TextScaler.noScaling,
      maxWidth: 50,
      textDirection: TextDirection.ltr,
    );
    expect(r.scaler.scale(10), closeTo(8, 0.001));
    expect(r.text, isNot(contains('-\n')));
    expect(r.text.replaceAll('​', ''), text);
  });

  test('a file name is never hyphenated, even when a word beside it is', () {
    const name = 'Kayittiklerimizden.csv';
    const text = 'Kaydettiklerinden $name';
    final r = wholeCodeLayout(
      text: text,
      style: _style,
      base: TextScaler.noScaling,
      maxWidth: 60,
      textDirection: TextDirection.ltr,
      isCode: fileNameWords(name),
    );
    expect(_written(r.text), text);
    // The prose word is hyphenated; the name only gets break points.
    final at = r.text.indexOf('Kayit');
    expect(r.text.substring(0, at), contains('-\n'));
    expect(r.text.substring(at), isNot(contains('-')));
    expect(r.text.substring(at).replaceAll('​', ''), name);
  });

  test('the floor search stops at the floor: same result as before', () {
    // A word far too wide: drawn at the floor and hyphenated.
    final r = wholeWordLayout(
      text: 'Kaydettiklerinden',
      style: _style,
      base: const TextScaler.linear(2),
      maxWidth: 60,
      textDirection: TextDirection.ltr,
    );
    expect(r.scaler.scale(10), closeTo(16, 0.001));
    expect(_written(r.text), 'Kaydettiklerinden');
    // Just too wide at the person's size: drawn just small enough, whole.
    final s = wholeWordLayout(
      text: 'Kaydettiklerinden',
      style: _style,
      base: TextScaler.noScaling,
      maxWidth: 160,
      textDirection: TextDirection.ltr,
    );
    expect(s.text, 'Kaydettiklerinden');
    expect(s.scaler.scale(10), lessThan(10));
    expect(s.scaler.scale(10), greaterThanOrEqualTo(8));
  });
}
