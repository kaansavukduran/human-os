part of 'heartbeat_service.dart';

// I001 (first slice of G-31): measurements from a small text file the
// person made, one per line: date, kind, value, unit. Every line is
// previewed as "will be added" or "skipped" with its reason before
// anything is written; what is added becomes ordinary measurement records
// with provenance `imported`, the file's name and the import time.
// Nothing is converted, derived or judged (D-057).

/// The most data lines one file may hold. Lines after it are not read; the
/// preview says how many were left out.
const int maxImportRows = 10000;

/// The largest file read for an import, checked before it is read.
const int maxImportFileBytes = 2 * 1024 * 1024;

/// Names this import format in each record's provenance.
const String measurementsCsvFormat = 'hhos-measurements-csv-1';

/// The longest file name kept in a record's provenance, in characters.
const int maxImportFileNameLength = 200;

/// The kinds a measurements file may hold: body weight and the F007
/// measurement kinds, each with the unit(s) the app keeps
/// ([RecordKind.units]).
const List<RecordKind> importableKinds = [
  RecordKind.bodyWeight,
  RecordKind.height,
  RecordKind.waistCircumference,
  RecordKind.bodyFatPercentage,
  RecordKind.bloodPressure,
  RecordKind.restingHeartRate,
  RecordKind.bodyTemperature,
  RecordKind.oxygenSaturation,
  RecordKind.respiratoryRate,
  RecordKind.capillaryGlucose,
];

/// The highest value accepted for [kind], or null when only "above 0"
/// applies: the limits of typed entry, nothing clinical (D-018, D-048).
double? importUpperLimit(RecordKind kind) => switch (kind) {
  RecordKind.bodyWeight => 700,
  RecordKind.oxygenSaturation || RecordKind.bodyFatPercentage => 100,
  _ => null,
};

/// Why a line of the file is not added. Information, never a judgement.
enum ImportSkip {
  /// Not four parts (date, kind, value, unit).
  columns,

  /// Five parts with digits on both sides of a comma: a decimal comma in a
  /// comma-separated file.
  decimalCommaNeedsSemicolon,

  /// The date is missing or not `YYYY-MM-DD HH:MM[:SS]`, with a space or
  /// a `T` before the time (a date alone is [timeMissing]).
  dateFormat,

  /// A day or time that is not on the calendar (2026-02-30, 25:00, :60).
  dateImpossible,

  /// `24:00` (ISO 8601's end of the day). Not read as a time: the line is
  /// skipped and its reason says to write 00:00 of the next day
  /// ([ImportRow.nextDayText]); no time is moved for the person (Q013,
  /// I002 review L-2). Only when that line would be read: otherwise its
  /// own reason is given (a zone that is not real, the future, …).
  endOfDay,

  /// The seconds have a fraction other than zeros (`07:45:30.5`). Times are
  /// kept to the whole second, never rounded or cut (I002).
  fractionOfSecond,

  /// The offset after the time is not a real one (`+15:00`, `+03:20`,
  /// `+15:00:10`).
  offsetImpossible,

  /// A date without a time. A measurement is kept only with the time it was
  /// taken; no time is made up for it (master FR-92, D-057 amendment).
  timeMissing,

  /// Skipped by this device's clock change (the hour that moves forward).
  timeDoesNotExist,

  /// Repeated by this device's clock change (the hour that moves back).
  timeAmbiguous,

  /// Before 1900.
  dateTooOld,

  /// After now (with a few minutes' allowance for a clock that runs fast).
  future,

  /// Not one of [importableKinds] by code or name.
  unknownKind,

  /// The unit part is empty.
  unitMissing,

  /// Another unit than the one(s) the kind keeps; never converted.
  unitNotCanonical,

  /// The value part is empty: missing is never zero.
  emptyValue,

  /// The value is not a number.
  notANumber,

  /// "1.500": the mark may separate thousands, so the number is unclear.
  ambiguousSeparator,

  /// Blood pressure not written as two numbers with a slash.
  bloodPressureFormat,

  /// 0 or less, or above the kind's upper limit ([importUpperLimit]).
  outsideLimits,

  /// The upper blood pressure number is not larger than the lower one.
  bloodPressureOrder,

