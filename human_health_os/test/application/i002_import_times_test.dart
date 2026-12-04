// I002: the measurements file reads times with seconds and ISO 8601 times
// (no zone, `Z` or an offset). Seconds are kept exactly and never added;
// a zone names an exact instant; a fraction of a second is skipped, never
// rounded; the clock-change, future and before-1900 rules hold as for
// HH:MM; a date alone is still skipped. Synthetic data only.
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/application/heartbeat_service.dart';
import 'package:human_health_os/src/application/measured_at.dart';
import 'package:human_health_os/src/l10n/strings.dart';

final names = importKindNames([
  for (final lang in AppLang.values)
    for (final k in importableKinds) (k, S(lang).recordKind(k)),
]);

final now = DateTime.utc(2026, 12, 3, 10);

const utc = OffsetRuleZone(_zero);
Duration _zero(DateTime _) => Duration.zero;

/// A device at UTC−05:00 all year.
const newYork = OffsetRuleZone(_minus5);
Duration _minus5(DateTime _) => const Duration(hours: -5);

/// +1, moving to +2 at 01:00 UTC on 2026-03-29 and back at 01:00 UTC on
/// 2026-10-25 (Central European rules).
const cet = OffsetRuleZone(_cet);
Duration _cet(DateTime u) =>
    u.isBefore(DateTime.utc(2026, 3, 29, 1)) ||
        !u.isBefore(DateTime.utc(2026, 10, 25, 1))
    ? const Duration(hours: 1)
    : const Duration(hours: 2);

Future<ImportPreview> read(String text, {LocalZone zone = utc}) =>
    previewMeasurementCsv(text, nowUtc: now, kindNames: names, zone: zone);

Future<ImportRow> one(String date, {LocalZone zone = utc}) async =>
    (await read('$date,body.weight,72.4,kg\n', zone: zone)).rows.single;

