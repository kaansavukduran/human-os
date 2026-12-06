// I002: saving an import keeps the seconds and the exact instant of an
// ISO time; the development web store (browser storage, one text value)
// writes a whole batch once, refuses a batch that breaks a rule before any
// write, and keeps nothing of a batch the store refuses. Synthetic data
// only.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/application/heartbeat_service.dart';
import 'package:human_health_os/src/application/measured_at.dart';
import 'package:human_health_os/src/core/ids.dart';
import 'package:human_health_os/src/data/backup/data_files.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/data/local/slot_log_sink.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';
import 'package:human_health_os/src/domain/records/health_record.dart';
import 'package:human_health_os/src/l10n/strings.dart';

final names = importKindNames([
  for (final lang in AppLang.values)
    for (final k in importableKinds) (k, S(lang).recordKind(k)),
]);

class FixedClock implements Clock {
  FixedClock(this.now);
  DateTime now;
  @override
  DateTime nowUtc() => now;
}

const utc = OffsetRuleZone(_zero);
Duration _zero(DateTime _) => Duration.zero;

final importTime = DateTime.utc(2026, 12, 3, 10);

/// Browser storage as the development web build sees it: one text value
/// per key, every write replaces it. Counts the writes; may refuse one
/// (a full store), changing nothing.
class CountingSlots implements TextSlots {
  final map = <String, String>{};
  int sets = 0;

  /// The largest value accepted; a bigger one is refused (quota).
  int? quota;

  @override
  String? get(String key) => map[key];

  @override
  void set(String key, String value) {
    if (quota != null && value.length > quota!) {
      throw StateError('quota exceeded');
    }
    sets++;
    map[key] = value;
  }

  @override
  void remove(String key) => map.remove(key);
}

const key = 'hhos.vault.v1';

LogRepository devWeb(CountingSlots slots) => LogRepository(
  sink: SlotLogSink(slots, key),
  durability: StorageDurability.browserStorage,
  location: 'browser storage ($key)',
  clock: FixedClock(importTime),
);

Future<(HeartbeatService, String)> service(LogRepository repo) async {
  await repo.open();
  final svc = HeartbeatService(repo, clock: FixedClock(importTime));
  final me = (await svc.ensureSelfProfile()).id;
  return (svc, me);
}

String lines(int n) => [
  for (var i = 0; i < n; i++)
    '2026-11-${(1 + i ~/ 1440).toString().padLeft(2, '0')}T'
        '${(i ~/ 60 % 24).toString().padLeft(2, '0')}:'
        '${(i % 60).toString().padLeft(2, '0')}:17Z,body.weight,72.4,kg',
].join('\n');