  /// The same kind, time, value and unit is already saved.
  duplicateOfRecord,

  /// The same kind, time, value and unit is on an earlier line.
  duplicateOfRow,
}

/// One data line of the file and what the preview decided for it.
class ImportRow {
  ImportRow._({
    required this.line,
    required this.date,
    required this.kindText,
    required this.value,
    required this.unitText,
  });

  /// The line's number in the file (1 = the first line), so the person can
  /// find it.
  final int line;

  /// The four parts as they are in the file (trimmed). For a line without
  /// four parts, [date] holds the whole line and the others are empty.
  final String date;
  final String kindText;
  final String value;
  final String unitText;

  /// What the line is, once read; null when it could not be told.
  RecordKind? kind;

  /// The moment it was measured (UTC), to the second when the file gave
  /// seconds.
  DateTime? at;

  /// The file wrote seconds (`HH:MM:SS`): the time is shown with them.
  /// Without them it is shown as `HH:MM`; seconds are never added (I002).
  bool hasSeconds = false;

  /// The zone written after the time (`Z`, `+03:00`) as in the file; null
  /// when the line names local time.
  String? offsetText;

  /// For a line skipped as [ImportSkip.endOfDay]: the same date and time
  /// written as 00:00 of the next day, in the line's own form (`T` or a
  /// space, seconds and zone as written), for its reason.
  String? nextDayText;

  /// For a line with [offsetText]: the offset it names, and this device's
  /// offset at that moment (by the preview's zone). The preview shows the
  /// moment in this device's time and says so when the two differ. An old
  /// offset with seconds (`+00:19:32`, local mean time) is kept to the
  /// second (I003, D-060).
  Duration? writtenOffset;
  Duration? deviceOffset;

  /// The line wrote `-00:00` (RFC 3339: the time is given in UTC and the
  /// local offset is not known). The moment is kept; the preview says the
  /// file's local zone is not known and never calls it this device's
  /// (I003, D-060).
  bool offsetUnknown = false;

  /// For a line in local time (no zone written): this device's offset at
  /// that moment when it has seconds (an old local mean time, such as
  /// UTC+01:56:56 before 1910 in Istanbul). The moment is kept to the
  /// second and the preview names the offset (I003, D-060, I002 review
  /// L-1); null for every whole-minute offset.
  Duration? localMeanOffset;

  /// [at] on this device's clock, as `YYYY-MM-DD HH:MM[:SS]` (seconds when
  /// the file wrote them, or when an offset with seconds puts the clock off
  /// the minute); null until [at] is known or when the line
  /// named no zone (then the file's text is already local time).
  String? get localText {
    final a = at, dev = deviceOffset;
    if (a == null || dev == null || offsetText == null) return null;
    final l = a.add(dev);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${l.year.toString().padLeft(4, '0')}-${two(l.month)}-'
        '${two(l.day)} ${two(l.hour)}:${two(l.minute)}'
        // An offset with seconds moves the clock off the minute: the
        // seconds are shown then too, never cut away (I003 review).
        '${hasSeconds || l.second != 0 ? ':${two(l.second)}' : ''}';
  }

  /// True when the line's zone is not this device's at that moment.
  bool get offsetDiffers =>
      writtenOffset != null &&
      deviceOffset != null &&
      writtenOffset != deviceOffset;

  /// The unit in the spelling the app keeps.
  String? unit;

  /// The number of a single-value kind.
  double? number;

  /// The two numbers of a blood pressure, and their text as in the file.
  double? systolic;
  double? diastolic;
  String? systolicText;
  String? diastolicText;

  /// Why it is not added; null when it will be.
  ImportSkip? skip;

  /// For [ImportSkip.duplicateOfRow]: the earlier line it repeats.
  int? sameAsLine;

  bool get willBeAdded => skip == null;

  String? get _key => switch (kind) {
    final k? when at != null && unit != null => _importKey(
      k,
      at!,
      unit!,
      number,
      systolic,
      diastolic,
    ),
    _ => null,
  };
}

/// What a file would bring in, line by line. Nothing is written.
class ImportPreview {
  ImportPreview._({
    required this.rows,
    required this.separator,
    required this.hasHeader,
    required this.notRead,
  }) : toAdd = rows.where((r) => r.willBeAdded).length;

