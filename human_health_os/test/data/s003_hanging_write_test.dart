// S003 (S002 review R-6): a disk write, flush or folder sync that hangs
// never holds the app. The caller of a save waits a bounded time: "slow"
// after [storageSlowAfter], then [StorageNotResponding] (outcome unknown,
// never "saved" and never "nothing was written"); the session then
// refuses every later write at once. Closing the session (the app lock)
// waits at most its close wait, drops the decrypted state and the key, and
// keeps the vault's lock until the hanging write ends, so nothing of it
// can land under another window. What the late write stores is a complete
// line or a complete rename. Hangs are never-completing futures; times are
// short here or run on the test's fake clock. Synthetic data only.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/bootstrap.dart' show closeVaultOf;
import 'package:human_health_os/src/application/heartbeat_service.dart';
import 'package:human_health_os/src/data/crypto/recovery_key.dart';
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/data/local/storage_io.dart';
import 'package:human_health_os/src/data/local/vault_lock.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';

import 'encrypted_vault_test.dart' show cheap, pass;

/// A memory store whose writes wait for [gate] while it is set: a disk
/// that does not answer. Completing the gate lets the write land.
class HangingSink extends MemoryLogSink {
  Completer<void>? gate;

  @override
  Future<void> appendLine(String line) async {
    final g = gate;
    if (g != null) await g.future;
    return super.appendLine(line);
  }
}

/// A lock in memory.
class TestLock implements VaultLock {
  TestHeld? current;

  bool get held => current != null && !current!.released;

  @override
  bool get heldByThisProcess => held;

  @override
  Future<bool> heldElsewhere() async => held;

  @override
  Future<HeldVaultLock> acquire() async {
    if (held) throw const VaultInUse();
    return current = TestHeld();
  }
}

class TestHeld implements HeldVaultLock {
  @override
  bool released = false;

  @override
  bool get enforced => true;

  @override
  Future<void> release() async => released = true;
}

const quick = Duration(milliseconds: 50);
const giveUp = Duration(milliseconds: 300);

LogRepository repoOn(LogSink sink) => LogRepository(
  sink: sink,
  durability: StorageDurability.localFile,
  location: 'test log',
  slowAfter: quick,
  giveUpAfter: giveUp,
  closeWait: const Duration(milliseconds: 100),
);

Future<(HeartbeatService, String)> serviceOn(LogRepository repo) async {
  final svc = HeartbeatService(repo);
  return (svc, (await svc.ensureSelfProfile()).id);
}

Matcher refused(String code) =>
    throwsA(isA<StorageWriteRefused>().having((e) => e.code, 'code', code));

/// Within [limit]: on the code before S003 these calls never return.
Future<T> soon<T>(Future<T> f, [Duration limit = const Duration(seconds: 5)]) =>
    f.timeout(limit);

