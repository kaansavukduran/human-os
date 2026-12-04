// U050 (U049 review R-3): a .gz whose last member is damaged is "could
// not be read" (FormatException) even when the file ends in the bytes 1f
// or 1f 8b, which the reader keeps back as a possible member start. Before
// U050 a length (ISIZE) that did not match there was reported as cut short
// (GzipIncompleteError). A wrong CRC was already a read error: the decoder
// checks the CRC before it reads the length, so before the kept-back
// bytes; that test is a guard. A true cut that ends in those bytes is
// still "incomplete". Both refuse the file.
// SYNTHETIC text only.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/data/local/gzip_stream.dart';

import 'u049_clinvar_cut_file_test.dart' show gunzipAll, syntheticText;

/// [file] with its last bytes replaced by [end]: the length (ISIZE) of the
/// last member no longer matches, a damaged file, not a cut one.
List<int> endingIn(List<int> file, List<int> end) => [
  ...file.sublist(0, file.length - end.length),
  ...end,
];

void main() {
  final text = syntheticText(3000);
  final one = gzip.encode(text);
  final multi = [
    ...gzip.encode(text.sublist(0, 20000)),
    ...gzip.encode(const <int>[]),
    ...gzip.encode(text.sublist(20000)),
  ];

  for (final (name, file) in [('one member', one), ('several', multi)]) {
    for (final end in const [
      [0x1f],
      [0x1f, 0x8b],
    ]) {
      final hex = end.map((b) => b.toRadixString(16)).join(' ');
      test('$name: a wrong length in the last member, file ending in $hex, '
          'is a read error, not "incomplete", at every chunk size', () async {
        final bad = endingIn(file, end);
        expect(bad, isNot(file));
        for (final size in [1, 2, 3, 13, 4096, bad.length]) {
          await expectLater(
            gunzipAll(bad, chunk: size),
            throwsA(isA<FormatException>()),
            reason: 'chunk $size',
          );
        }
      });

      test('$name: a wrong CRC and length in the last member, file ending '
          'in $hex, is a read error (a guard: the CRC fails first)', () async {
        final bad = endingIn(file, end);
        bad[bad.length - 8] ^= 0x40;
        await expectLater(gunzipAll(bad), throwsA(isA<FormatException>()));
      });
    }
  }

  test('a true cut that ends in 1f or 1f 8b is still "incomplete"', () async {
    // Cut right after a 1f inside the compressed data, and right after the
    // 1f 8b that starts the next member.
    final at = [
      for (var i = 20; i < one.length - 8; i++)
        if (one[i - 1] == 0x1f) i,
    ];
    expect(at, isNotEmpty);
    for (final i in at) {
      await expectLater(
        gunzipAll(one.sublist(0, i), chunk: 64),
        throwsA(isA<GzipIncompleteError>()),
        reason: 'cut at $i',
      );
    }
    final second = gzip.encode(text.sublist(0, 20000)).length;
    for (final n in [1, 2]) {
      expect(multi[second + n - 1], n == 1 ? 0x1f : 0x8b);
      await expectLater(
        gunzipAll(multi.sublist(0, second + n)),
        throwsA(isA<GzipIncompleteError>()),
      );
    }
  });

  test('a whole file still decodes', () async {
    expect(await gunzipAll(one), text);
    expect(await gunzipAll(multi, chunk: 7), text);
  });
}