  /// Every data line read, in file order (at most [maxImportRows]).
  final List<ImportRow> rows;

  /// `,` or `;`, from the first line.
  final String separator;

  /// The first line named the columns and was not read as data.
  final bool hasHeader;

  /// Data lines after [maxImportRows]: not read, not added.
  final int notRead;

  final int toAdd;
  int get skipped => rows.length - toAdd;
}

/// Lower case with Turkish dotted and dotless i folded together, spaces
/// collapsed: "VÜCUT AĞIRLIĞI" and "vücut ağırlığı" read alike.
String foldImportName(String text) => text
    .trim()
    .replaceAll(RegExp(r'[İIı]'), 'i')
    .toLowerCase()
    .replaceAll(RegExp(r'\s+'), ' ');

/// The names a file may use for each kind: its code plus [names] (the
/// display names in English and Turkish). A name that would fit two kinds
/// is left out, so a kind is never guessed.
Map<String, RecordKind> importKindNames(Iterable<(RecordKind, String)> names) {
  final out = <String, RecordKind>{};
  final clash = <String>{};
  void add(String name, RecordKind kind) {
    final key = foldImportName(name);
    if (key.isEmpty) return;
    final had = out[key];
    if (had != null && had != kind) clash.add(key);
    out[key] = kind;
  }

  for (final k in importableKinds) {
    add(k.code, k);
  }
  for (final (k, name) in names) {
    if (importableKinds.contains(k)) add(name, k);
  }
  for (final c in clash) {
    out.remove(c);
  }
  return out;
}

String _importKey(
  RecordKind kind,
  DateTime at,
  String unit,
  double? number,
  double? systolic,
  double? diastolic,
) => [
  kind.code,
  at.toUtc().millisecondsSinceEpoch,
  unit,
  if (number != null) number else '$systolic/$diastolic',
].join('|');

/// The kind, time, unit and value of every live measurement among
/// [records] that a file could repeat: withdrawn and deleted entries do not
/// count, and a "not measured" entry has no value to repeat.
Set<String> importKeysOf(Iterable<HealthRecord> records) => {
  for (final e in buildTimeline(records))
    for (final h in e.heads)
      if (h.valueStatus == ValueStatus.present &&
          importableKinds.contains(h.kind))
        ?switch ((h.quantity, h.details)) {
          (final Quantity q?, _) when q.unit != null => _importKey(
            h.kind,
            h.observedAt,
            q.unit!,
            q.value,
            null,
            null,
          ),
          (_, final BloodPressureDetails bp) => _importKey(
            h.kind,
            h.observedAt,
            bp.unit,
            null,
            bp.systolic,
            bp.diastolic,
          ),
          _ => null,
        },
};

const Set<String> _headerNames = {
  'date', 'kind', 'value', 'unit', //
  'tarih', 'tür', 'tur', 'değer', 'deger', 'birim',
};

final RegExp _lineBreak = RegExp(r'\r\n|\r|\n');
final RegExp _digits = RegExp(r'^\d+$');

/// `YYYY-MM-DD`, then optionally a space or `T`, `HH:MM`, optional `:SS`
/// with an optional fraction, and an optional zone (`Z`, `+03:00`): the
/// space form and ISO 8601 / RFC 3339 (I002). `T` and `Z` in either case.
/// An offset may carry seconds (`+00:19:32`, an old local mean time as
/// some programs write it; I003, D-060).
final RegExp _dateGrammar = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})'
  r'(?:[ Tt](\d{2}):(\d{2})(?::(\d{2})(?:[.,](\d+))?)?'
  r' ?([Zz]|[+-]\d{2}:\d{2}(?::\d{2})?)?)?$',
);

