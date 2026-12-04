// Q012 (screen matrix after U048): the ClinVar summary given as a byte
// stream. The system chooser (file_picker) hands the page
// `PlatformFile.readAsByteStream()`, whose stream is a `Stream<Uint8List>`
// at run time on every platform (cross_file maps each chunk to a
// Uint8List). `Stream.transform` checks its argument against that type, and
// `Utf8Decoder` (and gzip's decoder) is a transformer of `List<int>`, not
// of `Uint8List`: the read threw a TypeError and the page said "The file
// could not be read." The Dart VM always makes this check (desktop and
// phone apps, release included); dart2js makes it in a debug web build and
// leaves it out of a release one, where the matrix's release cells passed
// and its debug cells did not reach the counts. The earlier tests' picker
// gave bytes only, so the page made its own `Stream<List<int>>`.
//
// The picker here gives the file as such a stream, as plain text and as
// .gz. The DNA file and the ClinVar summary are SYNTHETIC (invented rsIDs),
// generated here. EN and TR.
import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/features/genetics/genome_file_picker.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'g001_genetics_test.dart' show FakePicker, open, tap, reveal, settle;
import 'u048_genetics_clinvar_new_file_test.dart'
    show syntheticClinVar, syntheticDna;

/// Gives each file as file_picker does on every platform: its bytes, and a
/// stream whose run-time type is `Stream<Uint8List>`, in small chunks.
class StreamingPicker extends FakePicker {
  StreamingPicker(super.files);

  @override
  Future<PickedGenomeFile?> pick({required String title}) async {
    final f = files[picks++ % files.length];
    if (f == null) return null;
    final bytes = Uint8List.fromList(f.$2);
    Stream<Uint8List> chunks() async* {
      for (var i = 0; i < bytes.length; i += 64) {
        yield Uint8List.sublistView(
          bytes,
          i,
          i + 64 < bytes.length ? i + 64 : bytes.length,
        );
      }
    }

    return PickedGenomeFile(
      name: f.$1,
      read: () async => bytes,
      openRead: chunks,
    );
  }
}

const a = 7300000;

void main() {
  for (final (locale, lang) in const [
    (Locale('en'), AppLang.en),
    (Locale('tr'), AppLang.tr),
  ]) {
    for (final gz in [false, true]) {
      final name = gz ? 'variant_summary.txt.gz' : 'variant_summary.txt';
      testWidgets('${lang.name}: ClinVar given as a Stream<Uint8List> '
          '($name) is read, not refused', (tester) async {
        final s = S(lang);
        final text = utf8.encode(syntheticClinVar([a + 1, a + 2, a + 3]));
        final picker = StreamingPicker([
          ('a.txt', utf8.encode(syntheticDna(a))),
          (name, gz ? gzip.encode(text) : text),
        ]);
        // The picker's stream really is a Stream<Uint8List>, as the
        // system chooser's is.
        final probe = await picker.pick(title: '');
        expect(probe!.openRead!(), isA<Stream<Uint8List>>());
        picker.picks = 0;
        await open(tester, picker, locale: locale);
        await tap(tester, 'genetics-choose');
        await tap(tester, 'clinvar-load');
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)),
        );
        await settle(tester);
        expect(
          find.byKey(const ValueKey('clinvar-refusal')),
          findsNothing,
          reason: s.clinvarRefusal('READ_FAILED'),
        );
        await reveal(tester, find.byKey(const ValueKey('clinvar-counts')));
        expect(find.text(s.clinvarCounts(4, 3)), findsOneWidget);
        await reveal(
          tester,
          find.byKey(ValueKey('clinvar-rs${a + 1}-${a + 1}')),
        );
        expect(
          find.byKey(ValueKey('clinvar-rs${a + 1}-${a + 1}')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
