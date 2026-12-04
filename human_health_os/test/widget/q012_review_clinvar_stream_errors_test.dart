// Q012 independent review: the error paths of the ClinVar byte-stream read
// (22a2feb). With the picker giving a real Stream<Uint8List>, as the system
// chooser does: an empty file is refused as not ClinVar's, a .gz that is not
// gzip and a stream that fails part-way are refused as unreadable; in each
// case no counts are shown and the chooser's copy is released. SYNTHETIC
// files (invented rsIDs). EN and TR.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/features/genetics/genome_file_picker.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'g001_genetics_test.dart' show FakePicker, open, tap, settle;
import 'q012_clinvar_byte_stream_test.dart' show StreamingPicker;
import 'u048_genetics_clinvar_new_file_test.dart'
    show syntheticClinVar, syntheticDna;

/// The DNA file as bytes, then a ClinVar stream that yields its first
/// chunk and fails, as a read from a file removed while it is read would.
class FailingStreamPicker extends FakePicker {
  FailingStreamPicker(super.files);

  @override
  Future<PickedGenomeFile?> pick({required String title}) async {
    // The first pick is the DNA file, given as bytes.
    if (picks == 0) return super.pick(title: title);
    final f = files[picks++ % files.length]!;
    final bytes = Uint8List.fromList(f.$2);
    Stream<Uint8List> failing() async* {
      yield Uint8List.sublistView(bytes, 0, 64);
      throw const FileSystemLikeError();
    }

    return PickedGenomeFile(
      name: f.$1,
      read: () async => bytes,
      openRead: failing,
    );
  }
}

class FileSystemLikeError implements Exception {
  const FileSystemLikeError();
}

const a = 7400000;

void main() {
  for (final (locale, lang) in const [
    (Locale('en'), AppLang.en),
    (Locale('tr'), AppLang.tr),
  ]) {
    for (final (what, name, bytes, code) in [
      ('an empty file', 'variant_summary.txt', <int>[], 'NOT_CLINVAR'),
      (
        'a .gz that is not gzip',
        'variant_summary.txt.gz',
        utf8.encode('SYNTHETIC: not gzip data'),
        'READ_FAILED',
      ),
    ]) {
      testWidgets('${lang.name}: ClinVar stream, $what: refused '
          '($code), nothing counted, the copy released', (tester) async {
        final s = S(lang);
        final picker = StreamingPicker([
          ('a.txt', utf8.encode(syntheticDna(a))),
          (name, bytes),
        ]);
        await open(tester, picker, locale: locale);
        await tap(tester, 'genetics-choose');
        final before = picker.releases;
        await tap(tester, 'clinvar-load');
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)),
        );
        await settle(tester);
        expect(find.text(s.clinvarRefusal(code)), findsOneWidget);
        expect(find.byKey(const ValueKey('clinvar-counts')), findsNothing);
        expect(picker.releases, before + 1);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }

    testWidgets('${lang.name}: ClinVar stream that fails part-way: refused '
        'as unreadable, no partial counts', (tester) async {
      final s = S(lang);
      final picker = FailingStreamPicker([
        ('a.txt', utf8.encode(syntheticDna(a))),
        (
          'variant_summary.txt',
          utf8.encode(syntheticClinVar([a + 1, a + 2, a + 3])),
        ),
      ]);
      await open(tester, picker, locale: locale);
      await tap(tester, 'genetics-choose');
      final before = picker.releases;
      await tap(tester, 'clinvar-load');
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await settle(tester);
      expect(find.text(s.clinvarRefusal('READ_FAILED')), findsOneWidget);
      expect(find.byKey(const ValueKey('clinvar-counts')), findsNothing);
      expect(picker.releases, before + 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
