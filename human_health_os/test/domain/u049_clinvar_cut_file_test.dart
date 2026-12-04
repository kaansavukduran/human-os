// U049 (Q012 review finding 1 and 4): a ClinVar file cut short is refused,
// and the line cap is applied while reading.
// - gunzipStream: a .gz cut anywhere inside a member (half a file, the
//   8-byte trailer missing, any single cut point) throws
//   GzipIncompleteError; a whole file of one or several members, empty
//   members included, decodes to exactly its bytes; a damaged file still
//   throws FormatException.
// - readClinVarText: a last line with no line break and fewer fields than
//   the header is refused as INCOMPLETE; a whole file without a final line
//   break is read.
// - ClinVarLineSplitter: a line with no line break is never held longer
//   than maxClinVarLine while it is read.
// SYNTHETIC text only (invented rows).
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/data/local/gzip_stream.dart';
import 'package:human_health_os/src/domain/genetics/clinvar.dart';

import '../widget/u048_genetics_clinvar_new_file_test.dart'
    show syntheticClinVar;

Stream<List<int>> chunked(List<int> data, int size) async* {
  for (var i = 0; i < data.length; i += size) {
    yield Uint8List.fromList(data.sublist(i, min(i + size, data.length)));
  }
}

Future<List<int>> gunzipAll(List<int> gz, {int chunk = 4096}) async {
  final out = <int>[];
  await for (final c in gunzipStream(chunked(gz, chunk))) {
    out.addAll(c);
  }
  return out;
}

/// SYNTHETIC lines of text, [n] of them.
List<int> syntheticText(int n) => utf8.encode(
  List.generate(n, (i) => 'SYNTHETIC line $i\t${i * 7919 % 100003}\n').join(),
);

