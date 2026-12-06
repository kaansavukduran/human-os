// Q016: the development web build's store (SlotLogSink on localStorage)
// refused a write by throwing the browser's own error. The app then named
// that error's type and the repository took the refused line for one cut
// short: the next save, refused too, first wrote an empty line into the
// store. A refusal is now StorageWriteRefused VAULT_WRITE_FAILED and the
// store keeps exactly what it had, however often it is tried. Synthetic
// data only.
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/application/heartbeat_service.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';

import 'i002_import_save_test.dart'
    show CountingSlots, FixedClock, devWeb, importTime, key, service;

Matcher get refused => throwsA(
  isA<StorageWriteRefused>().having(
    (e) => e.code,
    'code',
    'VAULT_WRITE_FAILED',
  ),
);

void main() {
  test('a single entry the full store refuses writes nothing, also when '
      'tried again, and is saved once there is room', () async {
    final slots = CountingSlots();
    final repo = devWeb(slots);
    final (_, me) = await service(repo);
    final svc = HeartbeatService(repo, clock: FixedClock(importTime));
    final stored = slots.map[key]!;
    // A few characters still fit (an empty line would), a record does not.
    slots.quota = stored.length + 8;
    Future<void> weight() => svc.recordWeightKg(
      profileId: me,
      input: '71',
      observedAt: DateTime.utc(2026, 11, 30, 8),
    );
    await expectLater(weight(), refused);
    await expectLater(weight(), refused);
    await expectLater(weight(), refused);
    expect(slots.map[key], stored, reason: 'not even an empty line');
    expect(await repo.records(me), isEmpty);

    slots.quota = null;
    await weight();
    final after = slots.map[key]!;
    expect(after.startsWith(stored), isTrue);
    expect(
      after.substring(stored.length).split('\n').where((l) => l.isEmpty),
      hasLength(1),
      reason: 'one new line and its end, no empty line before it',
    );
    expect(await repo.records(me), hasLength(1));
  });
}
