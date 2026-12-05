// S003 independent review. (1) The app lock's bounded close may zero the
// vault key while a passphrase change still waits for Argon2id: the change
// must then write nothing (before the fix it stored a passphrase slot
// wrapping the zeroed key, after the vault lock was already given up, so
// neither the old nor the new passphrase opened the vault). (2) A save
// queued behind a write that hangs is refused at once, "nothing was
// written", when the session stops writing: it never runs, so "may or may
// not be saved" would be wrong. Hangs are never-completing futures; cheap
// Argon2id; synthetic data only.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/bootstrap.dart' show closeVaultOf;
import 'package:human_health_os/src/application/heartbeat_service.dart';
import 'package:human_health_os/src/application/input_error.dart';
import 'package:human_health_os/src/application/measured_at.dart';
import 'package:human_health_os/src/data/crypto/recovery_key.dart';
import 'package:human_health_os/src/data/crypto/vault_crypto.dart';
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/data/local/storage_io.dart';
import 'package:human_health_os/src/data/local/vault_envelope.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';

import 'encrypted_vault_test.dart' show cheap, pass;
import 's003_hanging_write_test.dart' show HangingSink, TestLock, repoOn;

const next = 'Yeşil-Balık 9 Kapı Masa!';

/// Amsterdam as the zone database has it in 1937: +01:19:32 (summer time
/// on local mean time) until 1937-06-30 22:40:28 UTC, +01:20 after. The
/// clock went from 24:00:00 to 00:00:28: a change of less than a minute.
const amsterdam = OffsetRuleZone(_amsterdam);
Duration _amsterdam(DateTime u) =>
    u.isBefore(DateTime.utc(1937, 6, 30, 22, 40, 28))
    ? const Duration(hours: 1, minutes: 19, seconds: 32)
    : const Duration(hours: 1, minutes: 20);

Matcher refused(String code) =>
    throwsA(isA<StorageWriteRefused>().having((e) => e.code, 'code', code));

/// Argon2id that, once [holdCall] is set, waits for [gate] on that call
/// (counted from when it was set): a slow phone deriving a key.
class SlowDerive {
  int? holdCall;
  int _calls = 0;
  final gate = Completer<void>();

  void holdAt(int call) {
    _calls = 0;
    holdCall = call;
  }

  Future<Uint8List> call(String secret, KdfParams params) async {
    _calls++;
    if (_calls == holdCall) await gate.future;
    return deriveInline(secret, params);
  }
}

