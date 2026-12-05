// I003 (D-060): two edge cases of a time zone in a measurements file.
// `-00:00` (RFC 3339: the time is in UTC, the local offset is not known)
// keeps its moment and is never called this device's zone (I002 review
// L-3). An offset with seconds (an old local mean time, `+00:19:32`), in
// the file or in this device's own zone rules at that date, keeps the
// exact moment, to the second, and is named (I002 review L-1). Zones are
// rule zones, so the results do not depend on the host. Synthetic data
// only.
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/application/heartbeat_service.dart';
import 'package:human_health_os/src/application/measured_at.dart';
import 'package:human_health_os/src/core/ids.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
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

/// Istanbul's rules as the zone database has them: local mean time
/// +01:56:56 until 1910-10-01 (then +02:00).
const istanbul = OffsetRuleZone(_istanbul);
Duration _istanbul(DateTime u) => u.isBefore(DateTime.utc(1910, 9, 30, 22))
    ? const Duration(hours: 1, minutes: 56, seconds: 56)
    : const Duration(hours: 2);

Future<ImportPreview> read(String text, {LocalZone zone = utc}) =>
    previewMeasurementCsv(text, nowUtc: now, kindNames: names, zone: zone);

Future<ImportRow> one(String date, {LocalZone zone = utc}) async =>
    (await read('$date,body.weight,72.4,kg\n', zone: zone)).rows.single;

class FixedClock implements Clock {
  FixedClock(this.now);
  DateTime now;
  @override
  DateTime nowUtc() => now;
}

/// The zone note the preview row shows, as the screen builds it.
String? noteOf(S s, ImportRow r) {
  final local = r.localText;
  if (local != null && r.offsetUnknown) {
    return s.fileImportZoneUnknownNote(local);
  }
  if (local != null) {
    return s.fileImportZoneNote(
      local: local,
      written: r.writtenOffset!,
      device: r.deviceOffset!,
    );
  }
  final lmt = r.localMeanOffset;
  return lmt == null ? null : s.fileImportLocalMeanNote(lmt);
}

