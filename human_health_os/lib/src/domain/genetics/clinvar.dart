/// Reads ClinVar's tab-delimited summary (variant_summary.txt[.gz] from
/// ftp.ncbi.nlm.nih.gov/pub/clinvar/tab_delimited/) as a stream of lines,
/// keeping only the variants whose rsID is in the person's raw DNA file
/// (G004). ClinVar is produced by NCBI (a US government work). Its
/// clinical significance and review status are shown as ClinVar's words:
/// they describe submissions about a variant, not the person (D-024).
library;

import 'dart:async';

import 'annotation_pack.dart' show cleanPackText;

class ClinVarRecord {
  const ClinVarRecord({
    required this.rsid,
    required this.variationId,
    this.gene = '',
    this.significance = '',
    this.reviewStatus = '',
    this.conditions = '',
    this.assembly = '',
    this.type = '',
    this.name = '',
    this.reference,
    this.alternate,
    this.chromosome = '',
    this.position = '',
  });

  final String rsid;
  final String variationId;
  final String gene;

  /// ClinVar's aggregate label, verbatim ("Pathogenic", "Benign", ...).
  final String significance;

  /// ClinVar's review status, verbatim ("criteria provided, single
  /// submitter", ...).
  final String reviewStatus;

  /// The conditions submitters named (PhenotypeList), verbatim.
  final String conditions;
  final String assembly;
  final String type;
  final String name;

  /// VCF-style alleles on the forward strand, when ClinVar gives them.
  final String? reference;
  final String? alternate;
  final String chromosome;
  final String position;
}

class ClinVarFormatError implements Exception {
  const ClinVarFormatError(this.code);

  /// `NOT_CLINVAR` (no ClinVar header line), `INCOMPLETE` (the last line
  /// was cut off: no line break and fewer fields than the header, U049)
  final String code;

  @override
  String toString() => 'ClinVarFormatError($code)';
}

class ClinVarResult {
  const ClinVarResult({
    required this.records,
    required this.linesRead,
    required this.capped,
  });

  final List<ClinVarRecord> records;
  final int linesRead;

  /// More matches than [maxClinVarMatches] were found; the rest are not kept.
  final bool capped;
}

/// The most entries labelled only benign or likely benign that are kept;
/// every other entry is always kept.
const int maxClinVarMatches = 20000;