/// The offset of a zone written in a measurements file, or null when it is
/// not a real one (I003, D-060). `Z` and `±HH:MM` follow [parseUtcOffset]
/// (−12:00 to +14:00, in 15-minute steps); `-00:00` is UTC with the local
/// offset unknown ([importOffsetUnknown]). `±HH:MM:SS` with seconds `00` is
/// that minute offset. With other seconds it is an old local mean time
/// (`+00:19:32`, Amsterdam until 1937): such offsets were never in
/// 15-minute steps, so only the range is checked, and the moment is kept
/// exactly, to the second.
Duration? importUtcOffset(String text) {
  final t = text.toUpperCase();
  if (RegExp(r'^[+-]\d{2}:\d{2}:\d{2}$').hasMatch(t)) {
    final sec = int.parse(t.substring(7));
    if (sec == 0) return importUtcOffset(t.substring(0, 6));
    final h = int.parse(t.substring(1, 3));
    final mi = int.parse(t.substring(4, 6));
    if (mi > 59 || sec > 59) return null;
    final total = (h * 60 + mi) * 60 + sec;
    final negative = t.startsWith('-');
    if (total > (negative ? 12 : 14) * 3600) return null;
    return Duration(seconds: negative ? -total : total);
  }
  final minutes = parseUtcOffset(t);
  return minutes == null ? null : Duration(minutes: minutes);
}

/// True for `-00:00` (and `-00:00:00`): RFC 3339's "the time is in UTC,
/// the local offset is not known" (I003, D-060, I002 review L-3).
bool importOffsetUnknown(String text) =>
    text == '-00:00' || text == '-00:00:00';
final RegExp _bpGrammar = RegExp(r'^([^/\s]+)\s*/\s*([^/\s]+)$');

/// The parts of [line], each trimmed. A part in double quotes may hold the
/// separator, and `""` inside it is one quote, as spreadsheet programs
/// write them ("Body fat, as the device showed" in a comma file; review
/// I001). A quote that is not closed, or text after the closing quote,
/// leaves the part as written up to the next separator.
List<String> _cells(String line, String sep) {
  final cells = <String>[];
  var i = 0;
  while (true) {
    var j = i;
    while (j < line.length && (line[j] == ' ' || line[j] == '\t')) {
      j++;
    }
    if (j < line.length && line[j] == '"') {
      final quoted = StringBuffer();
      var k = j + 1;
      var closed = false;
      while (k < line.length) {
        if (line[k] == '"') {
          if (k + 1 < line.length && line[k + 1] == '"') {
            quoted.write('"');
            k += 2;
            continue;
          }
          closed = true;
          k++;
          break;
        }
        quoted.write(line[k]);
        k++;
      }
      var m = k;
      while (m < line.length && (line[m] == ' ' || line[m] == '\t')) {
        m++;
      }
      if (closed && (m == line.length || line[m] == sep)) {
        cells.add(quoted.toString().trim());
        if (m == line.length) break;
        i = m + 1;
        continue;
      }
    }
    final next = line.indexOf(sep, i);
    cells.add((next < 0 ? line.substring(i) : line.substring(i, next)).trim());
    if (next < 0) break;
    i = next + 1;
  }
  // Empty parts after the fourth (a spreadsheet's trailing separators).
  while (cells.length > 4 && cells.last.isEmpty) {
    cells.removeLast();
  }
  return cells;
}

