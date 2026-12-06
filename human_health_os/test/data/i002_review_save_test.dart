// I002 independent review: the development web store (one text value,
// every write replaces it) writes a batch whole or not at all even when
// the store has room for part of it; what was stored before (written line
// by line by the earlier sink) is kept, in order, and still read; a stored
// text whose last line was left open is closed before the batch. Synthetic
// data only.
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/data/local/vault_log.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart'
    show StorageWriteRefused;
import 'package:human_health_os/src/domain/records/health_record.dart';

import 'i002_import_save_test.dart' show CountingSlots, devWeb, key, service;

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
  recordedAt: DateTime.utc(2026, 12, 3, 10),
);

int lineLength(HealthRecord r) =>
    encodeOp('record.append', r.toJson()).length + 1;

void main() {
  test('a store with room for part of a batch keeps none of it', () async {
    final slots = CountingSlots();
    final repo = devWeb(slots);
    final (_, me) = await service(repo);
    final stored = slots.map[key]!;
    final batch = [for (var i = 0; i < 20; i++) weight('p$i', me, i)];
    // Room for five lines, not twenty.
    slots.quota = stored.length + 5 * lineLength(batch.first) + 10;
    // Q016: said as the store's refusal, not the browser's own error.
    await expectLater(
      repo.appendRecords(batch),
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
    final reloaded = devWeb(slots);
    await reloaded.open();
    expect(await reloaded.records(me), isEmpty);
  });

  test('records stored line by line before are kept first, in order, and '
      'read with the batch after it', () async {
    final slots = CountingSlots();
    final repo = devWeb(slots);
    final (_, me) = await service(repo);
    // The earlier sink's format: one line per record, written one by one.
    await repo.appendRecord(weight('old1', me, 1));
    await repo.appendRecord(weight('old2', me, 2));
    final before = slots.map[key]!;
    await repo.appendRecords([weight('new1', me, 3), weight('new2', me, 4)]);
    expect(slots.map[key]!.startsWith(before), isTrue);
    final reloaded = devWeb(slots);
    final report = await reloaded.open();
    expect(report.warnings, isEmpty);
    expect((await reloaded.records(me)).map((r) => r.id), [
      'old1',
      'old2',
      'new1',
      'new2',
    ]);
  });

  test('a stored text whose last line was left open is closed before the '
      'batch, also after a refused batch', () async {
    final slots = CountingSlots();
    final repo = devWeb(slots);
    final (_, me) = await service(repo);
    await repo.appendRecord(weight('old1', me, 1));
    // The last newline is missing (a write cut short elsewhere).
    final open = slots.map[key]!;
    slots.map[key] = open.substring(0, open.length - 1);
    final reopened = devWeb(slots);
    await reopened.open();
    // Refused first: still open afterwards, so the next batch closes it.
    slots.quota = slots.map[key]!.length + 10;
    await expectLater(
      reopened.appendRecords([weight('x1', me, 2), weight('x2', me, 3)]),
      throwsA(
        isA<StorageWriteRefused>().having(
          (e) => e.code,
          'code',
          'VAULT_WRITE_FAILED',
        ),
      ),
    );
    slots.quota = null;
    await reopened.appendRecords([weight('new1', me, 4)]);
    final reloaded = devWeb(slots);
    final report = await reloaded.open();
    expect(report.warnings, isEmpty);
    expect((await reloaded.records(me)).map((r) => r.id), ['old1', 'new1']);
  });
}
