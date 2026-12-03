// P001 independent review: the index and its search cache belong to one
// loaded file. A second file, Clear, or the sample replaces them, so no row,
// count or comparison of the previous file stays on the page (correctness
// and privacy). The files go through the real reading isolate (`compute`).
// All genomes are SYNTHETIC (invented rsIDs and calls).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/domain/genetics/raw_genome.dart';
import 'package:human_health_os/src/features/genetics/variant_index.dart';

import 'g001_genetics_test.dart' show FakePicker, open, tap, reveal, settle;
import 'g002_dbsnp_test.dart' show genome;

/// A second SYNTHETIC file: one rsID shared with [genome] (another call),
/// the others its own.
const other =
    '# SYNTHETIC test genome: invented rsIDs, not a person\'s data\n'
    '# rsid\tchromosome\tposition\tgenotype\n'
    'rs9000101\t15\t27045000\tCC\n'
    'rs9000177\t15\t27077000\tAA\n'
    'rs8000001\t2\t11\tGT\n'
    'rs8000002\t2\t12\tTT\n';

Future<void> search(WidgetTester tester, String q) async {
  final f = find.byKey(const ValueKey('genetics-search'));
  await reveal(tester, f);
  await tester.enterText(f, q);
  await settle(tester);
}

void main() {
  test('each file keeps its own search rows; case and spaces share them', () {
    final a = VariantIndex.of(parseRawGenome(genome));
    final b = VariantIndex.of(parseRawGenome(other));
    List<String> ids(List<Variant> v) => [for (final x in v) x.rsid];
    expect(ids(a.rows('rs90001')), ['rs9000101', 'rs9000102', 'rs9000103']);
    // The same query on another file is that file's own walk.
    expect(ids(b.rows('rs90001')), ['rs9000101', 'rs9000177']);
    expect(ids(a.rows('rs90001')), ['rs9000101', 'rs9000102', 'rs9000103']);
    final walked = VariantIndex.searches;
    expect(ids(a.rows('  RS90001 ')), ['rs9000101', 'rs9000102', 'rs9000103']);
    expect(VariantIndex.searches, walked, reason: 'the same search, kept');
    // Another query is not served from the kept rows.
    expect(ids(a.rows('chr1')), ['rs5', 'rs6', 'rs7', 'rs8']);
    expect(ids(a.rows('rs90001')), ['rs9000101', 'rs9000102', 'rs9000103']);
    expect(a.rows(''), same(a.file.variants));
    expect(a.rows('   '), same(a.file.variants));
    expect(a.byRsid.keys, containsAll(['rs20317', 'rs9000101']));
    expect(b.byRsid.containsKey('rs9000102'), isFalse);
  });

  test('a Turkish keyboard finds a vendor id: İ, ı, I and i are one '
      'search, walked once', () {
    final f = VariantIndex.of(
      parseRawGenome(
        '# SYNTHETIC test genome: invented ids\n'
        '# rsid\tchromosome\tposition\tgenotype\n'
        'i5000123\t3\t30\tAG\n'
        'rs5000123\t4\t40\tGG\n'
        'i7000001\tX\t50\tA\n',
      ),
    );
    List<String> ids(List<Variant> v) => [for (final x in v) x.rsid];
    expect(ids(f.rows('i5000123')), ['i5000123']);
    final walked = VariantIndex.searches;
    for (final q in ['İ5000123', 'ı5000123', 'I5000123', ' i5000123 ']) {
      expect(ids(f.rows(q)), ['i5000123'], reason: q);
    }
    expect(VariantIndex.searches, walked, reason: 'one folded key');
    expect(ids(f.rows('5000123')), ['i5000123', 'rs5000123']);
    expect(ids(f.rows('chrX')), ['i7000001']);
    expect(ids(f.rows('CHROMOSOME 4')), ['rs5000123']);
  });

  testWidgets('a second file, Clear and the sample each replace the index: '
      'no row or dbSNP match of the previous file stays', (tester) async {
    final summary = File('test/fixtures/dbsnp/gabrb3_summary_synthetic.txt')
        .readAsBytesSync();
    await open(
      tester,
      FakePicker([
        ('a.txt', utf8.encode(genome)),
        ('snp_result.txt', summary),
        ('b.txt', utf8.encode(other)),
      ]),
    );
    await tap(tester, 'genetics-choose');
    await tap(tester, 'dbsnp-load');
    await reveal(tester, find.byKey(const ValueKey('dbsnp-counts')));
    expect(
      find.text(
        '4 variants in the dbSNP file; 4 of them are in your DNA file.',
      ),
      findsOneWidget,
    );
    await search(tester, 'rs90001');
    expect(find.byKey(const ValueKey('variant-rs9000102-27055000')), findsOne);

    // The second file: its own rows and its own dbSNP matches.
    await tap(tester, 'genetics-choose');
    expect(find.text('Read from b.txt'), findsOneWidget);
    await search(tester, 'rs90001');
    expect(find.byKey(const ValueKey('variant-rs9000177-27077000')), findsOne);
    expect(find.byKey(const ValueKey('variant-rs9000101-27045000')), findsOne);
    expect(
      find.byKey(const ValueKey('variant-rs9000102-27055000')),
      findsNothing,
      reason: 'a row of the previous file',
    );
    await reveal(tester, find.byKey(const ValueKey('dbsnp-counts')));
    expect(
      find.text(
        '4 variants in the dbSNP file; 1 of them are in your DNA file.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('dbsnp-rs9000102')), findsNothing);

    // Clear: no file, no rows, no list size.
    await tap(tester, 'genetics-clear');
    expect(find.byKey(const ValueKey('genetics-summary')), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('variant-'),
      ),
      findsNothing,
    );

    // The sample after a file: the sample's rows only.
    await tap(tester, 'genetics-sample');
    await search(tester, 'rs8000001');
    expect(find.byKey(const ValueKey('genetics-no-matches')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