void main() {
  group('gzip', () {
    final text = syntheticText(20000);
    final one = gzip.encode(text);

    // Several members, with empty members between them and one empty
    // member just before the last: the platform decoder alone loses the
    // last member there without an error.
    final parts = <List<int>>[
      text.sublist(0, 70000),
      <int>[],
      text.sublist(70000, 200000),
      <int>[],
      <int>[],
      text.sublist(200000),
      <int>[],
      utf8.encode('SYNTHETIC last member\n'),
    ];
    final multiText = [for (final p in parts) ...p];
    final multi = [for (final p in parts) ...gzip.encode(p)];

    test('a whole file of one member decodes to its bytes', () async {
      expect(await gunzipAll(one), text);
      expect(await gunzipAll(one, chunk: 65536), text);
    });

    test('a whole file of several members, empty ones included, decodes '
        'to all of its bytes, whatever the chunk size', () async {
      for (final size in [1, 2, 3, 7, 64, 4096, 65536, multi.length]) {
        expect(await gunzipAll(multi, chunk: size), multiText, reason: '$size');
      }
    });

    test(
      'an empty input gives nothing (refused later as not ClinVar)',
      () async {
        expect(await gunzipAll(const []), isEmpty);
      },
    );

    for (final (what, cut) in [
      ('half the file', (List<int> f) => f.sublist(0, f.length ~/ 2)),
      (
        'the 8-byte trailer missing',
        (List<int> f) => f.sublist(0, f.length - 8),
      ),
      ('the last byte missing', (List<int> f) => f.sublist(0, f.length - 1)),
      ('only the first 5 bytes', (List<int> f) => f.sublist(0, 5)),
    ]) {
      test('cut short ($what): refused as incomplete, one member and '
          'several', () async {
        await expectLater(
          gunzipAll(cut(one)),
          throwsA(isA<GzipIncompleteError>()),
        );
        await expectLater(
          gunzipAll(cut(multi)),
          throwsA(isA<GzipIncompleteError>()),
        );
      });
    }

    test('every cut inside a member is refused; a cut between two members '
        'is a whole, smaller file', () async {
      final small = [
        ...gzip.encode(utf8.encode('SYNTHETIC a\n' * 40)),
        ...gzip.encode(<int>[]),
        ...gzip.encode(utf8.encode('SYNTHETIC b\n' * 40)),
      ];
      final ends = <int>{
        gzip.encode(utf8.encode('SYNTHETIC a\n' * 40)).length,
        gzip.encode(utf8.encode('SYNTHETIC a\n' * 40)).length +
            gzip.encode(<int>[]).length,
      };
      for (var at = 1; at < small.length; at++) {
        final cutFile = small.sublist(0, at);
        if (ends.contains(at)) {
          expect(await gunzipAll(cutFile, chunk: 13), isNotEmpty);
          continue;
        }
        await expectLater(
          gunzipAll(cutFile, chunk: 13),
          throwsA(isA<GzipIncompleteError>()),
          reason: 'cut at $at',
        );
      }
    });

    test(
      'a damaged file (not gzip, or a wrong CRC) is still a read error',
      () async {
        await expectLater(
          gunzipAll(utf8.encode('SYNTHETIC: not gzip data')),
          throwsA(isA<FormatException>()),
        );
        final bad = List<int>.of(one);
        bad[bad.length - 6] ^= 1;
        await expectLater(gunzipAll(bad), throwsA(isA<FormatException>()));
      },
    );
  });

  group('plain text', () {
    final whole = syntheticClinVar([9100001, 9100002, 9100003]);
    final wanted = {'rs9100001', 'rs9100002', 'rs9100003'};

    Stream<String> pieces(String s, int size) async* {
      for (var i = 0; i < s.length; i += size) {
        yield s.substring(i, min(i + size, s.length));
      }
    }

    test('a whole file is read, with or without a final line break', () async {
      for (final t in [whole, whole.substring(0, whole.length - 1)]) {
        final r = await readClinVarText(pieces(t, 37), wanted);
        expect(r.records, hasLength(3));
      }
    });

    test('a last line cut off (no line break, fewer fields than the header) '
        'refuses the whole file as INCOMPLETE', () async {
      final lastRow = whole.lastIndexOf('\n', whole.length - 2) + 1;
      for (final at in [lastRow + 3, lastRow + 40, whole.length - 30]) {
        await expectLater(
          readClinVarText(pieces(whole.substring(0, at), 37), wanted),
          throwsA(
            isA<ClinVarFormatError>().having(
              (e) => e.code,
              'code',
              'INCOMPLETE',
            ),
          ),
          reason: 'cut at $at',
        );
      }
    });

    // Review fix: a file cut inside (or at the end of) its header line has
    // no data row, so the field-count check had nothing to look at, and
    // the file was read as "0 matches": missing shown as zero.
    test('a file cut inside or right at the end of its header line (no '
        'line break, no row) is refused as INCOMPLETE', () async {
      final headerEnd = whole.indexOf('\n');
      final rs = whole.indexOf('RS# (dbSNP)') + 'RS# (dbSNP)'.length;
      for (final at in [rs, rs + 5, headerEnd]) {
        await expectLater(
          readClinVarText(pieces(whole.substring(0, at), 37), wanted),
          throwsA(
            isA<ClinVarFormatError>().having(
              (e) => e.code,
              'code',
              'INCOMPLETE',
            ),
          ),
          reason: 'cut at $at',
        );
      }
      // The header with its line break and no row is not detectable as
      // cut: it is read, with nothing found.
      final r = await readClinVarText(
        Stream.value(whole.substring(0, headerEnd + 1)),
        wanted,
      );
      expect(r.records, isEmpty);
    });

    test('line breaks split across chunks: \\n, \\r\\n and \\r', () async {
      final crlf = whole.replaceAll('\n', '\r\n');
      final cr = whole.replaceAll('\n', '\r');
      for (final t in [crlf, cr]) {
        for (final size in [1, 2, 5, 64]) {
          final r = await readClinVarText(pieces(t, size), wanted);
          expect(r.records, hasLength(3), reason: 'chunk $size');
          expect(r.linesRead, 4, reason: 'chunk $size');
        }
      }
    });
  });

  group('line cap while reading', () {
    test('a line with no line break is never held longer than the cap, and '
        'is skipped', () async {
      final splitter = ClinVarLineSplitter();
      var most = 0;
      Stream<String> long() async* {
        // 3 MB without a line break, then two short lines.
        for (var i = 0; i < 48; i++) {
          most = max(most, splitter.heldChars);
          yield 'A' * 65536;
        }
        most = max(most, splitter.heldChars);
        yield '\nSYNTHETIC short\nSYNTHETIC end';
      }

      final lines = await long().transform(splitter).toList();
      expect(most, lessThanOrEqualTo(maxClinVarLine));
      expect(lines, [clinVarLineTooLong, 'SYNTHETIC short', 'SYNTHETIC end']);
      expect(splitter.endedInsideLine, isTrue);
    });

    test('a ClinVar file with one overlong row: the row is skipped, the '
        'rest is read', () async {
      final text = syntheticClinVar([9100001, 9100002]);
      final lines = text.split('\n');
      final withLong = [
        lines[0],
        'X' * (maxClinVarLine + 10),
        ...lines.skip(1),
      ].join('\n');
      final r = await readClinVarText(Stream.value(withLong), {
        'rs9100001',
        'rs9100002',
      });
      expect(r.records, hasLength(2));
      expect(r.linesRead, 4);
    });
  });
}