/// Reads [text] (the whole file) into a preview. Pure: nothing is written
/// and the clock is [nowUtc]. [kindNames] comes from [importKindNames];
/// [existing] from [importKeysOf]. Every [chunk] lines it awaits [pause]
/// (a timer by default), so a screen keeps drawing while 10,000 lines are
/// read.
Future<ImportPreview> previewMeasurementCsv(
  String text, {
  required DateTime nowUtc,
  required Map<String, RecordKind> kindNames,
  Set<String> existing = const {},
  LocalZone zone = const SystemLocalZone(),
  int chunk = 500,
  Future<void> Function()? pause,
}) async {
  final body = text.startsWith('\uFEFF') ? text.substring(1) : text;
  final lines = body.split(_lineBreak);
  String? sep;
  var header = false;
  var notRead = 0;
  final rows = <ImportRow>[];
  final seen = <String, int>{};
  final wait = pause ?? () => Future<void>.delayed(Duration.zero);
  var sinceBreak = 0;
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (line.trim().isEmpty) continue;
    if (sep == null) {
      sep = line.contains(';') ? ';' : ',';
      final first = _cells(line, sep);
      if (first.length == 4 &&
          first.every((c) => _headerNames.contains(foldImportName(c)))) {
        header = true;
        continue;
      }
    }
    final cells = _cells(line, sep);
    if (cells.every((c) => c.isEmpty)) continue;
    if (rows.length >= maxImportRows) {
      notRead++;
      continue;
    }
    if (++sinceBreak >= chunk) {
      sinceBreak = 0;
      await wait();
    }
    final row = cells.length == 4
        ? ImportRow._(
            line: i + 1,
            date: cells[0],
            kindText: cells[1],
            value: cells[2],
            unitText: cells[3],
          )
        : ImportRow._(
            line: i + 1,
            date: line.trim(),
            kindText: '',
            value: '',
            unitText: '',
          );
    rows.add(row);
    if (cells.length != 4) {
      row.skip =
          sep == ',' &&
              cells.length == 5 &&
              _digits.hasMatch(cells[2]) &&
              _digits.hasMatch(cells[3])
          ? ImportSkip.decimalCommaNeedsSemicolon
          : ImportSkip.columns;
      continue;
    }
    row.skip = _readRow(row, nowUtc, kindNames, zone);
    if (row.skip != null) continue;
    final key = row._key!;
    if (existing.contains(key)) {
      row.skip = ImportSkip.duplicateOfRecord;
    } else if (seen[key] case final earlier?) {
      row.skip = ImportSkip.duplicateOfRow;
      row.sameAsLine = earlier;
    } else {
      seen[key] = row.line;
    }
  }
  return ImportPreview._(
    rows: rows,
    separator: sep ?? ',',
    hasHeader: header,
    notRead: notRead,
  );
}

