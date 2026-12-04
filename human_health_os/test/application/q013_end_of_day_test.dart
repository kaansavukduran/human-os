// Q013 (I002 review L-2): `24:00`, ISO 8601's end of the day, is skipped
// with a plain reason of its own in EN and TR that says to write 00:00 of
// the next day (in the line's own form), not "not on the calendar". No
// time is moved for the person. Synthetic data only.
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

Future<ImportRow> one(String date) async => (await previewMeasurementCsv(
  '$date,body.weight,72.4,kg\n',
  nowUtc: now,
  kindNames: names,
  zone: utc,
)).rows.single;

void main() {
  test('24:00 is skipped as the end of the day, with 00:00 of the next day '
      'written in the line\'s own form', () async {
    for (final (date, next) in [
      ('2026-11-22 24:00', '2026-11-23 00:00'),
      ('2026-11-22 24:00:00', '2026-11-23 00:00:00'),
      ('2026-11-30T24:00', '2026-12-01T00:00'),
      ('2025-12-31T24:00:00Z', '2026-01-01T00:00:00Z'),
      ('2026-02-28t24:00:00+03:00', '2026-03-01t00:00:00+03:00'),
      ('2024-02-28 24:00', '2024-02-29 00:00'),
      ('2026-11-22 24:00:00.000', '2026-11-23 00:00:00.000'),
    ]) {
      final r = await one(date);
      expect(r.skip, ImportSkip.endOfDay, reason: date);
      expect(r.nextDayText, next, reason: date);
      expect(r.at, isNull, reason: date);
    }
  });

  test('other impossible times stay "not on the calendar"', () async {
    for (final date in [
      '2026-11-22 24:01',
      '2026-11-22 24:00:01',
      '2026-11-22 24:00:00.5',
      '2026-11-22 25:00',
      '2026-02-30 24:00',
    ]) {
      final r = await one(date);
      expect(r.skip, ImportSkip.dateImpossible, reason: date);
      expect(r.nextDayText, isNull, reason: date);
    }
  });

  test('00:00 of the next day, written as the reason says, is read', () async {
    final r = await one('2026-11-23 00:00');
    expect(r.skip, isNull);
    expect(r.at, DateTime.utc(2026, 11, 23));
  });

  test('the reason is plain and its own, in EN and TR', () {
    final en = S(AppLang.en);
    final tr = S(AppLang.tr);
    final enReason = en.fileImportSkipReason(
      ImportSkip.endOfDay,
      value: '2026-11-23 00:00',
    );
    final trReason = tr.fileImportSkipReason(
      ImportSkip.endOfDay,
      value: '2026-11-23 00:00',
    );
    expect(
      enReason,
      '24:00 is the end of the day. Human OS reads that moment only as 00:00 '
      'of the next day, so this line is skipped. To add it, write '
      '2026-11-23 00:00.',
    );
    expect(
      trReason,
      '24:00 günün sonudur. Human OS bu anı yalnız ertesi günün 00:00\'ı '
      'olarak okur; bu yüzden bu satır atlanır. Eklemek için '
      '2026-11-23 00:00 yaz.',
    );
    for (final (s, reason) in [(en, enReason), (tr, trReason)]) {
      expect(reason, isNot(s.fileImportSkipReason(ImportSkip.dateImpossible)));
    }
  });
}
