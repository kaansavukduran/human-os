// Leak checks on a sealed vault file (P001 gate follow-up).
//
// A sealed file is mostly random text: a version 4 vault id (hex digits
// and hyphens) and base64 (letters, digits, `+`, `/`, `=`). A short
// needle made only of those characters turns up there by chance: `128`
// sits somewhere in a 4.5 kB sealed import file in about 1 run of 40, which
// failed the P001 full-suite gate once. A needle must therefore carry a
// character random text never has (a quote, a comma, a dot, a space ...)
// or be long enough that chance cannot find it.
import 'package:flutter_test/flutter_test.dart';

final _noiseAlphabet = RegExp(r'^[A-Za-z0-9+/=-]+$');

/// Needles of the noise alphabet this short can match random text: 4.5 kB
/// holds a given 6 character one by chance about 1 time in 15 million,
/// a 4 character one about 1 time in 3,700.
const minNoiseShapedLength = 7;

/// Whether [needle] could turn up in a vault id or base64 by chance.
bool couldBeNoise(String needle) =>
    needle.length < minNoiseShapedLength && _noiseAlphabet.hasMatch(needle);

/// Expects that none of [needles] is in the sealed [text]. A needle that
/// could match random text by chance is refused as a test error, so a
/// leak check never fails (or passes) by luck.
void expectNoPlaintext(String text, Iterable<String> needles) {
  for (final n in needles) {
    expect(
      couldBeNoise(n),
      isFalse,
      reason:
          'needle "$n" can match random base64 or a vault id by chance; '
          'search for it as it is written in plain text (with its quotes, '
          'separator or decimal point)',
    );
    expect(text, isNot(contains(n)), reason: n);
  }
}
