// U052 (S003 review L-4): the "still saving, the disk is slow" wait (2 s)
// and the give-up (20 s) count disk work only. A passphrase change derives
// two keys (Argon2id) inside its write; a slow processor with a healthy
// disk must never be called a slow disk and must never stop saving. The
// disk work around the derivations stays bounded. Hangs and slow
// derivations are never-completing futures released by the test; cheap
// Argon2id; synthetic data only.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/bootstrap.dart' show closeVaultOf;
import 'package:human_health_os/src/application/heartbeat_service.dart';
import 'package:human_health_os/src/data/crypto/recovery_key.dart';
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';

import 'encrypted_vault_test.dart' show cheap, pass;
import 's003_hanging_write_test.dart' show HangingSink, repoOn;
import 's003_review_test.dart' show SlowDerive, next;

/// A store whose line-1 replace (the passphrase slot) can hang.
class HangingHeaderSink extends HangingSink {
  Completer<void>? headerGate;

  @override
  Future<void> replaceFirstLine(String line) async {
    final g = headerGate;
    if (g != null) await g.future;
    return super.replaceFirstLine(line);
  }
}

/// Every state the watch of [repo] takes from now on.
List<StorageWriteState> watch(LogRepository repo) {
  final states = <StorageWriteState>[];
  repo.writeWatch.addListener(() => states.add(repo.writeWatch.value));
  return states;
}

void main() {
  testWidgets('a passphrase change whose key derivation takes 60 s on a '
      'healthy disk: never "slow", never stopped; it completes, a save '
      'queued behind it is kept, and the new passphrase opens the vault', (
    tester,
  ) async {
    final raw = HangingSink();
    final derive = SlowDerive();
    final vault = EncryptedVault(
      raw: raw,
      location: 'test vault',
      newKdf: cheap,
      derive: derive.call,
    );
    final o = await vault.create(
      passphrase: pass,
      recoveryKey: newRecoveryKey(),
    );
    final repo = o.repository;
    final svc = HeartbeatService(repo);
    final me = (await svc.ensureSelfProfile()).id;
    final states = watch(repo);

    // Call 1 opens the current slot, call 2 derives the new wrapping key.
    derive.holdAt(2);
    Object? outcome;
    unawaited(
      o.changePassphrase!(current: pass, next: next).then(
        (_) => outcome = 'changed',
        onError: (Object e) => outcome = e,
      ),
    );
    await tester.pump();
    expect(repo.writeWatch.value, StorageWriteState.preparingKey);
    // A save made meanwhile waits behind the change, not for the disk.
    Object? weight;
    unawaited(
      svc
          .recordWeightKg(profileId: me, input: '72,4')
          .then((_) => weight = 'saved', onError: (Object e) => weight = e),
    );
    await tester.pump(const Duration(seconds: 60));
    expect(states, isNot(contains(StorageWriteState.slow)));
    expect(states, isNot(contains(StorageWriteState.notResponding)));
    expect(repo.stalled, isFalse);
    expect(outcome, isNull);
    expect(weight, isNull);

    derive.gate.complete();
    await tester.pump();
    await tester.pump();
    expect(outcome, 'changed');
    expect(weight, 'saved');
    expect(repo.writeWatch.value, StorageWriteState.idle);
    expect(states, isNot(contains(StorageWriteState.slow)));
    expect(repo.writable, isTrue);

    await closeVaultOf(repo)!();
    final again = await vault.unlock(next);
    expect(await again.repository.records(me), hasLength(1));
    await closeVaultOf(again.repository)!();
  });

  testWidgets('after a slow derivation the disk work is still bounded: a '
      'line-1 write that hangs is "slow" after 2 s and given up after 20 s '
      'of disk work', (tester) async {
    final raw = HangingHeaderSink();
    final derive = SlowDerive();
    final vault = EncryptedVault(
      raw: raw,
      location: 'test vault',
      newKdf: cheap,
      derive: derive.call,
    );
    final o = await vault.create(
      passphrase: pass,
      recoveryKey: newRecoveryKey(),
    );
    final repo = o.repository;
    final states = watch(repo);
    derive.holdAt(2);
    final hang = raw.headerGate = Completer<void>();
    Object? outcome;
    unawaited(
      o.changePassphrase!(current: pass, next: next).then(
        (_) => outcome = 'changed',
        onError: (Object e) => outcome = e,
      ),
    );
    await tester.pump(const Duration(seconds: 30));
    // Between the two derivations (the current slot, then the new one)
    // nothing waits for the disk either.
    expect(
      states,
      everyElement(
        isIn([StorageWriteState.preparingKey, StorageWriteState.idle]),
      ),
    );
    expect(states.last, StorageWriteState.preparingKey);

    derive.gate.complete();
    await tester.pump();
    await tester.pump();
    expect(repo.writeWatch.value, StorageWriteState.idle);
    await tester.pump(const Duration(milliseconds: 1900));
    expect(repo.writeWatch.value, StorageWriteState.idle);
    await tester.pump(const Duration(milliseconds: 200));
    expect(repo.writeWatch.value, StorageWriteState.slow);
    await tester.pump(storageGiveUpAfter);
    expect(outcome, isA<StorageNotResponding>());
    expect(repo.writeWatch.value, StorageWriteState.notResponding);
    expect(repo.stalled, isTrue);

    raw.headerGate = null;
    hang.complete();
    await tester.pump();
    await tester.pump();
  });

  group('outsideDiskBounds', () {
    test('a write whose processor work outlasts the give-up is neither '
        'slow nor stopped; the disk wait starts afresh after it', () async {
      final sink = HangingSink();
      final repo = repoOn(sink); // slow after 50 ms, given up after 300 ms
      await repo.open();
      final states = watch(repo);
      final work = Completer<void>();
      final done = repo.exclusive(
        () => repo.outsideDiskBounds(() => work.future),
      );
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(states, [StorageWriteState.preparingKey]);
      expect(repo.stalled, isFalse);
      work.complete();
      await done;
      expect(states, [StorageWriteState.preparingKey, StorageWriteState.idle]);
      expect(repo.writable, isTrue);
    });

    test('nested work: the waits start again only when the last one ends; '
        'a stalled session keeps saying so', () async {
      final sink = HangingSink();
      final repo = repoOn(sink);
      await repo.open();
      final svc = HeartbeatService(repo);
      final me = (await svc.ensureSelfProfile()).id;
      final states = watch(repo);
      final inner = Completer<void>();
      final outer = Completer<void>();
      final done = repo.exclusive(
        () => repo.outsideDiskBounds(() async {
          await repo.outsideDiskBounds(() => inner.future);
          await outer.future;
        }),
      );
      inner.complete();
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(states, [StorageWriteState.preparingKey]);
      outer.complete();
      await done;

      // A real hang still stops saving, and the state stays "stopped".
      sink.gate = Completer<void>();
      await expectLater(
        svc.recordWeightKg(profileId: me, input: '72,4'),
        throwsA(isA<StorageNotResponding>()),
      );
      await repo.outsideDiskBounds(() async {});
      expect(repo.writeWatch.value, StorageWriteState.notResponding);
      sink.gate!.complete();
      sink.gate = null;
      await pumpEventQueue();
    });
  });
}