void main() {
  group('-00:00: UTC, local zone not known (L-3)', () {
    test('the moment is the UTC one, the same as Z', () async {
      final r = await one('2026-11-30T07:45:30-00:00');
      expect(r.skip, isNull);
      expect(r.at, DateTime.utc(2026, 11, 30, 7, 45, 30));
      expect(r.offsetUnknown, isTrue);
      final z = await one('2026-11-30T07:45:30Z');
      expect(z.offsetUnknown, isFalse);
      expect(z.at, r.at);
      // Written with seconds (-00:00:00) it is the same.
      final s = await one('2026-11-30T07:45:30-00:00:00');
      expect(s.offsetUnknown, isTrue);
      expect(s.at, r.at);
      // +00:00 names UTC as the local zone: known.
      expect((await one('2026-11-30T07:45:30+00:00')).offsetUnknown, isFalse);
    });

    test('on a device in UTC it is never "the same as this device\'s"; the '
        'note says the local zone is not known (EN, TR)', () async {
      for (final zone in [utc, newYork]) {
        final r = await one('2026-11-30T07:45:30-00:00', zone: zone);
        for (final lang in AppLang.values) {
          final s = S(lang);
          final note = noteOf(s, r)!;
          expect(note, s.fileImportZoneUnknownNote(r.localText!));
          expect(note, contains('−00:00'));
          expect(
            note,
            contains(lang == AppLang.en ? 'not known' : 'bilinmediği'),
          );
          expect(
            note,
            isNot(contains(lang == AppLang.en ? 'same as' : 'aynı')),
          );
        }
      }
      final ny = await one('2026-11-30T07:45:30-00:00', zone: newYork);
      expect(ny.localText, '2026-11-30 02:45:30');
    });

    test('a file written in -00:00 and the same moment in Z are '
        'duplicates', () async {
      final p = await read(
        '2026-11-30T07:45:30-00:00,body.weight,72.4,kg\n'
        '2026-11-30T07:45:30Z,body.weight,72.4,kg\n',
      );
      expect(p.rows.last.skip, ImportSkip.duplicateOfRow);
    });
  });

  group('offsets with seconds (L-1)', () {
    test('+00:19:32 in the file keeps the exact moment, to the second, and '
        'is named', () async {
      final r = await one('1930-06-01T07:45:30+00:19:32');
      expect(r.skip, isNull);
      expect(r.at, DateTime.utc(1930, 6, 1, 7, 25, 58));
      expect(r.writtenOffset, const Duration(minutes: 19, seconds: 32));
      final en = noteOf(S(AppLang.en), r)!;
      expect(en, contains('UTC+00:19:32'));
      expect(en, contains('old local time with seconds'));
      final tr = noteOf(S(AppLang.tr), r)!;
      expect(tr, contains('UTC+00:19:32'));
      expect(tr, contains('saniyeli eski bir yerel saat'));
      // Without the seconds of the time it is the same rule.
      final hm = await one('1930-06-01 07:45+00:19:32');
      expect(hm.at, DateTime.utc(1930, 6, 1, 7, 25, 28));
      // The device's clock is 07:25:28: its seconds are shown, never cut
      // to "07:25" (I003 review).
      expect(hm.localText, '1930-06-01 07:25:28');
      // A file time without seconds on a device whose zone had seconds.
      final dev = await one('1905-06-01T05:48Z', zone: istanbul);
      expect(dev.localText, '1905-06-01 07:44:56');
      // Whole-minute offsets keep the file's own precision (I002).
      expect(
        (await one('1930-06-01 07:45+03:00')).localText,
        '1930-06-01 04:45',
      );
    });

    test('a negative one (Liberia −00:44:30 until 1972)', () async {
      final r = await one('1960-06-01T07:45:30-00:44:30');
      expect(r.at, DateTime.utc(1960, 6, 1, 8, 30));
      expect(S(AppLang.en).utcOffsetLabel(r.writtenOffset!), 'UTC−00:44:30');
    });

    test('seconds 00 are the minute offset and follow its rules', () async {
      final r = await one('2026-11-30T07:45:30+03:00:00');
      expect(r.skip, isNull);
      expect(r.at, DateTime.utc(2026, 11, 30, 4, 45, 30));
      expect(r.writtenOffset, const Duration(hours: 3));
      expect(
        (await one('2026-11-30T07:45:30+03:20:00')).skip,
        ImportSkip.offsetImpossible,
      );
    });

    test('out of range or not a clock reading: skipped and named', () async {
      for (final z in [
        '+14:00:01',
        '-12:00:01',
        '+15:00:10',
        '+01:60:10',
        '+01:56:60',
      ]) {
        final r = await one('1905-06-01T07:45:30$z');
        expect(r.skip, ImportSkip.offsetImpossible, reason: z);
        expect(r.offsetText, z, reason: z);
      }
      expect((await one('1905-06-01T07:45:30+14:00:00')).skip, isNull);
    });

    test(
      'this device\'s zone with seconds at that date (Istanbul before '
      '1910): the local time is read exactly, not cut to the minute',
      () async {
        final r = await one('1905-06-01 07:45:30', zone: istanbul);
        expect(r.skip, isNull);
        // 07:45:30 − 01:56:56; typed entry (minute) would give 05:48:00 + 30 s.
        expect(r.at, DateTime.utc(1905, 6, 1, 5, 48, 34));
        expect(
          r.localMeanOffset,
          const Duration(hours: 1, minutes: 56, seconds: 56),
        );
        expect(istanbul.toLocal(r.at!), DateTime.utc(1905, 6, 1, 7, 45, 30));
        final hm = await one('1905-06-01 07:45', zone: istanbul);
        expect(hm.at, DateTime.utc(1905, 6, 1, 5, 48, 4));
        expect(istanbul.toLocal(hm.at!), DateTime.utc(1905, 6, 1, 7, 45));
        for (final lang in AppLang.values) {
          final note = noteOf(S(lang), r)!;
          expect(note, contains('UTC+01:56:56'));
        }
        // After 1910 the offset is whole minutes: no note, the usual rule.
        final later = await one('1926-06-01 07:45:30', zone: istanbul);
        expect(later.localMeanOffset, isNull);
        expect(later.at, DateTime.utc(1926, 6, 1, 5, 45, 30));
        expect(noteOf(S(AppLang.en), later), isNull);
      },
    );

    test('a line with a zone on such a device names the device\'s offset '
        'with its seconds', () async {
      final r = await one('1905-06-01T05:48:34Z', zone: istanbul);
      expect(
        r.deviceOffset,
        const Duration(hours: 1, minutes: 56, seconds: 56),
      );
      expect(r.localText, '1905-06-01 07:45:30');
      final note = noteOf(S(AppLang.en), r)!;
      expect(note, contains('UTC+01:56:56'));
      expect(note, contains('old local time with seconds'));
      // The same moment written as local time and in UTC is one entry.
      final p = await read(
        '1905-06-01 07:45:30,body.weight,72.4,kg\n'
        '1905-06-01T05:48:34Z,body.weight,72.4,kg\n',
        zone: istanbul,
      );
      expect(p.rows.last.skip, ImportSkip.duplicateOfRow);
    });

    test('24:00 with an offset with seconds names the next day', () async {
      final r = await one('1930-06-01T24:00+00:19:32');
      expect(r.skip, ImportSkip.endOfDay);
      expect(r.nextDayText, '1930-06-02T00:00+00:19:32');
    });

    test('saved: the record keeps the exact moment', () async {
      final repo = inMemoryRepository();
      await repo.open();
      final svc = HeartbeatService(repo, clock: FixedClock(now));
      final me = (await svc.ensureSelfProfile()).id;
      final p = await previewMeasurementCsv(
        '1930-06-01T07:45:30+00:19:32,body.weight,72.4,kg\n'
        '1905-06-01 07:45:30,body.weight,72.5,kg\n'
        '2026-11-30T07:45:30-00:00,body.weight,72.6,kg\n',
        nowUtc: now,
        kindNames: names,
        zone: istanbul,
      );
      expect(p.toAdd, 3);
      await svc.saveMeasurementImport(profileId: me, preview: p, fileName: 'a');
      final at = [for (final r in await repo.records(me)) r.observedAt];
      expect(at, [
        DateTime.utc(1930, 6, 1, 7, 25, 58),
        DateTime.utc(1905, 6, 1, 5, 48, 34),
        DateTime.utc(2026, 11, 30, 7, 45, 30),
      ]);
    });
  });

  test('the offset label keeps seconds only when there are some', () {
    final s = S(AppLang.en);
    expect(s.utcOffsetLabel(Duration.zero), 'UTC');
    expect(s.utcOffsetLabel(const Duration(hours: 3)), 'UTC+03:00');
    expect(s.utcOffsetLabel(const Duration(hours: -5)), 'UTC−05:00');
    expect(
      s.utcOffsetLabel(const Duration(hours: 1, minutes: 56, seconds: 56)),
      'UTC+01:56:56',
    );
  });
}