void main() {
  group('S003 a save that hangs', () {
    test('slow, then given up: the caller learns the outcome is unknown, '
        'memory is unchanged, and later saves are refused at once', () async {
      final sink = HangingSink();
      final repo = repoOn(sink);
      await repo.open();
      final (svc, me) = await serviceOn(repo);
      final states = <StorageWriteState>[];
      repo.writeWatch.addListener(() => states.add(repo.writeWatch.value));

      final hang = sink.gate = Completer<void>();
      await expectLater(
        soon(svc.recordWeightKg(profileId: me, input: '72,4')),
        throwsA(isA<StorageNotResponding>()),
      );
      expect(states, [StorageWriteState.slow, StorageWriteState.notResponding]);
      expect(repo.stalled, isTrue);
      expect(await repo.records(me), isEmpty, reason: 'never shown as saved');

      // Refused at once, not queued behind the hanging write.
      await expectLater(
        soon(
          svc.recordWeightKg(profileId: me, input: '72,5'),
          const Duration(milliseconds: 100),
        ),
        refused('STORAGE_STOPPED'),
      );
      expect(repo.writable, isFalse);

      // The disk answers after all: the line it stores is complete, and a
      // new session opens it with no warning.
      sink.gate = null;
      hang.complete();
      await pumpEventQueue();
      expect(states.last, StorageWriteState.notResponding);
      final again = repoOn(sink);
      final report = await again.open();
      expect(report.warnings, isEmpty);
      expect(await again.records(me), hasLength(1));
    });

    test('a write that is only slow is saved: slow, then idle again', () async {
      final sink = HangingSink();
      final repo = repoOn(sink);
      await repo.open();
      final (svc, me) = await serviceOn(repo);
      final states = <StorageWriteState>[];
      repo.writeWatch.addListener(() => states.add(repo.writeWatch.value));
      final hang = sink.gate = Completer<void>();
      final save = svc.recordWeightKg(profileId: me, input: '72,4');
      await Future<void>.delayed(quick * 3);
      sink.gate = null;
      hang.complete();
      await soon(save);
      expect(states, [StorageWriteState.slow, StorageWriteState.idle]);
      expect(await repo.records(me), hasLength(1));
      expect(repo.writable, isTrue);
    });

    test('closing while a write hangs returns within the close wait; the '
        'late write never reaches the closed session', () async {
      final sink = HangingSink();
      final repo = repoOn(sink);
      await repo.open();
      final (svc, me) = await serviceOn(repo);
      final hang = sink.gate = Completer<void>();
      Object? outcome;
      unawaited(
        svc
            .recordWeightKg(profileId: me, input: '72,4')
            .then((_) => outcome = 'saved', onError: (Object e) => outcome = e),
      );
      await soon(repo.close(), const Duration(seconds: 1));
      expect(repo.isClosed, isTrue);
      expect(await repo.records(me), isEmpty);
      sink.gate = null;
      hang.complete();
      await pumpEventQueue();
      // It landed (a complete line), so its caller hears so; memory stays
      // empty, and the next session shows it.
      expect(outcome, 'saved');
      expect(await repo.records(me), isEmpty);
      final again = repoOn(sink);
      await again.open();
      expect(await again.records(me), hasLength(1));
    });

    test('a restore or import switch never moves the file while a write '
        'hangs: lockAndDrain gives up and says so', () async {
      final sink = HangingSink();
      final repo = repoOn(sink);
      await repo.open();
      final (svc, me) = await serviceOn(repo);
      sink.gate = Completer<void>();
      unawaited(
        svc
            .recordWeightKg(profileId: me, input: '72,4')
            .then<void>((_) {}, onError: (Object _) {}),
      );
      await expectLater(
        soon(repo.lockAndDrain('RESTORE')),
        throwsA(isA<StorageNotResponding>()),
      );
    });
  });

  group('S003 the encrypted vault while a write hangs', () {
    testWidgets('the app lock closes it: state and key dropped within the '
        'close wait; the lock is kept until the write ends, then given up; '
        'what the write stored opens whole', (tester) async {
      final raw = HangingSink();
      final lock = TestLock();
      final vault = EncryptedVault(
        raw: raw,
        location: 'test vault',
        newKdf: cheap,
        lock: lock,
      );
      final opened = await vault.create(
        passphrase: pass,
        recoveryKey: newRecoveryKey(),
      );
      final svc = HeartbeatService(opened.repository);
      final me = (await svc.ensureSelfProfile()).id;
      expect(lock.held, isTrue);

      final hang = raw.gate = Completer<void>();
      Object? outcome;
      unawaited(
        svc
            .recordWeightKg(profileId: me, input: '72,4')
            .then((_) => outcome = 'saved', onError: (Object e) => outcome = e),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(opened.sink.writing, isTrue);

      var closed = false;
      unawaited(closeVaultOf(opened.repository)!().then((_) => closed = true));
      await tester.pump(storageCloseWait + const Duration(milliseconds: 100));
      expect(opened.repository.isClosed, isTrue);
      expect(opened.sink.isClosed, isTrue);
      // The key is gone: nothing more is sealed with it.
      expect(() => opened.sink.sealPreferences('{}'), throwsA(anything));
      expect(await opened.repository.records(me), isEmpty);
      // The lock waits for the write, so no other window opens the vault
      // while the write could still land; the gate can say why.
      expect(lock.held, isTrue);
      expect(vault.waitingForLastSave, isTrue);
      expect(closed, isFalse);

      await tester.pump(storageGiveUpAfter);
      expect(outcome, isA<StorageNotResponding>());

      raw.gate = null;
      hang.complete();
      await tester.pump();
      await tester.pump();
      expect(lock.held, isFalse);
      expect(vault.waitingForLastSave, isFalse);
      expect(closed, isTrue);

      final again = await vault.unlock(pass);
      expect(again.report.warnings, isEmpty);
      expect(await again.repository.records(me), hasLength(1));
      await closeVaultOf(again.repository)!();
    });
  });

  group('S003 a folder sync that hangs', () {
    test('holds a save for at most its wait; the rename is done and the '
        'save counts as stored', () async {
      final dir = await Directory.systemTemp.createTemp('hhos-s003-sync');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/log.jsonl');
      final never = Completer<bool>();
      final sink = FileLogSink(
        file,
        directorySync: (_) => never.future,
        syncWait: const Duration(milliseconds: 100),
      );
      await soon(sink.create('{"h":1}'), const Duration(seconds: 2));
      await soon(sink.appendLines(['{"x":1}']), const Duration(seconds: 2));
      await soon(sink.replaceFirstLine('{"h":2}'), const Duration(seconds: 2));
      expect(file.readAsStringSync(), '{"h":2}\n{"x":1}\n');
    });
  });
}