/// Fills [row] from its four parts, or says why it is skipped: the date
/// first, then the kind, the unit and the value.
ImportSkip? _readRow(
  ImportRow row,
  DateTime nowUtc,
  Map<String, RecordKind> kindNames,
  LocalZone zone,
) {
  // The kind is looked up first, so a line skipped for its date still
  // names its kind in the page's language rather than as the file wrote
  // it (Q011 review); the reasons keep their order: the date first.
  row.kind = kindNames[foldImportName(row.kindText)];
  final m = _dateGrammar.firstMatch(row.date);
  if (m == null) return ImportSkip.dateFormat;
  final y = int.parse(m[1]!), mo = int.parse(m[2]!), d = int.parse(m[3]!);
  final day = DateTime.utc(y, mo, d);
  if (day.year != y || day.month != mo || day.day != d) {
    return ImportSkip.dateImpossible;
  }
  // A date alone is read so the person is told the time is missing, not
  // that the date is malformed; it is never given a time of its own.
  if (m[4] == null) return ImportSkip.timeMissing;
  final hour = int.parse(m[4]!), minute = int.parse(m[5]!);
  final second = m[6] == null ? 0 : int.parse(m[6]!);
  // 24:00 is ISO 8601's end of the day: the same moment as 00:00 of the
  // next day. It is not moved there for the person; the reason says how to
  // write it (Q013, I002 review L-2).
  if (hour == 24 &&
      minute == 0 &&
      second == 0 &&
      (m[7] ?? '').replaceAll('0', '').isEmpty) {
    final next = day.add(const Duration(days: 1));
    // The reason says to write 00:00 of the next day; that line must then
    // be read. When it would still be skipped (a zone that is not real,
    // the future, a midnight the clock skipped), that reason is given
    // instead, so 24:00 never hides it (Q013 review).
    if (next.year > 9999) return ImportSkip.future;
    final zoneText = m[8]?.toUpperCase();
    final nextOffset = zoneText == null ? null : importUtcOffset(zoneText);
    if (zoneText != null && nextOffset == null) {
      row.offsetText = zoneText;
      return ImportSkip.offsetImpossible;
    }
    String two(int v) => v.toString().padLeft(2, '0');
    final (_, nextProblem, _) = _momentOf(
      DateTime.utc(next.year, next.month, next.day),
      nextOffset,
      nowUtc,
      zone,
    );
    if (nextProblem != null) return nextProblem;
    final written = row.date.substring(10);
    row.nextDayText =
        '${next.year.toString().padLeft(4, '0')}-${two(next.month)}-'
        '${two(next.day)}${written[0]}00${written.substring(3)}';
    return ImportSkip.endOfDay;
  }
  if (hour > 23 || minute > 59 || second > 59) {
    return ImportSkip.dateImpossible;
  }
  // A fraction of only zeros is that exact second; any other fraction
  // would have to be rounded or cut, and no time is changed (I002).
  if (m[7] case final f? when f.replaceAll('0', '').isNotEmpty) {
    return ImportSkip.fractionOfSecond;
  }
  final offset = m[8]?.toUpperCase();
  if (offset != null) {
    row.offsetText = offset;
    final written = importUtcOffset(offset);
    if (written == null) return ImportSkip.offsetImpossible;
    row.writtenOffset = written;
    row.offsetUnknown = importOffsetUnknown(offset);
  }
  row.hasSeconds = m[6] != null;
  final (at, timeProblem, localMean) = _momentOf(
    DateTime.utc(y, mo, d, hour, minute, second),
    row.writtenOffset,
    nowUtc,
    zone,
  );
  if (timeProblem != null) return timeProblem;
  row.at = at;
  row.localMeanOffset = localMean;
  if (row.writtenOffset != null) row.deviceOffset = _offsetAt(zone, at!);
  final kind = row.kind;
  if (kind == null) return ImportSkip.unknownKind;
  if (row.unitText.isEmpty) return ImportSkip.unitMissing;
  final unit = kind.units
      .where((u) => u.toLowerCase() == row.unitText.toLowerCase())
      .firstOrNull;
  if (unit == null) return ImportSkip.unitNotCanonical;
  row.unit = unit;
  if (row.value.isEmpty) return ImportSkip.emptyValue;
  if (kind == RecordKind.bloodPressure) {
    final bp = _bpGrammar.firstMatch(row.value);
    if (bp == null) return ImportSkip.bloodPressureFormat;
    final sys = _importNumber(bp[1]!);
    final dia = _importNumber(bp[2]!);
    if (sys.$2 != null) return sys.$2;
    if (dia.$2 != null) return dia.$2;
    if (sys.$1! <= 0 || dia.$1! <= 0) return ImportSkip.outsideLimits;
    // The upper number is larger by definition (an entry rule, D-018).
    if (sys.$1! <= dia.$1!) return ImportSkip.bloodPressureOrder;
    row.systolic = sys.$1;
    row.diastolic = dia.$1;
    row.systolicText = bp[1];
    row.diastolicText = bp[2];
    return null;
  }
  final (v, problem) = _importNumber(row.value);
  if (problem != null) return problem;
  final upper = importUpperLimit(kind);
  if (v! <= 0 || (upper != null && v > upper)) return ImportSkip.outsideLimits;
  row.number = v;
  return null;
}

