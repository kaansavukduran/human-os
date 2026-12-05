// S003 (D-061): typed entry keeps the exact moment in a zone whose
// historical offset had seconds (Istanbul +01:56:56 before October 1910),
// so a typed entry and an imported line for the same minute are one moment
// and the import calls the line a duplicate (I003 note, I002 review L-1).
// Whole-minute zones and their clock changes are unchanged. Rule zones
// keep the results independent of the host; one test also uses this
// device's zone (run under TZ=Europe/Istanbul it has the seconds offset).
// Synthetic data only.
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/application/heartbeat_service.dart';
import 'package:human_health_os/src/application/measured_at.dart';
import 'package:human_health_os/src/core/ids.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/domain/records/health_record.dart';
import 'package:human_health_os/src/l10n/strings.dart';

final now = DateTime.utc(2026, 12, 5, 10);

const lmt = Duration(hours: 1, minutes: 56, seconds: 56);

/// Istanbul's rules as the zone database has them: local mean time
/// +01:56:56 until 1910-09-30 22:03:04 UTC (the clock then read
/// 1910-10-01 00:03:04), +02:00 after.
const istanbul = OffsetRuleZone(_istanbul);
Duration _istanbul(DateTime u) =>
    u.isBefore(DateTime.utc(1910, 9, 30, 22, 3, 4))
    ? lmt
    : const Duration(hours: 2);

/// New York in 2026: −05:00, −04:00 from 8 March 07:00 UTC to 1 November
/// 06:00 UTC.
const newYork = OffsetRuleZone(_newYork);
Duration _newYork(DateTime u) =>
    !u.isBefore(DateTime.utc(2026, 3, 8, 7)) &&
        u.isBefore(DateTime.utc(2026, 11, 1, 6))
    ? const Duration(hours: -4)
    : const Duration(hours: -5);

class FixedClock implements Clock {
  FixedClock(this.now);
  final DateTime now;
  @override
  DateTime nowUtc() => now;
}

final names = importKindNames([
  for (final lang in AppLang.values)
    for (final k in importableKinds) (k, S(lang).recordKind(k)),
]);

DateTime parse(String text, LocalZone zone) =>
    parseMeasuredAt(text, nowUtc: now, zone: zone)!;

void main() {
  group('typed entry in a zone whose offset had seconds', () {
    test('keeps the exact moment: 07:45 is 05:48:04 UTC, the clock reads '
        '07:45:00', () {
      final at = parse('1905-06-01 07:45', istanbul);
      expect(at, DateTime.utc(1905, 6, 1, 5, 48, 4));
      expect(istanbul.toLocal(at), DateTime.utc(1905, 6, 1, 7, 45));
      expect(istanbul.instantsFor(1905, 6, 1, 7, 45), [
        DateTime.utc(1905, 6, 1, 5, 48, 4),
      ]);
    });

    test('a correction opened with the stored time keeps it (G-48)', () {
      final at = parse('1905-06-01 07:45', istanbul);
      final shown = typedInZone(at, istanbul);
      expect(shown, '1905-06-01 07:45');
      expect(parse(shown, istanbul), at);
    });

    test('an explicit offset stays the typed minute offset', () {
      expect(
        parse('1905-06-01 07:45 +02:00', istanbul),
        DateTime.utc(1905, 6, 1, 5, 45),
      );
    });

    test('around the change of 1910: the last minute before it exists, the '
        'skipped minutes do not', () {
      // 23:59:00 under +01:56:56 is 22:02:04 UTC, before the change.
      expect(
        parse('1910-09-30 23:59', istanbul),
        DateTime.utc(1910, 9, 30, 22, 2, 4),
      );
      // The clock jumped from 24:00:00 to 00:03:04: 00:00 … 00:03 never
      // happened.
      for (final t in ['00:00', '00:01', '00:03']) {
        expect(
          () => parse('1910-10-01 $t', istanbul),
          throwsA(
            isA<InputError>().having(
              (e) => e.code,
              'code',
              'TIME_DOES_NOT_EXIST',
            ),
          ),
          reason: t,
        );
      }
      expect(
        parse('1910-10-01 00:04', istanbul),
        DateTime.utc(1910, 9, 30, 22, 4),
      );
    });
  });

  group('whole-minute zones are unchanged', () {
    test('New York: an ordinary time, the skipped hour, the repeated hour', () {
      expect(
        parse('2026-06-01 07:45', newYork),
        DateTime.utc(2026, 6, 1, 11, 45),
      );
      expect(
        () => parse('2026-03-08 02:30', newYork),
        throwsA(
          isA<InputError>().having((e) => e.code, 'c', 'TIME_DOES_NOT_EXIST'),
        ),
      );
      expect(
        () => parse('2026-11-01 01:30', newYork),
        throwsA(isA<InputError>().having((e) => e.code, 'c', 'TIME_AMBIGUOUS')),
      );
      expect(
        parse('2026-11-01 01:30 -04:00', newYork),
        DateTime.utc(2026, 11, 1, 5, 30),
      );
    });

    test('Istanbul after 1910: whole minutes, seconds 0', () {
      final at = parse('1926-06-01 07:45', istanbul);
      expect(at, DateTime.utc(1926, 6, 1, 5, 45));
      expect(at.second, 0);
    });
  });

  test('this device\'s zone: the clock reads exactly the typed time, also '
      'on a date when its offset had seconds', () {
    const zone = SystemLocalZone();
    for (final text in [
      '1905-06-01 07:45',
      '1909-12-31 23:59',
      '1926-06-01 07:45',
      '2026-06-01 07:45',
    ]) {
      final at = parse(text, zone);
      final l = zone.toLocal(at);
      expect(
        [l.year, l.month, l.day, l.hour, l.minute, l.second],
        [
          int.parse(text.substring(0, 4)),
          int.parse(text.substring(5, 7)),
          int.parse(text.substring(8, 10)),
          int.parse(text.substring(11, 13)),
          int.parse(text.substring(14, 16)),
          0,
        ],
        reason: text,
      );
    }
  });

  test('a typed entry and an imported line for the same minute are one '
      'moment: the line is a duplicate', () async {
    final repo = inMemoryRepository();
    await repo.open();
    final svc = HeartbeatService(repo, clock: FixedClock(now));
    final me = (await svc.ensureSelfProfile()).id;
    final typed = await svc.recordMeasurement(
      profileId: me,
      kind: RecordKind.restingHeartRate,
      input: const MeasurementInput(value: '57', when: '1905-06-01 07:45'),
      zone: istanbul,
    );
    expect(typed.observedAt, DateTime.utc(1905, 6, 1, 5, 48, 4));
    final p = await svc.previewMeasurementImport(
      profileId: me,
      text:
          '1905-06-01 07:45,vital.resting_heart_rate,57,bpm\n'
          '1905-06-01 07:45:00,vital.resting_heart_rate,57,bpm\n'
          '1905-06-01T05:48:04Z,vital.resting_heart_rate,57,bpm\n',
      kindNames: names,
      zone: istanbul,
    );
    expect([
      for (final r in p.rows) r.skip,
    ], everyElement(ImportSkip.duplicateOfRecord));
    expect(p.toAdd, 0);
  });
}
