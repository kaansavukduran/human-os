// S005 independent review: a data-key rotation whose outcome is not known,
// and a session that holds a key the stored file no longer uses, must never
// seal a line under the old key into the new file (it would be unreadable
// after a restart), and must never be told "nothing was changed" when the
// new file may be in place. Synthetic data only; cheap Argon2id parameters.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/application/heartbeat_service.dart';
import 'package:human_health_os/src/data/crypto/recovery_key.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/data/local/storage_io.dart';
import 'package:human_health_os/src/data/local/vault_envelope.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';

import 'encrypted_vault_test.dart' show cheap, pass;
import 's001_change_passphrase_test.dart'
    show tempsOf, vaultOn, vaultWithRecord;

final newKey = newRecoveryKey();

/// A rename that lands but is reported as failed, after which the log no
/// longer reads exactly as the new text (here: a blank line added, which
/// opening skips). Stands in for a network or flaky file system.
Future<void> landsThenFails(File tmp, String to) async {
  await tmp.rename(to);
  await File(to).writeAsString('\n', mode: FileMode.append, flush: true);
  throw const FileSystemException('rename reported as failed');
}

void main() {
  group('S005 review: no line under a stale key', () {
    test(
      'replaceVerified: a rename that took the temporary file away but '
      'cannot be confirmed is not reported as "refused, log unchanged"',
      () async {
        final dir = await Directory.systemTemp.createTemp('s005rv-a');
        addTearDown(() => dir.delete(recursive: true));
        final file = File('${dir.path}/log.txt')..writeAsStringSync('old\n');
        final sink = FileLogSink(file, rename: landsThenFails);
        Object? error;
        try {
          await sink.replaceVerified(
            expected: 'old\n',
            text: 'new\n',
            verify: (_) async {},
          );
        } catch (e) {
          error = e;
        }
        expect(error, isNotNull);
        expect(
          error,
          isNot(isA<StorageWriteRefused>()),
          reason: 'the log changed: an outcome not known, not a refusal',
        );
        expect(file.readAsStringSync(), 'new\n\n');
      },
    );

    test('a rotation whose rename landed but was reported as failed: the '
        'session takes the new key, and a record saved afterwards opens '
        'after a restart', () async {
      final dir = await Directory.systemTemp.createTemp('s005rv-b');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/vault.hhosvault');
      final (o, me) = await vaultWithRecord(vaultOn(FileLogSink(file)));
      // Same session, now over a store whose rename misreports.
      final flaky = vaultOn(FileLogSink(file, rename: landsThenFails));
      final s = await flaky.unlock(pass);

      Object? error;
      try {
        await s.rotateKey!.rotate(current: pass, recoveryKey: newKey);
      } catch (e) {
        error = e;
      }
      // Whatever the session reported, a save now either lands under the
      // key the file uses or is refused; it is never sealed under the old
      // key into the new file.
      final svc = HeartbeatService(s.repository);
      Object? saveError;
      try {
        await svc.recordWeightKg(profileId: me, input: '69,0');
      } catch (e) {
        saveError = e;
      }
      s.sink.close();
      o.sink.close();
      await s.sink.lockReleased;
      await o.sink.lockReleased;

      final again = await vaultOn(FileLogSink(file)).unlock(pass);
      final text = await file.readAsString();
      expect(
        again.sink.open(text).unknown,
        0,
        reason: 'no line the passphrase cannot open',
      );
      expect(tempsOf(file), isEmpty);
      expect(
        error,
        isNot(isA<StorageWriteRefused>()),
        reason: 'never "nothing was changed" while the new file is in place',
      );
      // The new file, as checked, starts with this rotation's own line 1:
      // the rotation is done and the session saves under the new key.
      expect(error, isNull);
      expect(saveError, isNull);
      expect(await again.repository.records(me), hasLength(2));
      final byNew = await vaultOn(MemoryLogSink()..text = text)
          .recover(recoveryKey: newKey, newPassphrase: 'Başka bir uzun parola');
      expect(await byNew.repository.records(me), hasLength(2));
    });

    test('the check of the new file compares both slots with the new key: '
        'a recovery slot that opens with the new recovery key to another key '
        'is ROTATION_NOT_VERIFIED, nothing replaced', () async {
      final raw = _SwapsRecoverySlot();
      final (o, _) = await vaultWithRecord(vaultOn(raw));
      final before = raw.text!;
      await expectLater(
        o.sink.rotateDataKey(current: pass, recoveryKey: newKey, newKdf: cheap),
        throwsA(
          isA<KeyRotationRefused>().having(
            (e) => e.code,
            'code',
            'ROTATION_NOT_VERIFIED',
          ),
        ),
      );
      expect(raw.text, before);
    });

    test(
      'a session whose key the stored file no longer uses (another '
      'window rotated it and saved, on a file system without locks) '
      'refuses to append: VAULT_CHANGED, nothing sealed under the old key',
      () async {
        final raw = MemoryLogSink();
        final (o, me) = await vaultWithRecord(vaultOn(raw));
        final other = await EncryptedLogSink.unlock(
          raw,
          pass,
          kind: KeyKind.passphrase,
          derive: deriveInline,
        );
        await other.rotateDataKey(
          current: pass,
          recoveryKey: newKey,
          newKdf: cheap,
        );
        // That window saves again (a rotation alone keeps the file's size, so
        // a session that only compares sizes would not even look; G-40).
        await other.appendLine('{"review":"synthetic line"}');
        final rotated = raw.text!;

        await expectLater(
          HeartbeatService(o.repository)
              .recordWeightKg(profileId: me, input: '69,0'),
          throwsA(
            isA<StorageWriteRefused>().having(
              (e) => e.code,
              'code',
              'VAULT_CHANGED',
            ),
          ),
        );
        expect(raw.text, rotated, reason: 'nothing appended');
      },
    );
  });
}

/// A store whose staged copy, as read back, carries a recovery slot that the
/// new recovery key opens to a key other than the new data key.
class _SwapsRecoverySlot extends MemoryLogSink {
  @override
  Future<void> replaceVerified({
    required String expected,
    required String text,
    required Future<void> Function(String staged) verify,
    void Function()? onReplaced,
  }) async {
    final cut = text.indexOf('\n');
    final header = EnvelopeHeader.parse(text.substring(0, cut));
    final otherKey = Uint8List(32)..fillRange(0, 32, 7);
    final other = await KeySlot.wrap(
      KeyKind.recovery,
      newKey,
      otherKey,
      header.vaultId,
      derive: deriveInline,
      kdf: cheap(),
    );
    final staged =
        '${header.withSlot(other, otherKey).encode()}${text.substring(cut)}';
    return super.replaceVerified(
      expected: expected,
      text: text,
      verify: (_) => verify(staged),
      onReplaced: onReplaced,
    );
  }
}
