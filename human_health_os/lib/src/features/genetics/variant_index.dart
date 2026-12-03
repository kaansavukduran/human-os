import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../domain/genetics/raw_genome.dart';
import '../guide/glossary_screen.dart' show foldForSearch;

/// The Genetics page's lookups over one loaded file, built once per file
/// (P001, U047 review R-2): the rsID map that the dbSNP and ClinVar
/// sections read, and the rows of the last search. A rebuild (a chip, a
/// page turn, a parent frame) reads them; it never walks every variant
/// again. With 600,000 variants a rebuild used to cost about half a second
/// on the debug host.
class VariantIndex {
  VariantIndex._(this.file, this.byRsid);

  /// Builds the index of [file]: one pass over its variants. Safe to call
  /// in a background isolate; the result holds no closures.
  factory VariantIndex.of(GenomeFile file) {
    builds++;
    // The file's own counts are computed here too, so that in an isolate
    // the first frame does not walk the variants for them.
    file
      ..noCallCount
      ..perChromosome;
    return VariantIndex._(file, {
      for (final v in file.variants) v.rsid.toLowerCase(): v,
    });
  }

  /// How many indexes this isolate has built (tests: a rebuild must not
  /// build one).
  @visibleForTesting
  static int builds = 0;

  final GenomeFile file;

  /// Each variant by its rsID, lower case.
  final Map<String, Variant> byRsid;

  String? _query;
  List<Variant> _rows = const [];

  /// How many times a search walked the variants, in this isolate
  /// (tests: only a changed query may).
  @visibleForTesting
  static int searches = 0;

  /// The variants that [query] matches: part of an rsID, or a chromosome
  /// ("chr7", "chromosome 7" and "7" all mean chromosome 7). The rows of
  /// the last query are kept, so only a changed query walks the file.
  /// The query is folded as every search in the app is: on a Turkish
  /// keyboard "İ5000123" and "ı5000123" find the vendor id `i5000123`
  /// (ids are ASCII, so folding them is lower-casing them), and the kept
  /// rows are keyed by that folded text (P001 review).
  List<Variant> rows(String query) {
    final q = foldForSearch(query.trim());
    if (q.isEmpty) return file.variants;
    if (q == _query) return _rows;
    searches++;
    final chr = q
        .replaceFirst(RegExp(r'^(chromosome|chr)\s*'), '')
        .toUpperCase();
    _rows = [
      for (final v in file.variants)
        if (v.rsid.toLowerCase().contains(q) || v.chromosome == chr) v,
    ];
    _query = q;
    return _rows;
  }
}
