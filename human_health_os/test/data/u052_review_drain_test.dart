// U052 independent review: the restore and import switch waits for the
// writes in flight (`LogRepository.lockAndDrain`) at most 20 s of disk
// work. U052 stopped counting key derivation for the save waits, but this
// wait still counted it: a passphrase change whose Argon2id took longer
// than 20 s on a slow processor made the switch stop the session and say
// the disk stopped answering, while the disk was fine. The wait now counts
// disk work only, like the save waits; a real hang after the derivation is
// still given up after 20 s. Slow derivations and hangs are futures
// released by the test; cheap Argon2id; synthetic data only.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/data/crypto/recovery_key.dart';
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';

import 'encrypted_vault_test.dart' show cheap, pass;
import 's003_review_test.dart' show SlowDerive, next;
import 'u052_key_work_bounds_test.dart' show HangingHeaderSink, watch;

void main() {
  testWidgets('the switch waits for a passphrase change whose key '
      'derivation takes 60 s: never "not responding", the session is not '
      'stopped, and the wait ends when the change does', (tester) async {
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
    Object? changed;
    unawaited(
      o.changePassphrase!(current: pass, next: next).then(
        (_) => changed = 'changed',
        onError: (Object e) => changed = e,
      ),
    );
    await tester.pump();
    Object? drained;
    unawaited(
      repo
          .lockAndDrain('RESTORING')
          .then((_) => drained = 'drained', onError: (Object e) => drained = e),
    );
    await tester.pump(const Duration(seconds: 60));
    expect(drained, isNull, reason: 'still waiting for the change');
    expect(repo.stalled, isFalse);
    expect(states, isNot(contains(StorageWriteState.notResponding)));

    derive.gate.complete();
    await tester.pump();
    await tester.pump();
    expect(changed, 'changed');
    expect(drained, 'drained');
    expect(repo.stalled, isFalse);
    expect(repo.writable, isFalse, reason: 'locked for the switch');
  });

  testWidgets('after the derivation a line-1 write that hangs is still '
      'given up by the switch after 20 s of disk work', (tester) async {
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
    derive.holdAt(2);
    final hang = raw.headerGate = Completer<void>();
    unawaited(
      o.changePassphrase!(current: pass, next: next).then(
        (_) {},
        onError: (_) {},
      ),
    );
    await tester.pump();
    Object? drained;
    unawaited(
      repo
          .lockAndDrain('RESTORING')
          .then((_) => drained = 'drained', onError: (Object e) => drained = e),
    );
    await tester.pump(const Duration(seconds: 40));
    expect(drained, isNull);
    derive.gate.complete();
    await tester.pump();
    await tester.pump();
    await tester.pump(storageGiveUpAfter - const Duration(seconds: 1));
    expect(drained, isNull, reason: 'under 20 s of disk work');
    await tester.pump(const Duration(seconds: 2));
    expect(drained, isA<StorageNotResponding>());
    expect(repo.stalled, isTrue);

    raw.headerGate = null;
    hang.complete();
    await tester.pump();
    await tester.pump();
  });
}