void main() {
  testWidgets('the app lock during a passphrase change whose key wrap is '
      'still deriving: nothing is written; the old passphrase still opens '
      'the vault whole', (tester) async {
    final raw = HangingSink();
    final lock = TestLock();
    final derive = SlowDerive();
    final vault = EncryptedVault(
      raw: raw,
      location: 'test vault',
      newKdf: cheap,
      derive: derive.call,
      lock: lock,
    );
    final o = await vault.create(
      passphrase: pass,
      recoveryKey: newRecoveryKey(),
    );
    final svc = HeartbeatService(o.repository);
    final me = (await svc.ensureSelfProfile()).id;
    await svc.recordWeightKg(profileId: me, input: '72,4');
    final stored = raw.text;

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

    var closed = false;
    unawaited(closeVaultOf(o.repository)!().then((_) => closed = true));
    await tester.pump(storageCloseWait + const Duration(milliseconds: 100));
    expect(o.sink.isClosed, isTrue, reason: 'the key is gone');
    expect(closed, isTrue);
    expect(lock.held, isFalse);

    derive.gate.complete();
    await tester.pump();
    await tester.pump();
    expect(
      outcome,
      isA<StorageWriteRefused>().having((e) => e.code, 'code', 'VAULT_LOCKED'),
    );
    expect(raw.text, stored, reason: 'nothing reached the file');

    final again = await vault.unlock(pass);
    expect(again.report.warnings, isEmpty);
    expect(await again.repository.records(me), hasLength(1));
    await closeVaultOf(again.repository)!();
  });

  group('a save queued behind a write that hangs', () {
    test('is refused at once with STORAGE_STOPPED when the session stops '
        'writing, and never reaches the store', () async {
      final sink = HangingSink();
      final repo = repoOn(sink);
      await repo.open();
      final svc = HeartbeatService(repo);
      final me = (await svc.ensureSelfProfile()).id;
      final hang = sink.gate = Completer<void>();

      final first = svc.recordWeightKg(profileId: me, input: '72,4');
      final firstDone = expectLater(
        first,
        throwsA(isA<StorageNotResponding>()),
      );
      // Queued halfway through the first one's wait: its own wait would
      // end long after the first one is given up.
      await Future<void>.delayed(const Duration(milliseconds: 150));
      final second = svc
          .recordWeightKg(profileId: me, input: '72,5')
          .timeout(const Duration(milliseconds: 210));
      final secondDone = expectLater(second, refused('STORAGE_STOPPED'));
      await firstDone;
      await secondDone;

      sink.gate = null;
      hang.complete();
      await pumpEventQueue();
      final again = repoOn(sink);
      await again.open();
      expect(await again.records(me), hasLength(1), reason: 'the first only');
    });

    test('is refused at once with the lock\'s code when the app lock closes '
        'the session', () async {
      final sink = HangingSink();
      final repo = repoOn(sink);
      await repo.open();
      final svc = HeartbeatService(repo);
      final me = (await svc.ensureSelfProfile()).id;
      final hang = sink.gate = Completer<void>();

      unawaited(
        svc
            .recordWeightKg(profileId: me, input: '72,4')
            .then<void>((_) {}, onError: (Object _) {}),
      );
      final second = svc.recordWeightKg(profileId: me, input: '72,5');
      final secondDone = expectLater(
        second.timeout(const Duration(milliseconds: 200)),
        refused('VAULT_LOCKED'),
      );
      await repo.close(); // waits 100 ms here, then closes anyway
      await secondDone;

      sink.gate = null;
      hang.complete();
      await pumpEventQueue();
      final again = repoOn(sink);
      await again.open();
      expect(await again.records(me), hasLength(1), reason: 'the first only');
    });
  });

  test('removing leftovers at open takes only this log\'s temporary files: '
      'never the log, its preferences, a staged restore, a kept copy or '
      'another log\'s files', () async {
    final dir = await Directory.systemTemp.createTemp('hhos-s003-review');
    addTearDown(() => dir.delete(recursive: true));
    final log = File('${dir.path}/vault.hhosvault');
    await FileLogSink(log).create('{"h":1}');
    final keep = [
      'vault.hhosvault.prefs',
      'vault.hhosvault.prefs.tmp',
      'vault.hhosvault.restoring',
      'vault.hhosvault.before-restore-20261205-100000',
      'vault.hhosvault.lock',
      'vault.hhosvault.0123456789ABCDEF.tmp',
      'vault.hhosvault.0123456789abcde.tmp',
      'vault.hhosvault.0123456789abcdef0.tmp',
      'other.hhosvault.0123456789abcdef.tmp',
      'other.hhosvault.tmp',
    ];
    final gone = [
      'vault.hhosvault.tmp',
      'vault.hhosvault.0123456789abcdef.tmp',
    ];
    for (final n in [...keep, ...gone]) {
      File('${dir.path}/$n').writeAsStringSync(n);
    }
    await FileLogSink(log).removeStaleTemps();
    final left = {for (final e in dir.listSync()) e.uri.pathSegments.last};
    expect(left, {'vault.hhosvault', ...keep});
    expect(log.readAsStringSync(), '{"h":1}\n');
  });

  test('D-061 typed entry across a change of less than a minute: the '
      'minute whose :00 never happened is refused, its neighbours keep '
      'their exact moments', () {
    final now = DateTime.utc(2026, 12, 5, 10);
    DateTime? at(String t) => parseMeasuredAt(t, nowUtc: now, zone: amsterdam);
    expect(at('1937-06-30 23:59'), DateTime.utc(1937, 6, 30, 22, 39, 28));
    // 00:00:00 never showed (the clock read 00:00:28 at once), so the
    // typed 00:00 has no moment; never 22:40:28 UTC, which read 00:00:28.
    expect(
      () => at('1937-07-01 00:00'),
      throwsA(
        isA<InputError>().having((e) => e.code, 'code', 'TIME_DOES_NOT_EXIST'),
      ),
    );
    expect(at('1937-07-01 00:01'), DateTime.utc(1937, 6, 30, 22, 41));
  });
}