void main() {
  group('seconds', () {
    test('HH:MM:SS is read in this device\'s zone and kept exactly', () async {
      final r = await one('2026-11-30 07:45:30');
      expect(r.skip, isNull);
      expect(r.at, DateTime.utc(2026, 11, 30, 7, 45, 30));
      expect(r.hasSeconds, isTrue);
      expect(r.offsetText, isNull);
      expect(r.localText, isNull);
      final ny = await one('2026-11-30 07:45:30', zone: newYork);
      expect(ny.at, DateTime.utc(2026, 11, 30, 12, 45, 30));
      final ist = await one(
        '2026-11-30 07:45:59',
        zone: const OffsetRuleZone(_plus3),
      );
      expect(ist.at, DateTime.utc(2026, 11, 30, 4, 45, 59));
    });

    test('HH:MM stays as it is: no seconds are added', () async {
      final r = await one('2026-11-30 07:45');
      expect(r.at, DateTime.utc(2026, 11, 30, 7, 45));
      expect(r.at!.second, 0);
      expect(r.hasSeconds, isFalse);
    });

    test(':00 seconds are written, so they are kept as written', () async {
      final r = await one('2026-11-30 07:45:00');
      expect(r.at, DateTime.utc(2026, 11, 30, 7, 45));
      expect(r.hasSeconds, isTrue);
    });

    test('seconds 60 or more are not on the calendar', () async {
      expect(
        (await one('2026-11-30 07:45:60')).skip,
        ImportSkip.dateImpossible,
      );
    });

    test('two lines one second apart are not duplicates; the same moment '
        'written two ways is', () async {
      final p = await read(
        '2026-11-30 07:45:30,body.weight,72.4,kg\n'
        '2026-11-30 07:45:31,body.weight,72.4,kg\n'
        '2026-11-30T10:45:30+03:00,body.weight,72.4,kg\n',
      );
      expect(p.rows[0].skip, isNull);
      expect(p.rows[1].skip, isNull);
      expect(p.rows[2].skip, ImportSkip.duplicateOfRow);
      expect(p.rows[2].sameAsLine, 1);
    });
  });

  group('ISO 8601', () {
    test('without a zone: local time, like the space form', () async {
      for (final d in [
        '2026-11-30T07:45',
        '2026-11-30t07:45',
        '2026-11-30T07:45:00',
      ]) {
        final r = await one(d, zone: newYork);
        expect(r.skip, isNull, reason: d);
        expect(r.at, DateTime.utc(2026, 11, 30, 12, 45), reason: d);
        expect(r.offsetText, isNull, reason: d);
      }
      expect((await one('2026-11-30T07:45')).hasSeconds, isFalse);
    });

    test('Z and an offset name an exact instant, whatever the device\'s '
        'zone', () async {
      for (final zone in [utc, newYork, cet]) {
        expect(
          (await one('2026-11-30T07:45:30Z', zone: zone)).at,
          DateTime.utc(2026, 11, 30, 7, 45, 30),
        );
        expect(
          (await one('2026-11-30T07:45:30z', zone: zone)).at,
          DateTime.utc(2026, 11, 30, 7, 45, 30),
        );
        expect(
          (await one('2026-11-30T10:45:30+03:00', zone: zone)).at,
          DateTime.utc(2026, 11, 30, 7, 45, 30),
        );
        expect(
          (await one('2026-11-30T02:45:30-05:00', zone: zone)).at,
          DateTime.utc(2026, 11, 30, 7, 45, 30),
        );
        expect(
          (await one('2026-11-30 13:15:30+05:30', zone: zone)).at,
          DateTime.utc(2026, 11, 30, 7, 45, 30),
        );
      }
    });

    test('the preview shows it in this device\'s time and knows when the '
        'zones differ; seconds only when written', () async {
      final r = await one('2026-11-30T10:45:30+03:00', zone: newYork);
      expect(r.offsetText, '+03:00');
      expect(r.writtenOffset, const Duration(hours: 3));
      expect(r.deviceOffset, const Duration(hours: -5));
      expect(r.offsetDiffers, isTrue);
      expect(r.localText, '2026-11-30 02:45:30');
      final same = await one('2026-11-30T02:45-05:00', zone: newYork);
      expect(same.offsetDiffers, isFalse);
      expect(same.localText, '2026-11-30 02:45');
      // The device's offset is the one in force at that moment.
      final summer = await one('2026-07-01T08:00:00Z', zone: cet);
      expect(summer.deviceOffset, const Duration(hours: 2));
      expect(summer.localText, '2026-07-01 10:00:00');
      final winter = await one('2026-01-01T08:00:00Z', zone: cet);
      expect(winter.deviceOffset, const Duration(hours: 1));
    });

    test('this device\'s own zone (the process zone): the offset is the '
        'wall clock\'s, not 0', () async {
      final r = await one(
        '2026-03-01T08:15:30+03:00',
        zone: const SystemLocalZone(),
      );
      final at = DateTime.utc(2026, 3, 1, 5, 15, 30);
      expect(r.at, at);
      expect(r.deviceOffset, at.toLocal().timeZoneOffset);
      final l = at.toLocal();
      String two(int v) => v.toString().padLeft(2, '0');
      expect(
        r.localText,
        '${l.year}-${two(l.month)}-${two(l.day)} '
        '${two(l.hour)}:${two(l.minute)}:${two(l.second)}',
      );
    });

    test('a fraction of a second is skipped, never rounded; only zeros are '
        'the whole second', () async {
      expect(
        (await one('2026-11-30T07:45:30.5Z')).skip,
        ImportSkip.fractionOfSecond,
      );
      expect(
        (await one('2026-11-30T07:45:30.001')).skip,
        ImportSkip.fractionOfSecond,
      );
      final semi = await read('2026-11-30T07:45:30,25;body.weight;72;kg\n');
      expect(semi.rows.single.skip, ImportSkip.fractionOfSecond);
      final zeros = await one('2026-11-30T07:45:30.000Z');
      expect(zeros.skip, isNull);
      expect(zeros.at, DateTime.utc(2026, 11, 30, 7, 45, 30));
      // A fraction needs seconds before it.
      expect((await one('2026-11-30T07:45.5')).skip, ImportSkip.dateFormat);
    });

    test('an offset that is not a real one is skipped and named', () async {
      for (final o in ['+15:00', '+03:20', '-13:00', '+14:30']) {
        final r = await one('2026-11-30T07:45$o');
        expect(r.skip, ImportSkip.offsetImpossible, reason: o);
        expect(r.offsetText, o);
      }
      // Other spellings are not read as an offset.
      expect((await one('2026-11-30T07:45+0300')).skip, ImportSkip.dateFormat);
      expect((await one('2026-11-30T07:45+03')).skip, ImportSkip.dateFormat);
    });

    test('a date alone is still skipped; a T with no time is a format '
        'problem', () async {
      expect((await one('2026-11-30')).skip, ImportSkip.timeMissing);
      expect((await one('2026-11-30T')).skip, ImportSkip.dateFormat);
      expect((await one('2026-11-30Z')).skip, ImportSkip.dateFormat);
    });

    test('clock changes: a local time skipped or repeated is refused; an '
        'offset resolves it', () async {
      expect(
        (await one('2026-03-29T02:30:15', zone: cet)).skip,
        ImportSkip.timeDoesNotExist,
      );
      expect(
        (await one('2026-10-25 02:30:15', zone: cet)).skip,
        ImportSkip.timeAmbiguous,
      );
      final first = await one('2026-10-25T02:30:15+02:00', zone: cet);
      expect(first.at, DateTime.utc(2026, 10, 25, 0, 30, 15));
      final second = await one('2026-10-25T02:30:15+01:00', zone: cet);
      expect(second.at, DateTime.utc(2026, 10, 25, 1, 30, 15));
    });

    test('the future is checked with the seconds', () async {
      // Now is 10:00:00 UTC; five minutes' allowance, to the second.
      expect((await one('2026-12-03T10:05:00Z')).skip, isNull);
      expect((await one('2026-12-03T10:05:01Z')).skip, ImportSkip.future);
      expect((await one('2026-12-03 10:05:01')).skip, ImportSkip.future);
      expect((await one('2026-12-04T00:00:00+14:00')).skip, isNull);
      expect((await one('2026-12-03T10:05:01+00:00')).skip, ImportSkip.future);
    });

    test('before 1900, by the instant', () async {
      expect((await one('1899-12-31T23:59:59')).skip, ImportSkip.dateTooOld);
      expect(
        (await one('1900-01-01T00:30:00+01:00')).skip,
        ImportSkip.dateTooOld,
      );
      expect((await one('1900-01-01T00:00:00Z')).skip, isNull);
    });
  });

  group('words, EN and TR', () {
    for (final lang in AppLang.values) {
      final s = S(lang);
      test('$lang: the date format reason names seconds and ISO 8601', () {
        final r = s.fileImportSkipReason(ImportSkip.dateFormat);
        expect(r, contains('ISO 8601'));
        expect(r, contains(lang == AppLang.en ? 'seconds' : 'saniye'));
      });

      test('$lang: a fraction of a second and an impossible offset have '
          'their own reasons', () {
        final f = s.fileImportSkipReason(ImportSkip.fractionOfSecond);
        expect(f, contains('07:45:30'));
        expect(f, contains(lang == AppLang.en ? 'never rounds' : 'yuvarlamaz'));
        final o = s.fileImportSkipReason(
          ImportSkip.offsetImpossible,
          value: '+15:00',
        );
        expect(o, contains('“+15:00”'));
        expect(o, contains('UTC+14:00'));
      });

      test('$lang: the zone note says the device\'s time, and a different '
          'zone plainly', () {
        final same = s.fileImportZoneNote(
          local: '2026-11-30 10:45:30',
          written: const Duration(hours: 3),
          device: const Duration(hours: 3),
        );
        expect(same, contains(unbrokenId('2026-11-30 10:45:30')));
        expect(same, contains('UTC+03:00'));
        final differs = s.fileImportZoneNote(
          local: '2026-11-30 02:45:30',
          written: const Duration(hours: 3),
          device: const Duration(hours: -5),
        );
        expect(differs, contains('UTC+03:00'));
        expect(differs, contains('UTC−05:00'));
        expect(differs, contains(unbrokenId('2026-11-30 02:45:30')));
        expect(differs, isNot(same));
        expect(
          s.fileImportZoneNote(
            local: 'x',
            written: Duration.zero,
            device: const Duration(hours: 5, minutes: 30),
          ),
          allOf(contains('UTC'), contains('UTC+05:30')),
        );
      });

      test('$lang: the guide names seconds and ISO 8601 with zones', () {
        expect(s.fileImportDateRule, contains('07:45:30'));
        expect(s.fileImportIsoRule, contains('ISO 8601'));
        expect(s.fileImportIsoRule, contains('+03:00'));
        expect(s.fileImportIsoRule, contains('07:45:30.5'));
      });
    }
  });
}

Duration _plus3(DateTime _) => const Duration(hours: 3);