/// The moment of [wall] (the line's date and time, its fields read as
/// UTC) or why it is skipped, and this device's offset then when it has
/// seconds (an old local mean time; null otherwise).
///
/// With a zone ([offset]) the moment is [wall] minus it, exactly, to the
/// second (also `+00:19:32`). Without one, the minute goes through the
/// typed-entry rules (`parseMeasuredAt`: clock changes, before 1900, the
/// future), then the seconds are added. When the device's offset at that
/// moment has seconds, the moment is taken from the full offset instead,
/// so the device's clock reads exactly the written time (I003, D-060). Since
/// S003 (D-061) typed entry keeps that offset's seconds as well, so a line
/// and a typed entry for the same minute are the same moment. The future
/// and 1900 are checked again with the seconds.
(DateTime?, ImportSkip?, Duration?) _momentOf(
  DateTime wall,
  Duration? offset,
  DateTime nowUtc,
  LocalZone zone,
) {
  if (offset != null) {
    final at = wall.subtract(offset);
    if (at.isBefore(earliestMeasuredAt)) {
      return (null, ImportSkip.dateTooOld, null);
    }
    if (isFutureTime(at, nowUtc)) return (null, ImportSkip.future, null);
    return (at, null, null);
  }
  final DateTime minuteAt;
  try {
    String two(int v) => v.toString().padLeft(2, '0');
    minuteAt = parseMeasuredAt(
      '${wall.year.toString().padLeft(4, '0')}-${two(wall.month)}-'
      '${two(wall.day)} ${two(wall.hour)}:${two(wall.minute)}',
      nowUtc: nowUtc,
      zone: zone,
    )!;
  } on InputError catch (e) {
    return (
      null,
      switch (e.code) {
        'TIME_DOES_NOT_EXIST' => ImportSkip.timeDoesNotExist,
        'TIME_AMBIGUOUS' => ImportSkip.timeAmbiguous,
        'TIME_TOO_OLD' => ImportSkip.dateTooOld,
        'FUTURE_TIME' => ImportSkip.future,
        _ => ImportSkip.dateImpossible,
      },
      null,
    );
  }
  var at = minuteAt.add(Duration(seconds: wall.second));
  Duration? localMean;
  final off = _offsetAt(zone, minuteAt);
  if (off.inSeconds % 60 != 0) {
    // Take the moment from the full offset (typed entry already did for
    // the minute, D-061), and once more from the offset at that moment
    // should the two differ (a change within the minute).
    at = wall.subtract(off);
    final again = _offsetAt(zone, at);
    if (again != off) at = wall.subtract(again);
    localMean = _offsetAt(zone, at);
    if (localMean.inSeconds % 60 == 0) localMean = null;
  }
  if (at.isBefore(earliestMeasuredAt)) {
    return (null, ImportSkip.dateTooOld, null);
  }
  if (isFutureTime(at, nowUtc)) return (null, ImportSkip.future, null);
  return (at, null, localMean);
}

/// This device's offset at [utc] by [zone], to the second: the wall
/// clock's fields read as UTC, minus the instant (a local DateTime's
/// difference would be 0).
Duration _offsetAt(LocalZone zone, DateTime utc) {
  final l = zone.toLocal(utc);
  return DateTime.utc(
    l.year,
    l.month,
    l.day,
    l.hour,
    l.minute,
    l.second,
  ).difference(utc);
}

/// A value as in the file: digits with one decimal mark, no spaces inside.
/// A sign makes it 0 or less, which no measurement is.
(double?, ImportSkip?) _importNumber(String raw) {
  final t = raw.trim();
  if (t.isEmpty) return (null, ImportSkip.emptyValue);
  if (RegExp(r'^[-−]\s*\d').hasMatch(t)) {
    return (null, ImportSkip.outsideLimits);
  }
  if (t.contains(RegExp(r'\s'))) return (null, ImportSkip.notANumber);
  try {
    final v = parseLabDecimal(t);
    if (!v.isFinite) return (null, ImportSkip.notANumber);
    return (v, null);
  } on InputError catch (e) {
    return (
      null,
      e.code == 'AMBIGUOUS_SEPARATOR'
          ? ImportSkip.ambiguousSeparator
          : ImportSkip.notANumber,
    );
  }
}

/// What a confirmed import wrote.
class ImportOutcome {
  const ImportOutcome({
    required this.added,
    required this.skipped,
    required this.importedAt,
  });

  /// Records written.
  final int added;

  /// Lines not added: the preview's skipped lines, plus lines saved
  /// meanwhile by another entry (then already saved).
  final int skipped;

  /// The records' `recorded_at`.
  final DateTime importedAt;
}

/// The save of a confirmed import stopped part way (a disk error): [saved]
/// records landed before it, the rest did not.
class ImportSaveFailed implements Exception, CodedError {
  const ImportSaveFailed(this.code, this.saved, this.total);

  @override
  final String code;
  final int saved;
  final int total;

  @override
  String toString() => 'ImportSaveFailed($code, $saved of $total)';
}

