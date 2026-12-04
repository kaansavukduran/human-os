// U051 (Q014 R-2): where a word wider than its line at the floor breaks.
// In the test font every letter is as wide as the font size (10 px here),
// so the widths below are exact.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/presentation/widgets/whole_words.dart';

const _style = TextStyle(fontSize: 10);

List<String> _lines(String text, double max) => hyphenateWide(
  text,
  style: _style,
  scaler: TextScaler.noScaling,
  max: max,
).split(RegExp('[\n\u200B]'));

void main() {
  test('between syllables, TR and EN, a hyphen at the end of each line '
      'but the last', () {
    expect(_lines('Kaydettiklerinden', 60), [
      'Kay-',
      'det-',
      'tikle-',
      'rinden',
    ]);
    expect(_lines('Kullanılabilir', 60), ['Kulla-', 'nıla-', 'bilir']);
    expect(_lines('Conditions', 50), ['Con-', 'di-', 'tions']);
    // "th" and "ch" stay together; three letters at least after a break.
    expect(_lines('Mothers', 50), ['Mo-', 'thers']);
    expect(_lines('Preventive', 70), ['Preven-', 'tive']);
  });

  test("after the word's own hyphen or slash first, adding none", () {
    // Each part fits: only a break point after the hyphen.
    expect(_lines('check-ups', 60), ['check-', 'ups']);
    expect(_lines('check-ups', 90), ['check-ups']);
    expect(_lines('well-documented', 60), ['well-', 'docu-', 'mented']);
    expect(_lines('and/several', 40), ['and/', 'se-', 've-', 'ral']);
    // A line break only after an added hyphen; after the word's own, a
    // break point, so the text as written is kept.
    expect(
      hyphenateWide(
        'well-documented',
        style: _style,
        scaler: TextScaler.noScaling,
        max: 60,
      ),
      'well-\u200Bdocu-\nmented',
    );
  });

  test('between letters only when no syllable fits; at least one', () {
    // No vowel: no syllable.
    expect(_lines('Xkcdwrst', 40), ['Xkc-', 'dwr-', 'st']);
    // A line narrower than one letter and its hyphen.
    expect(_lines('Ab', 5), ['A-', 'b']);
    // Never inside a pair of surrogates or before a combining mark.
    const marked = 'a\u{1F600}\u{1F600}e\u0301e\u0301e\u0301';
    final lines = _lines(marked, 30);
    expect(lines.join().replaceAll('-', ''), marked);
    for (final l in lines) {
      expect(l.codeUnitAt(0), isNot(inInclusiveRange(0xDC00, 0xDFFF)));
      expect(l.startsWith('\u0301'), isFalse);
    }
  });

  test('words that fit, and skipped words (codes), are left as they are', () {
    expect(
      hyphenateWide(
        'Bir sözlük maddesini aç',
        style: _style,
        scaler: TextScaler.noScaling,
        max: 90,
      ),
      'Bir sözlük maddesini aç',
    );
    expect(
      hyphenateWide(
        'Read q010_synthetic_genome',
        style: _style,
        scaler: TextScaler.noScaling,
        max: 60,
        skip: (w) => w.contains('_'),
      ),
      'Read q010_synthetic_genome',
    );
  });

  test('a file name is a code whatever its letters', () {
    final code = fileNameWords('README notes');
    expect(code('README'), isTrue);
    expect(code('“notes”'), isTrue);
    expect(code('from'), isFalse);
    expect(fileNameWords('genome.txt')('genome.txt'), isTrue);
    // As shown: no-break spaces make the whole name one word.
    final shown = fileNameWords('my\u00A0notes-\u20601.csv');
    expect(shown('my\u00A0notes-\u20601.csv'), isTrue);
    expect(shown('my\u00A0notes-\u20601.csv,'), isTrue);
  });
}
