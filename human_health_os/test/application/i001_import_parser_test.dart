// I001 (G-31 first slice): the measurements file parser. Synthetic data
// only. Separators, BOM, header, decimal comma, every skip reason,
// duplicates, the row limit and 10,000 lines under a time bound.
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/application/heartbeat_service.dart';
import 'package:human_health_os/src/application/measured_at.dart';
import 'package:human_health_os/src/domain/records/health_record.dart';
import 'package:human_health_os/src/l10n/strings.dart';

/// The names the app accepts: codes plus the English and Turkish names.
final names = importKindNames([
  for (final lang in AppLang.values)
    for (final k in importableKinds) (k, S(lang).recordKind(k)),
]);

final now = DateTime.utc(2026, 12, 3, 10);

Future<ImportPreview> read(
  String text, {
  Set<String> existing = const {},
  LocalZone zone = utc,
}) => previewMeasurementCsv(
  text,
  nowUtc: now,
  kindNames: names,
  existing: existing,
  zone: zone,
);

const utc = OffsetRuleZone(_zero);
Duration _zero(DateTime _) => Duration.zero;

ImportSkip? skipOf(ImportPreview p, [int i = 0]) => p.rows[i].skip;

void main() {
  test('every importable kind is named in English and Turkish, and no name '
      'fits two kinds', () {
    for (final k in importableKinds) {
      for (final lang in AppLang.values) {
        expect(
          names[foldImportName(S(lang).recordKind(k))],
          k,
          reason: '${k.code} $lang',
        );
      }
      expect(names[k.code], k);
    }
  });

  test('comma separated, with a header, three lines', () async {
    final p = await read(
      'date,kind,value,unit\n'
      '2026-11-30 07:45,body.weight,72.4,kg\n'
      '2026-11-30 21:15,Blood pressure,128/82,mmHg\n'
      '2026-12-01 08:10,glucose.capillary,5.4,mmol/L\n',
    );
    expect(p.hasHeader, isTrue);
    expect(p.separator, ',');
    expect(p.rows, hasLength(3));
    expect(p.toAdd, 3);
    expect(p.skipped, 0);
    final w = p.rows[0];
    expect(w.line, 2);
    expect(w.kind, RecordKind.bodyWeight);
    expect(w.number, 72.4);
    expect(w.unit, 'kg');
    expect(w.at, DateTime.utc(2026, 11, 30, 7, 45));
    final bp = p.rows[1];
    expect(bp.systolic, 128);
    expect(bp.diastolic, 82);
    expect(bp.at, DateTime.utc(2026, 11, 30, 21, 15));
    expect(p.rows[2].unit, 'mmol/L');
  });

  test('semicolons with a decimal comma, Turkish names and header, a BOM, '
      'CRLF line ends', () async {
    final p = await read(
      '﻿tarih;tür;değer;birim\r\n'
      '2026-11-30 07:45;Vücut ağırlığı;72,4;kg\r\n'
      '2026-11-30 07:50;VÜCUT SICAKLIĞI;36,6;°C\r\n'
      '2026-12-01 08:10;Kan şekeri (parmaktan ölçüm);95;mg/dL\r\n',
    );
    expect(p.hasHeader, isTrue);
    expect(p.separator, ';');
    expect(p.toAdd, 3);
    expect(p.rows[0].number, 72.4);
    expect(p.rows[1].kind, RecordKind.bodyTemperature);
    expect(p.rows[1].number, 36.6);
    expect(p.rows[2].unit, 'mg/dL');
  });

  test('no header: the first line is data; a dot decimal works with '
      'semicolons too; quotes and trailing separators are tolerated', () async {
    final p = await read(
      '2026-11-30 07:45;body.weight;72.4;kg\n'
      '"2026-11-29 07:45";"body.weight";"72.1";"kg";;\n'
      '\n'
      ';;;\n',
    );
    expect(p.hasHeader, isFalse);
    expect(p.rows, hasLength(2));
    expect(p.toAdd, 2);
    expect(p.rows[1].line, 2);
  });

  test('review I001: a quoted part may hold the separator, as spreadsheet '
      'programs write it', () async {
    final p = await read(
      '2026-11-30 07:45,"Body fat, as the device showed",22.5,%\n'
      '2026-11-30 07:46, "Vücut yağı, cihazın gösterdiği" ,22.6,%\n'
      '2026-11-30 07:47,body.weight,"72,4",kg\n'
      '2026-11-30 07:48,body.weight,"1,500",kg\n'
      '2026-11-30 07:49,"body.""weight",72,kg\n'
      '2026-11-30 07:50,"body.weight,72,kg\n'
      '2026-11-30 07:51,"body.weight"x,72,kg\n',
    );
    expect(p.rows, hasLength(7));
    expect(p.rows[0].kind, RecordKind.bodyFatPercentage);
    expect(p.rows[0].number, 22.5);
    expect(p.rows[1].kind, RecordKind.bodyFatPercentage);
    // A quoted decimal comma is not ambiguous; a possible thousands mark is.
    expect(p.rows[2].number, 72.4);
    expect(p.rows[2].value, '72,4');
    expect(skipOf(p, 3), ImportSkip.ambiguousSeparator);
    // "" is one quote inside a quoted part.
    expect(p.rows[4].kindText, 'body."weight');
    expect(skipOf(p, 4), ImportSkip.unknownKind);
    // An unclosed quote, or text after the closing quote: as written.
    expect(skipOf(p, 5), ImportSkip.unknownKind);
    expect(p.rows[5].kindText, '"body.weight');
    expect(skipOf(p, 6), ImportSkip.unknownKind);
    expect(p.toAdd, 3);
  });

  test('review I001: hostile text is shown short, with its hidden marks '
      'visible, and kept out of the file name', () async {
    final huge = 'x' * (2 * 1024 * 1024 - 1);
    final p = await read('$huge\n');
    expect(skipOf(p), ImportSkip.columns);
    final shown = importShownText(p.rows.single.date);
    expect(shown.runes.length, 121);
    expect(shown, endsWith('…'));
    // Right-to-left override, a line break, a NUL and an isolate mark.
    expect(
      importShownText('kg\u202E\n\u0000\u2066'),
      'kg\ufffd\ufffd\ufffd\ufffd',
    );
    expect(importShownText('=cmd|calc'), '=cmd|calc');
    expect(importFileName(' \u202Evsc.weights\n.csv '), 'vsc.weights.csv');
    expect(importFileName('\u202E\u0007'), 'file');
    expect(importFileName('a' * 300).length, maxImportFileNameLength);
  });

  test('I001 follow-up (review F-1, F-2): a date without a time is skipped '
      'with its own reason, and no time is made up for it', () async {
    final p = await read(
      '2026-11-30,body.weight,72.4,kg\n'
      '2026-11-30,Blood pressure,128/82,mmHg\n'
      // Today before noon: once skipped as "in the future".
      '2026-12-03,glucose.capillary,5.4,mmol/L\n'
      '2025-06-15,vital.resting_heart_rate,60,bpm\n'
      '2026-11-30 12:00,body.weight,72.4,kg\n',
    );
    for (final r in p.rows.take(4)) {
      expect(r.skip, ImportSkip.timeMissing, reason: 'line ${r.line}');
      expect(r.at, isNull, reason: 'line ${r.line}');
    }
    // A time written in the file is used as written, noon included.
    expect(skipOf(p, 4), isNull);
    expect(p.rows[4].at, DateTime.utc(2026, 11, 30, 12));
    expect(p.toAdd, 1);
    expect(p.skipped, 4);
  });

  test('I001 follow-up: the missing-time reason asks for the time, in '
      'English and Turkish, and names no made-up hour', () {
    final en = S(AppLang.en).fileImportSkipReason(ImportSkip.timeMissing);
    final tr = S(AppLang.tr).fileImportSkipReason(ImportSkip.timeMissing);
    expect(en, contains('no time'));
    expect(en, contains('only with the time it was taken'));
    expect(en, contains('add the time (HH:MM)'));
    expect(tr, contains('saati yok'));
    expect(tr, contains('yalnız alındığı saatle'));
    expect(tr, contains('saati (SS:DD) ekle'));
    for (final lang in AppLang.values) {
      final s = S(lang);
      for (final text in [
        s.fileImportSkipReason(ImportSkip.timeMissing),
        s.fileImportSkipReason(ImportSkip.future),
        s.fileImportDateRule,
        s.fileImportExampleNote,
        s.fileImportWillAdd,
      ]) {
        expect(text, isNot(contains('12:00')), reason: '$lang: $text');
      }
      // Every line of the guide's example gives its time.
      for (final line in s.fileImportExample.split('\n')) {
        expect(
          line,
          matches(RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}[,;]')),
          reason: '$lang: $line',
        );
      }
    }
  });

  test('a unit is matched without regard to letter case and kept in the '
      "app's spelling", () async {
    final p = await read('2026-11-30 07:45,glucose.capillary,95,MG/DL\n');
    expect(p.rows.single.unit, 'mg/dL');
  });

  group('every skip reason', () {
    Future<void> skips(String line, ImportSkip reason) async {
      final p = await read(line);
      expect(skipOf(p), reason, reason: line);
      expect(p.toAdd, 0);
    }

    test(
      'columns',
      () => skips('2026-11-30 07:45,body.weight,72\n', ImportSkip.columns),
    );
    test(
      'decimal comma with commas',
      () => skips(
        '2026-11-30 07:45,body.weight,72,4,kg\n',
        ImportSkip.decimalCommaNeedsSemicolon,
      ),
    );
    test(
      'date format',
      () => skips('30.11.2026,body.weight,72,kg\n', ImportSkip.dateFormat),
    );
    test(
      'empty date',
      () => skips(',body.weight,72,kg\n', ImportSkip.dateFormat),
    );
    test(
      'impossible date',
      () => skips('2026-02-30,body.weight,72,kg\n', ImportSkip.dateImpossible),
    );
    test(
      'impossible time',
      () => skips(
        '2026-11-30 25:10,body.weight,72,kg\n',
        ImportSkip.dateImpossible,
      ),
    );
    test(
      'too old',
      () =>
          skips('1899-12-31 07:45,body.weight,72,kg\n', ImportSkip.dateTooOld),
    );
    test(
      'future',
      () => skips('2026-12-04 07:45,body.weight,72,kg\n', ImportSkip.future),
    );
    test(
      'today later than now is ahead of now',
      () => skips('2026-12-03 11:00,body.weight,72,kg\n', ImportSkip.future),
    );
    test(
      'unknown kind',
      () => skips('2026-11-30 07:45,body.mass,72,kg\n', ImportSkip.unknownKind),
    );
    test(
      'unit missing',
      () => skips('2026-11-30 07:45,body.weight,72,\n', ImportSkip.unitMissing),
    );
    test(
      'not the canonical unit, never converted',
      () => skips(
        '2026-11-30 07:45,body.weight,159,lb\n',
        ImportSkip.unitNotCanonical,
      ),
    );
    test(
      'Fahrenheit',
      () => skips(
        '2026-11-30 07:45,vital.body_temperature,98.6,°F\n',
        ImportSkip.unitNotCanonical,
      ),
    );
    test(
      'empty value is never zero',
      () => skips('2026-11-30 07:45,body.weight,,kg\n', ImportSkip.emptyValue),
    );
    test(
      'not a number',
      () => skips(
        '2026-11-30 07:45,body.weight,heavy,kg\n',
        ImportSkip.notANumber,
      ),
    );
    test(
      'a space inside the number',
      () =>
          skips('2026-11-30 07:45;body.weight;7 2;kg\n', ImportSkip.notANumber),
    );
    test(
      'thousands or decimal, unclear',
      () => skips(
        '2026-11-30 07:45;body.weight;1.500;kg\n',
        ImportSkip.ambiguousSeparator,
      ),
    );
    test(
      'zero',
      () => skips(
        '2026-11-30 07:45,body.weight,0,kg\n',
        ImportSkip.outsideLimits,
      ),
    );
    test(
      'negative',
      () => skips(
        '2026-11-30 07:45,body.weight,-72,kg\n',
        ImportSkip.outsideLimits,
      ),
    );
    test(
      'weight above 700 kg',
      () => skips(
        '2026-11-30 07:45,body.weight,701,kg\n',
        ImportSkip.outsideLimits,
      ),
    );
    test(
      'SpO2 above 100 %',
      () => skips(
        '2026-11-30 07:45,vital.oxygen_saturation,101,%\n',
        ImportSkip.outsideLimits,
      ),
    );
    test(
      'blood pressure as one number',
      () => skips(
        '2026-11-30 07:45,vital.blood_pressure,128,mmHg\n',
        ImportSkip.bloodPressureFormat,
      ),
    );
    test(
      'blood pressure in the wrong order',
      () => skips(
        '2026-11-30 07:45,vital.blood_pressure,80/120,mmHg\n',
        ImportSkip.bloodPressureOrder,
      ),
    );
    test(
      'blood pressure with a zero',
      () => skips(
        '2026-11-30 07:45,vital.blood_pressure,120/0,mmHg\n',
        ImportSkip.outsideLimits,
      ),
    );
  });

  test('clock changes: a skipped and a repeated local time', () async {
    // A zone at +1 that moves to +2 at 01:00 UTC on 2026-03-29 and back
    // at 01:00 UTC on 2026-10-25 (Central European rules).
    Duration offset(DateTime u) =>
        u.isBefore(DateTime.utc(2026, 3, 29, 1)) ||
            !u.isBefore(DateTime.utc(2026, 10, 25, 1))
        ? const Duration(hours: 1)
        : const Duration(hours: 2);
    final p = await read(
      '2026-03-29 02:30,body.weight,72,kg\n'
      '2026-10-25 02:30,body.weight,72,kg\n',
      zone: OffsetRuleZone(offset),
    );
    expect(skipOf(p, 0), ImportSkip.timeDoesNotExist);
    expect(skipOf(p, 1), ImportSkip.timeAmbiguous);
  });

  test('duplicates: of a saved record and of an earlier line', () async {
    final saved = HealthRecord(
      id: 'r1',
      profileId: 'p',
      kind: RecordKind.bodyWeight,
      state: RecordState.observed,
      valueStatus: ValueStatus.present,
      quantity: const Quantity(72.4, 'kg'),
      originalText: '72.4',
      provenance: const Provenance.manual(),
      observedAt: DateTime.utc(2026, 11, 30, 7, 45),
      recordedAt: DateTime.utc(2026, 11, 30, 7, 46),
    );
    final p = await read(
      '2026-11-30 07:45,body.weight,72.40,kg\n'
      '2026-11-30 07:45,body.weight,72.5,kg\n'
      '2026-11-30 07:45;body.weight;72.5;kg\n'
      '2026-11-30 07:45,Body weight,72.5,kg\n'
      '2026-11-30 07:45,body.height,72.5,cm\n',
      existing: importKeysOf([saved]),
    );
    expect(skipOf(p, 0), ImportSkip.duplicateOfRecord);
    expect(skipOf(p, 1), isNull);
    // A line with semicolons in a comma file has one part.
    expect(skipOf(p, 2), ImportSkip.columns);
    expect(skipOf(p, 3), ImportSkip.duplicateOfRow);
    expect(p.rows[3].sameAsLine, 2);
    expect(skipOf(p, 4), isNull);
    expect(p.toAdd, 2);
    expect(p.skipped, 3);
  });

  test('a withdrawn record is not a duplicate', () async {
    final saved = HealthRecord(
      id: 'r1',
      profileId: 'p',
      kind: RecordKind.bodyWeight,
      state: RecordState.observed,
      valueStatus: ValueStatus.present,
      quantity: const Quantity(72.4, 'kg'),
      originalText: '72.4',
      provenance: const Provenance.manual(),
      observedAt: DateTime.utc(2026, 11, 30, 7, 45),
      recordedAt: DateTime.utc(2026, 11, 30, 7, 46),
    );
    final marker = HealthRecord(
      id: 'r2',
      profileId: 'p',
      kind: RecordKind.bodyWeight,
      state: RecordState.reported,
      valueStatus: ValueStatus.notApplicable,
      quantity: null,
      originalText: null,
      provenance: const Provenance.manual(),
      observedAt: saved.observedAt,
      recordedAt: DateTime.utc(2026, 11, 30, 8),
      supersedesId: 'r1',
      amendReason: AmendReason.enteredInError,
    );
    final p = await read(
      '2026-11-30 07:45,body.weight,72.4,kg\n',
      existing: importKeysOf([saved, marker]),
    );
    expect(p.toAdd, 1);
  });

  test('an empty file and a header alone have no rows', () async {
    expect((await read('')).rows, isEmpty);
    expect((await read('﻿\n\n')).rows, isEmpty);
    final h = await read('date;kind;value;unit\n');
    expect(h.rows, isEmpty);
    expect(h.hasHeader, isTrue);
  });

  test('the row limit: lines after 10,000 are not read', () async {
    final b = StringBuffer();
    final start = DateTime.utc(2020);
    for (var i = 0; i < maxImportRows + 25; i++) {
      final t = start.add(Duration(minutes: i));
      b.writeln(
        '${typedInZone(t, utc)},vital.resting_heart_rate,${50 + i % 40},bpm',
      );
    }
    final p = await read(b.toString());
    expect(p.rows, hasLength(maxImportRows));
    expect(p.notRead, 25);
    expect(p.rows.last.line, maxImportRows);
    expect(p.toAdd, maxImportRows);
  });

  test('10,000 lines read within the time bound, yielding while it reads', () async {
    final b = StringBuffer('date;kind;value;unit\n');
    final start = DateTime.utc(2021, 1, 1, 6);
    for (var i = 0; i < maxImportRows; i++) {
      final t = start.add(Duration(hours: i));
      b.writeln(
        '${typedInZone(t, utc)};${i.isEven ? 'Vücut ağırlığı' : 'body.weight'};'
        '${60 + i % 30},${i % 10};kg',
      );
    }
    var pauses = 0;
    final watch = Stopwatch()..start();
    final p = await previewMeasurementCsv(
      b.toString(),
      nowUtc: now,
      kindNames: names,
      zone: utc,
      pause: () async => pauses++,
    );
    watch.stop();
    expect(p.rows, hasLength(maxImportRows));
    expect(p.toAdd, maxImportRows);
    expect(pauses, greaterThanOrEqualTo(maxImportRows ~/ 500 - 1));
    expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
  });
}
