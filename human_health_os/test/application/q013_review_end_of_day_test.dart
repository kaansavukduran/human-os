// Q013 independent review: the 24:00 reason ends "To add it, write <the
// next day at 00:00>". That advice must work: when the line written that
// way would still be skipped (a zone that is not real, a moment in the
// future, a midnight the clock skipped), that reason is given instead, so
// 24:00 never hides it. 24:00 is still never moved for the person.
// Synthetic data only.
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

/// A synthetic zone whose clock jumps from 00:00 to 01:00 on 2026-03-29
/// (as some zones did at midnight), UTC+02:00 before and UTC+03:00 after.
const midnightJump = OffsetRuleZone(_jump);
Duration _jump(DateTime utc) => utc.isBefore(DateTime.utc(2026, 3, 28, 22))
    ? const Duration(hours: 2)
    : const Duration(hours: 3);

Future<ImportRow> one(String date, {LocalZone zone = utc}) async =>
    (await previewMeasurementCsv(
      '$date,body.weight,72.4,kg\n',
      nowUtc: now,
      kindNames: names,
      zone: zone,
    )).rows.single;

void main() {
  test('24:00 with a zone that is not real is skipped for the zone', () async {
    final r = await one('2026-11-22T24:00+15:00');
    expect(r.skip, ImportSkip.offsetImpossible);
    expect(r.offsetText, '+15:00');
    expect(r.nextDayText, isNull);
    expect(r.at, isNull);
    // Written as 00:00 of the next day, the same reason.
    expect((await one('2026-11-23T00:00+15:00')).skip, r.skip);
  });

  test('24:00 at the end of today (still ahead) is skipped as in the '
      'future', () async {
    final r = await one('2026-12-03 24:00');
    expect(r.skip, ImportSkip.future);
    expect(r.nextDayText, isNull);
    expect((await one('2026-12-04 00:00')).skip, ImportSkip.future);
    // The last day of the year 9999: the next day cannot even be written.
    expect((await one('9999-12-31 24:00')).skip, ImportSkip.future);
  });

  test('24:00 before a midnight the clock skipped says so', () async {
    final r = await one('2026-03-28 24:00', zone: midnightJump);
    expect(r.skip, ImportSkip.timeDoesNotExist);
    expect(r.nextDayText, isNull);
    expect(
      (await one('2026-03-29 00:00', zone: midnightJump)).skip,
      ImportSkip.timeDoesNotExist,
    );
    // A day without the jump keeps its own reason.
    expect(
      (await one('2026-03-27 24:00', zone: midnightJump)).skip,
      ImportSkip.endOfDay,
    );
  });

  test('24:00 whose next-day line would be read keeps its own reason, and '
      'the next-day line is read', () async {
    for (final (date, next) in [
      ('2026-11-22T24:00:00Z', '2026-11-23T00:00:00Z'),
      ('2026-11-22T24:00+03:00', '2026-11-23T00:00+03:00'),
      ('2026-12-02 24:00', '2026-12-03 00:00'),
    ]) {
      final r = await one(date);
      expect(r.skip, ImportSkip.endOfDay, reason: date);
      expect(r.nextDayText, next, reason: date);
      expect(r.at, isNull, reason: date);
      final n = await one(next);
      expect(n.skip, isNull, reason: next);
    }
  });
}