/// Measurements from a file (I001).
mixin _ImportUseCases on _HeartbeatCore {
  /// Reads [text] against the profile's saved measurements. Writes
  /// nothing.
  Future<ImportPreview> previewMeasurementImport({
    required String profileId,
    required String text,
    required Map<String, RecordKind> kindNames,
    LocalZone zone = const SystemLocalZone(),
    Future<void> Function()? pause,
  }) async => previewMeasurementCsv(
    text,
    nowUtc: clock.nowUtc(),
    kindNames: kindNames,
    existing: importKeysOf(await repository.records(profileId)),
    zone: zone,
    pause: pause,
  );

  /// Writes the lines [preview] marked "will be added" as measurement
  /// records, through the save queue in one batch. Each is an observed fact
  /// the person supplied (body fat stays the device's estimate, reported,
  /// D-048), with provenance `imported`, [fileName] and the import time.
  /// A line saved meanwhile by another entry is now a duplicate and is not
  /// written. Every store the app writes to saves the batch all or nothing
  /// (I003): a failed write throws its own error and keeps none of it.
  /// [ImportSaveFailed] remains for a store that cannot batch and stops
  /// part way.
  Future<ImportOutcome> saveMeasurementImport({
    required String profileId,
    required ImportPreview preview,
    required String fileName,
  }) async {
    final now = clock.nowUtc();
    final existing = importKeysOf(await repository.records(profileId));
    final name = importFileName(fileName);
    final records = <HealthRecord>[];
    for (final row in preview.rows) {
      if (!row.willBeAdded || existing.contains(row._key)) continue;
      records.add(_importedRecord(profileId, row, name, now));
    }
    try {
      await repository.appendRecords(records);
    } on Object catch (e) {
      final ids = {for (final r in records) r.id};
      final landed = (await repository.records(profileId))
          .where((r) => ids.contains(r.id))
          .length;
      if (landed == 0) rethrow;
      throw ImportSaveFailed(
        e is CodedError ? e.code : 'IMPORT_SAVE_FAILED',
        landed,
        records.length,
      );
    }
    return ImportOutcome(
      added: records.length,
      skipped: preview.rows.length - records.length,
      importedAt: now,
    );
  }

  HealthRecord _importedRecord(
    String profileId,
    ImportRow row,
    String fileName,
    DateTime now,
  ) {
    final kind = row.kind!;
    final bp = kind == RecordKind.bloodPressure;
    return HealthRecord(
      id: _ids.newId(),
      profileId: profileId,
      kind: kind,
      state: kind.isDeviceEstimate
          ? RecordState.reported
          : RecordState.observed,
      valueStatus: ValueStatus.present,
      quantity: bp ? null : Quantity(row.number!, row.unit),
      originalText: bp ? null : row.value,
      provenance: Provenance(
        kind: ProvenanceKind.imported,
        sourceId: fileName,
        sourceVersion: measurementsCsvFormat,
      ),
      observedAt: row.at!,
      recordedAt: now,
      details: bp
          ? BloodPressureDetails(
              systolic: row.systolic!,
              diastolic: row.diastolic!,
              unit: row.unit!,
              systolicText: row.systolicText!,
              diastolicText: row.diastolicText!,
            )
          : null,
      schemaVersion: HealthRecord.writeSchemaFor(kind),
    );
  }
}

/// Control characters (line breaks, tabs, C0 and C1) and the invisible
/// marks that reorder text right-to-left (U+200E/F, U+202A–E, U+2066–9).
final RegExp _hiddenMarks = RegExp(
  r'[\u0000-\u001f\u007f-\u009f\u200e\u200f\u202a-\u202e\u2066-\u2069]',
);

/// Text from the file as shown on screen: control characters and
/// direction marks become "�" (they could hide or reorder what is shown
/// around them), and at most [max] characters, then "…" (one 2 MB line
/// must not stall the preview; review I001). The file and the parse keep
/// the text as written.
String importShownText(String text, {int max = 120}) {
  final clean = text.replaceAll(_hiddenMarks, '\uFFFD');
  final runes = clean.runes;
  return runes.length <= max
      ? clean
      : '${String.fromCharCodes(runes.take(max))}…';
}

/// The file's name as kept in provenance and shown: control characters
/// and direction marks removed (review I001), trimmed, at most
/// [maxImportFileNameLength] characters; "file" when there is none.
String importFileName(String name) {
  final t = name.replaceAll(_hiddenMarks, '').trim();
  if (t.isEmpty) return 'file';
  final runes = t.runes.toList();
  return runes.length <= maxImportFileNameLength
      ? t
      : String.fromCharCodes(runes.take(maxImportFileNameLength));
}