void main() {
  test('seconds and ISO instants are saved exactly and read back the same '
      'after a restart', () async {
    final sink = MemoryLogSink();
    LogRepository repo() => LogRepository(
      sink: sink,
      durability: StorageDurability.memoryOnly,
      location: 'memory',
      clock: FixedClock(importTime),
    );
    final (svc, me) = await service(repo());
    final p = await svc.previewMeasurementImport(
      profileId: me,
      text:
          '2026-11-30 07:45:30,body.weight,72.4,kg\n'
          '2026-11-30T21:15:09+03:00,vital.blood_pressure,128/82,mmHg\n'
          '2026-11-30 08:00,body.weight,72.5,kg\n',
      kindNames: names,
      zone: utc,
    );
    expect(p.toAdd, 3);
    await svc.saveMeasurementImport(profileId: me, preview: p, fileName: 'a');
    final again = repo();
    await again.open();
    final at = {for (final r in await again.records(me)) r.observedAt};
    expect(at, {
      DateTime.utc(2026, 11, 30, 7, 45, 30),
      DateTime.utc(2026, 11, 30, 18, 15, 9),
      // HH:MM: no seconds were added.
      DateTime.utc(2026, 11, 30, 8),
    });
  });

  group('development web store', () {
    test('a batch of 1,000 imported lines is one write, and all are there '
        'after a reload', () async {
      final slots = CountingSlots();
      final (svc, me) = await service(devWeb(slots));
      final p = await svc.previewMeasurementImport(
        profileId: me,
        text: lines(1000),
        kindNames: names,
        zone: utc,
      );
      expect(p.toAdd, 1000);
      final before = slots.sets;
      await svc.saveMeasurementImport(
        profileId: me,
        preview: p,
        fileName: 'olcumler.csv',
      );
      expect(slots.sets - before, 1);
      expect(await svc.repository.records(me), hasLength(1000));
      final reloaded = devWeb(slots);
      await reloaded.open();
      final back = await reloaded.records(me);
      expect(back, hasLength(1000));
      expect(back.first.observedAt.second, 17);
    });

    test('a single record is still one write of one line', () async {
      final slots = CountingSlots();
      final (svc, me) = await service(devWeb(slots));
      final before = slots.sets;
      final p = await svc.previewMeasurementImport(
        profileId: me,
        text: lines(1),
        kindNames: names,
        zone: utc,
      );
      await svc.saveMeasurementImport(profileId: me, preview: p, fileName: 'a');
      expect(slots.sets - before, 1);
      expect(
        slots.map[key]!.split('\n').where((l) => l.isNotEmpty),
        hasLength(3),
      );
    });

    HealthRecord weight(String id, String me, int minute) => HealthRecord(
      id: id,
      profileId: me,
      kind: RecordKind.bodyWeight,
      state: RecordState.observed,
      valueStatus: ValueStatus.present,
      quantity: const Quantity(72.4, 'kg'),
      originalText: '72.4',
      provenance: const Provenance(kind: ProvenanceKind.imported),
      observedAt: DateTime.utc(2026, 11, 30, 7, minute, 30),
      recordedAt: importTime,
    );

    test(
      'a batch that breaks a rule writes nothing (all or nothing)',
      () async {
        final slots = CountingSlots();
        final repo = devWeb(slots);
        final (_, me) = await service(repo);
        final stored = slots.map[key];
        final before = slots.sets;
        await expectLater(
          repo.appendRecords([
            weight('a1', me, 1),
            weight('a2', me, 2),
            weight('a1', me, 3),
          ]),
          throwsA(isA<RecordValidationError>()),
        );
        expect(slots.sets, before);
        expect(slots.map[key], stored);
        expect(await repo.records(me), isEmpty);
      },
    );

    test('a batch the store refuses (full) keeps nothing, in the store or '
        'on screen, and the next write works', () async {
      final slots = CountingSlots();
      final repo = devWeb(slots);
      final (_, me) = await service(repo);
      final stored = slots.map[key]!;
      slots.quota = stored.length + 200;
      await expectLater(
        repo.appendRecords([for (var i = 0; i < 20; i++) weight('b$i', me, i)]),
        // Q016: said as the store's refusal, not the browser's own error.
        throwsA(
          isA<StorageWriteRefused>().having(
            (e) => e.code,
            'code',
            'VAULT_WRITE_FAILED',
          ),
        ),
      );
      expect(slots.map[key], stored);
      expect(await repo.records(me), isEmpty);
      slots.quota = null;
      await repo.appendRecords([weight('c1', me, 1), weight('c2', me, 2)]);
      final reloaded = devWeb(slots);
      final report = await reloaded.open();
      expect(report.warnings, isEmpty);
      expect((await reloaded.records(me)).map((r) => r.id), ['c1', 'c2']);
    });

    test('the browser adapter uses this store, and only after the build '
        'profile gate (non-development web stays memory only)', () {
      final src = File('lib/src/data/local/storage_web.dart')
          .readAsStringSync();
      expect(src, contains('SlotLogSink(BrowserTextSlots(storage)'));
      expect(src, isNot(contains('appendLine(')));
      expect(
        src.indexOf('profileGate(config)'),
        lessThan(src.indexOf('SlotLogSink(')),
      );
    });
  });
}