bool _benignOnly(String sig) {
  final parts = sig
      .toLowerCase()
      .split(RegExp(r'[/;,]'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  return parts.isNotEmpty &&
      parts.every((s) => s == 'benign' || s == 'likely benign');
}

/// The RS# field of a tab-separated [line] without splitting the whole
/// line (most of ClinVar's millions of rows are not wanted).
String _field(String line, int index) {
  var start = 0;
  for (var i = 0; i < index; i++) {
    start = line.indexOf('\t', start);
    if (start < 0) return '';
    start++;
  }
  final end = line.indexOf('\t', start);
  return end < 0 ? line.substring(start) : line.substring(start, end);
}

/// Lines between pauses that let the app draw a frame (G-67): a file read
/// at once arrives as one burst of line events, which would otherwise run
/// without a break until the end.
const int clinVarYieldEvery = 20000;

/// Longest line read; a longer one is skipped (a file with no line breaks
/// is not a ClinVar file). [ClinVarLineSplitter] applies it while reading,
/// so a longer line is never held whole (U049).
const int maxClinVarLine = 100000;

/// What [ClinVarLineSplitter] passes on in place of a line longer than
/// [maxClinVarLine]; the reader skips it.
const String clinVarLineTooLong = '\u0000(line too long)';

/// Splits decoded text into lines at "\n", "\r\n" or "\r", as
/// LineSplitter does, but stops collecting a line once it is longer than
/// [maxClinVarLine] (U049): the rest of it up to the next line break is
/// dropped as it arrives, and [clinVarLineTooLong] is passed on for it. So
/// a file with no line breaks never sits in memory as one string.
class ClinVarLineSplitter extends StreamTransformerBase<String, String> {
  /// True once the text ended inside a line (its last line had no line
  /// break); read it after the stream is done.
  bool get endedInsideLine => _endedInsideLine;
  bool _endedInsideLine = false;

  /// Characters of the unfinished line held now (tests).
  int get heldChars => _heldChars;
  int _heldChars = 0;

  @override
  Stream<String> bind(Stream<String> stream) =>
      Stream<String>.eventTransformed(stream, (sink) => _SplitSink(sink, this));
}

class _SplitSink implements EventSink<String> {
  _SplitSink(this._out, this._owner);

  final EventSink<String> _out;
  final ClinVarLineSplitter _owner;
  final _parts = <String>[];
  bool _tooLong = false;
  bool _skipNewline = false;

  void _hold(String chunk, int start, int end) {
    if (_tooLong || start == end) return;
    if (_owner._heldChars + end - start > maxClinVarLine) {
      _parts.clear();
      _owner._heldChars = 0;
      _tooLong = true;
      return;
    }
    _parts.add(chunk.substring(start, end));
    _owner._heldChars += end - start;
  }

  void _emit() {
    if (_tooLong) {
      _out.add(clinVarLineTooLong);
    } else {
      _out.add(_parts.length == 1 ? _parts.single : _parts.join());
    }
    _parts.clear();
    _owner._heldChars = 0;
    _tooLong = false;
  }

  @override
  void add(String chunk) {
    var start = 0;
    if (_skipNewline && chunk.isNotEmpty && chunk.codeUnitAt(0) == 0x0A) {
      start = 1;
    }
    if (chunk.isNotEmpty) _skipNewline = false;
    for (var i = start; i < chunk.length; i++) {
      final c = chunk.codeUnitAt(i);
      if (c != 0x0A && c != 0x0D) continue;
      _hold(chunk, start, i);
      _emit();
      if (c == 0x0D) {
        if (i + 1 < chunk.length) {
          if (chunk.codeUnitAt(i + 1) == 0x0A) i++;
        } else {
          _skipNewline = true;
        }
      }
      start = i + 1;
    }
    _hold(chunk, start, chunk.length);
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) =>
      _out.addError(error, stackTrace);

  @override
  void close() {
    if (_parts.isNotEmpty || _tooLong) {
      _owner._endedInsideLine = true;
      _emit();
    }
    _out.close();
  }
}

/// Reads ClinVar from decoded text (U049): split by [ClinVarLineSplitter],
/// and a last line that was cut off (no line break and fewer fields than
/// the header), or a text that ends inside its header line with no row,
/// refuses the whole file as `INCOMPLETE`. A cut exactly at a
/// line break, or inside the last field of a line, leaves no such trace
/// and cannot be told apart from a whole file.
Future<ClinVarResult> readClinVarText(
  Stream<String> text,
  Set<String> wanted, {
  void Function(int linesRead)? progress,
}) {
  final splitter = ClinVarLineSplitter();
  return readClinVar(
    text.transform(splitter),
    wanted,
    progress: progress,
    endedInsideLine: () => splitter.endedInsideLine,
  );
}

/// Streams [lines] once. [wanted] holds lower-case rsIDs ("rs123"). For a
/// variant listed for both GRCh37 and GRCh38, the GRCh37 row is kept
/// (consumer raw data files use build 37).
Future<ClinVarResult> readClinVar(
  Stream<String> lines,
  Set<String> wanted, {
  void Function(int linesRead)? progress,
  bool Function()? endedInsideLine,
}) async {
  Map<String, int>? col;
  String? last;
  // The header was the last line read: no row followed it (U049 review).
  var headerLast = false;
  final byKey = <String, ClinVarRecord>{};
  var read = 0;
  var capped = false;
  var benignKept = 0;
  int? rsColumn;
  await for (final raw in lines) {
    read++;
    if (read % clinVarYieldEvery == 0) {
      progress?.call(read);
      await Future<void>.delayed(Duration.zero);
    }
    if (identical(raw, clinVarLineTooLong)) {
      last = null;
      headerLast = false;
      if (col == null && read > 5) {
        throw const ClinVarFormatError('NOT_CLINVAR');
      }
      continue;
    }
    final line = raw.endsWith('\r') ? raw.substring(0, raw.length - 1) : raw;
    if (col == null) {
      if (line.startsWith('#AlleleID') || line.startsWith('AlleleID')) {
        final names = line.replaceFirst('#', '').split('\t');
        col = {for (var i = 0; i < names.length; i++) names[i].trim(): i};
        if (!col.containsKey('RS# (dbSNP)')) {
          throw const ClinVarFormatError('NOT_CLINVAR');
        }
        rsColumn = col['RS# (dbSNP)'];
        headerLast = true;
      } else if (read > 5) {
        throw const ClinVarFormatError('NOT_CLINVAR');
      }
      continue;
    }
    last = line;
    headerLast = false;
    if (line.length > maxClinVarLine) continue;
    final rsQuick = _field(line, rsColumn!).trim();
    if (rsQuick.isEmpty || rsQuick == '-1' || !wanted.contains('rs$rsQuick')) {
      continue;
    }
    final f = line.split('\t');
    String at(String name) {
      final i = col![name];
      return i == null || i >= f.length ? '' : f[i];
    }

    final rsNumber = at('RS# (dbSNP)').trim();
    if (rsNumber.isEmpty || rsNumber == '-1') continue;
    final rsid = 'rs$rsNumber';
    if (!wanted.contains(rsid)) continue;
    final variation = at('VariationID').trim();
    final assembly = at('Assembly').trim();
    final key = '$rsid|$variation';
    final existing = byKey[key];
    if (existing != null && existing.assembly == 'GRCh37') continue;
    final benign = _benignOnly(at('ClinicalSignificance'));
    // The cap only drops entries labelled benign or likely benign.
    if (existing == null && benign && benignKept >= maxClinVarMatches) {
      capped = true;
      continue;
    }
    if (existing == null && benign) benignKept++;
    String? allele(String name) {
      final v = at(name).trim().toUpperCase();
      return v.isEmpty || v == 'NA' || v == '-' ? null : v;
    }

    byKey[key] = ClinVarRecord(
      rsid: rsid,
      variationId: variation,
      gene: cleanPackText(at('GeneSymbol'), max: 80),
      significance: cleanPackText(at('ClinicalSignificance'), max: 160),
      reviewStatus: cleanPackText(at('ReviewStatus'), max: 160),
      conditions: cleanPackText(at('PhenotypeList')),
      assembly: assembly,
      type: cleanPackText(at('Type'), max: 80),
      name: cleanPackText(at('Name')),
      reference: allele('ReferenceAlleleVCF'),
      alternate: allele('AlternateAlleleVCF'),
      chromosome: at('Chromosome').trim(),
      position: at('PositionVCF').trim(),
    );
  }
  if (col == null) throw const ClinVarFormatError('NOT_CLINVAR');
  // A text that ended inside its header line (no row at all) was cut there
  // too: read, it would show as "0 matches" (U049 review).
  if ((endedInsideLine?.call() ?? false) &&
      (headerLast ||
          (last != null && '\t'.allMatches(last).length + 1 < col.length))) {
    throw const ClinVarFormatError('INCOMPLETE');
  }
  return ClinVarResult(
    records: byKey.values.toList(),
    linesRead: read,
    capped: capped,
  );
}
