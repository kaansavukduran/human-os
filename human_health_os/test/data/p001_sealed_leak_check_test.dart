// P001 gate follow-up: the I001 sealed-import test failed once in the full
// suite because it searched the sealed file for a bare `128`, which random
// base64 or a random vault id holds by chance in about 1 run of 40. These
// cases pin that down without chance: the sealed lines below are ones that
// did hold `128` in a reproduction run. Synthetic data only.
import 'package:flutter_test/flutter_test.dart';

import 'sealed_text.dart';

const _idHas128 =
    '{"format":"hhos-vault-enc","envelope_version":1,'
    '"vault_id":"9115c68a-07d4-497f-a06d-3039128b16a0",'
    '"aead":"chacha20-poly1305","keys":[]}';
const _cipherHas128 =
    '{"s":3,"n":"E7mOFEQvaYNcNXT/",'
    '"c":"2JQxIeViYKDT3i1G0YdAFXH/ZmXagy+ZBQ6n4PTom/HIg+JmvvCBH0jfnmBd128+'
    'cZDsJ/"}';
const _sealed = '$_idHas128\n$_cipherHas128\n';

void main() {
  test('a bare 128 is in a sealed file with no plain text in it', () {
    // The check the gate ran: it reported a leak that was not there.
    expect(_sealed.contains('128'), isTrue);
  });

  test('short needles made of base64 or id characters are refused', () {
    for (final n in ['128', '95', 'mmHg', 'mg/dL', 'kg', '72-4']) {
      expect(couldBeNoise(n), isTrue, reason: n);
      expect(
        () => expectNoPlaintext('', [n]),
        throwsA(isA<TestFailure>()),
        reason: n,
      );
    }
  });

  test('needles as the plain record writes them pass on the sealed file', () {
    const needles = ['"128"', '128.0', '"mg/dL"', '"mmHg"', '72,4'];
    for (final n in needles) {
      expect(couldBeNoise(n), isFalse, reason: n);
    }
    expectNoPlaintext(_sealed, needles);
  });

  test('long words need no quotes', () {
    for (final n in ['glucose', 'imported', 'ozel-olcumler', 'body.weight']) {
      expect(couldBeNoise(n), isFalse, reason: n);
    }
  });

  test('a real leak is still caught', () {
    const leaked =
        '$_idHas128\n'
        '{"op":"record.append","data":{"details":{"systolic":128.0,'
        '"systolic_text":"128","unit":"mmHg"}}}\n';
    for (final n in ['"128"', '128.0', '"mmHg"']) {
      expect(
        () => expectNoPlaintext(leaked, [n]),
        throwsA(isA<TestFailure>()),
        reason: n,
      );
    }
  });
}
