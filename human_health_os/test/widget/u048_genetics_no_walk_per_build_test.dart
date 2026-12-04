// U048 (P001 review P-6): a rebuild of the Genetics page reads the rsID
// map of the loaded file's index; it never walks the file's variants
// again. P001's counter test counts index builds only, so a map built
// again inside the dbSNP or ClinVar section (it costs time, not a counter)
// passed it. Here the file's variant list counts every element read, so
// any walk over the variants during a rebuild fails, wherever it is.
// SYNTHETIC genome, dbSNP summary and ClinVar summary with invented rsIDs,
// generated here. EN and TR.
import 'dart:collection' show ListBase;
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/domain/genetics/raw_genome.dart';

import 'g001_genetics_test.dart' show FakePicker, reveal, tap;
import 'p001_genetics_rebuild_cost_test.dart'
    show pumpGenetics, servicesWith, syntheticGenome;
import 'u048_genetics_clinvar_new_file_test.dart' show syntheticClinVar;

/// The variants of a file, counting every element read (by index or
/// through an iterator).
class CountingVariants extends ListBase<Variant> {
  CountingVariants(this._inner);

  final List<Variant> _inner;
  int reads = 0;

  @override
  int get length => _inner.length;

  @override
  set length(int n) => throw UnsupportedError('read only');

  @override
  Variant operator [](int i) {
    reads++;
    return _inner[i];
  }

  @override
  void operator []=(int i, Variant v) => throw UnsupportedError('read only');

  @override
  Iterator<Variant> get iterator => _Counting(this, _inner.iterator);
}

class _Counting implements Iterator<Variant> {
  _Counting(this._list, this._inner);

  final CountingVariants _list;
  final Iterator<Variant> _inner;

  @override
  Variant get current => _inner.current;

  @override
  bool moveNext() {
    final more = _inner.moveNext();
    if (more) _list.reads++;
    return more;
  }
}

/// A SYNTHETIC dbSNP summary for the rsID numbers in [rs].
String syntheticDbSnp(List<int> rs) {
  final b = StringBuffer();
  var i = 1;
  for (final n in rs) {
    b
      ..writeln('${i++}. rs$n [Homo sapiens]')
      ..writeln('Variant type:\tSNV')
      ..writeln('Alleles:\tA>G [Show Flanks]')
      ..writeln('Chromosome:\t1:$n (GRCh37)')
      ..writeln('Gene:\tSYNTHG (Varview)')
      ..writeln('Functional Consequence:\tmissense_variant')
      ..writeln('Clinical significance:\tuncertain-significance')
      ..writeln();
  }
  return b.toString();
}

void main() {
  for (final locale in const [Locale('en'), Locale('tr')]) {
    testWidgets('${locale.languageCode}: with dbSNP and ClinVar loaded, a '
        'rebuild reads no more variants than the page shows', (tester) async {
      const n = 3000;
      final parsed = parseRawGenome(syntheticGenome(n));
      final variants = CountingVariants(parsed.variants);
      final file = GenomeFile(
        source: parsed.source,
        vendorHint: parsed.vendorHint,
        build: parsed.build,
        headerLines: parsed.headerLines,
        variants: variants,
        invalidCount: parsed.invalidCount,
        invalidSample: parsed.invalidSample,
        duplicateCount: parsed.duplicateCount,
      );
      // rsIDs of the synthetic genome are rs900000000 … rs900002999.
      final ids = [900000001, 900000002, 900000003];
      final picker = FakePicker([
        ('u048-synthetic.txt', Uint8List(0)),
        ('dbsnp.txt', utf8.encode(syntheticDbSnp(ids))),
        ('variant_summary.txt', utf8.encode(syntheticClinVar(ids))),
      ]);
      final services = await servicesWith(tester, picker);
      final rebuild = await pumpGenetics(
        tester,
        services,
        (_) => file,
        locale: locale,
      );

      await tap(tester, 'genetics-choose');
      expect(find.byKey(const ValueKey('genetics-loaded-from')), findsOne);
      await tap(tester, 'dbsnp-load');
      await tap(tester, 'clinvar-load');
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pumpAndSettle();
      // Both sections hold the three entries.
      await reveal(tester, find.byKey(const ValueKey('clinvar-counts')));
      expect(
        find.byKey(const ValueKey('clinvar-rs900000001-900000001')),
        findsOne,
      );

      // Ten frames that rebuild the page and every section on it.
      variants.reads = 0;
      for (var i = 0; i < 10; i++) {
        rebuild();
        await tester.pump();
      }
      // The page of 50 rows is read on each frame (twice is allowed); a
      // walk over the file (3,000 variants) is not.
      expect(
        variants.reads,
        lessThanOrEqualTo(10 * 2 * 50),
        reason: 'a rebuild walked the variants',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
