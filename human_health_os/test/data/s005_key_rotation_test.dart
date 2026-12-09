// S005 (G-33 second slice): the data key of an open encrypted vault is
// rotated. Every entry is sealed again under a new random key, wrapped
// under the same passphrase and a new recovery key; the new file is written
// beside the log, read back and checked, then renamed over it. A crash at
// any step leaves a vault that opens with the old key or the new one, with
// every record intact. Synthetic data only; cheap Argon2id parameters.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/application/heartbeat_service.dart';
import 'package:human_health_os/src/data/crypto/recovery_key.dart';
import 'package:human_health_os/src/data/crypto/vault_crypto.dart';
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/data/local/sealed_preferences.dart';
import 'package:human_health_os/src/data/local/storage_io.dart';
import 'package:human_health_os/src/data/local/vault_envelope.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';

import 'encrypted_vault_test.dart' show cheap, cryptoFailure, pass;
import 'i003_import_atomic_test.dart' show DiskBudget, FullDiskFile;
import 's001_change_passphrase_test.dart'
    show
        FirstId,
        afterFirstLine,
        firstLine,
        recoveryKey,
        refused,
        tempsOf,
        vaultOn,
        vaultWithRecord;

final newKey = newRecoveryKey();

Matcher rotationRefused(String code) =>
    throwsA(isA<KeyRotationRefused>().having((e) => e.code, 'code', code));

/// The logical log of [text] opened with [secret] on a fresh vault over a
/// copy (a restart): the records and the decrypted lines.
Future<OpenedVault> reopen(
  String text,
  String secret, {
  bool recovery = false,
}) {
  final copy = MemoryLogSink()..text = text;
  final v = vaultOn(copy);
  return recovery
      ? v.recover(recoveryKey: secret, newPassphrase: 'Başka bir uzun parola')
      : v.unlock(secret);
}

/// A vault with three saved weights.
Future<(OpenedVault, String)> vaultWithRecords(EncryptedVault vault) async {
  final (o, me) = await vaultWithRecord(vault);
  final svc = HeartbeatService(o.repository);
  await svc.recordWeightKg(profileId: me, input: '70,9');
  await svc.recordWeightKg(profileId: me, input: '70,5');
  return (o, me);
}

/// The sealed lines after line 1.
List<String> sealedLines(String text) =>
    afterFirstLine(text).split('\n').where((l) => l.isNotEmpty).toList();

void main() {
  group('S005 rotate the data key while unlocked', () {
    test('every entry is sealed again; the decrypted log is the same byte '
        'for byte; the passphrase still opens it, the new recovery key opens '
        'it, the old recovery key does not; the vault id stays', () async {
      final raw = MemoryLogSink();
      final vault = vaultOn(raw);
      final (o, me) = await vaultWithRecords(vault);
      final before = raw.text!;
      final innerBefore = (await reopen(before, pass)).sink.open(before).inner;

      await o.rotateKey!.rotate(current: pass, recoveryKey: newKey);
      final after = raw.text!;

      final oldLines = sealedLines(before);
      final newLines = sealedLines(after);
      expect(newLines, hasLength(oldLines.length));
      for (var i = 0; i < newLines.length; i++) {
        expect(newLines[i], isNot(oldLines[i]), reason: 'line $i sealed anew');
        expect(
          (jsonDecode(newLines[i]) as Map)['s'],
          (jsonDecode(oldLines[i]) as Map)['s'],
          reason: 'same sequence number',
        );
      }
      expect(firstLine(after), isNot(firstLine(before)));
      for (final secret in [
        pass,
        recoveryKey,
        newKey,
        'body.weight',
        'record.append',
      ]) {
        expect(after, isNot(contains(secret)), reason: 'nothing readable');
      }

      final again = await vault.unlock(pass);
      expect(again.sink.vaultId, o.sink.vaultId);
      expect(again.report.warnings, isEmpty);
      expect(await again.repository.records(me), hasLength(3));
      expect(again.sink.open(after).inner, innerBefore, reason: 'same log');

      await expectLater(
        reopen(after, recoveryKey, recovery: true),
        cryptoFailure('NOT_AUTHENTIC'),
      );
      final byNew = await reopen(after, newKey, recovery: true);
      expect(await byNew.repository.records(me), hasLength(3));

      // The old key no longer opens a single line of the new file.
      final old = await reopen(before, pass);
      // S007: the new line 1 is not proven by the old key at all.
      expect(
        () => old.sink.open(after),
        throwsA(
          isA<VaultEnvelopeError>().having(
            (e) => e.code,
            'code',
            'KEY_SLOTS_CHANGED',
          ),
        ),
      );
      final oldHead = before.substring(0, before.indexOf('\n'));
      final newBody = after.substring(after.indexOf('\n'));
      expect(
        old.sink.open('$oldHead$newBody').unreadable,
        newLines.length,
        reason: 'opened with the old key every line is unreadable',
      );
    });

    test('a copy made before the rotation (a backup) still opens with the old '
        'passphrase and the old recovery key, with every record', () async {
      final raw = MemoryLogSink();
      final (o, me) = await vaultWithRecords(vaultOn(raw));
      final backup = (await o.sink.readBoth()).raw;
      await o.rotateKey!.rotate(current: pass, recoveryKey: newKey);
      expect(raw.text, isNot(backup));
      final byPass = await reopen(backup, pass);
      expect(await byPass.repository.records(me), hasLength(3));
      final byOld = await reopen(backup, recoveryKey, recovery: true);
      expect(await byOld.repository.records(me), hasLength(3));
      await expectLater(
        reopen(backup, newKey, recovery: true),
        cryptoFailure('NOT_AUTHENTIC'),
      );
      // A backup made after it describes the new file with the new key.
      final now = await o.sink.readBoth();
      expect(now.raw, raw.text);
      expect(now.opened.unknown, 0);
    });

    test('the session keeps saving after the rotation under the new key; '
        'nothing is reported missing after a restart', () async {
      final raw = MemoryLogSink();
      final vault = vaultOn(raw);
      final (o, me) = await vaultWithRecords(vault);
      await o.rotateKey!.rotate(current: pass, recoveryKey: newKey);
      await HeartbeatService(o.repository)
          .recordWeightKg(profileId: me, input: '69,9');
      final again = await vault.unlock(pass);
      expect(await again.repository.records(me), hasLength(4));
      expect(again.report.warnings, isEmpty);
      // The line saved after it is sealed with the new key: the copy taken
      // before the rotation cannot read it.
      expect(again.sink.open(raw.text!).unknown, 0);
    });

    test('a wrong current passphrase is refused before anything is written '
        '(memory and a real file); the check alone writes nothing', () async {
      final raw = MemoryLogSink();
      final (o, _) = await vaultWithRecords(vaultOn(raw));
      final before = raw.text;
      await expectLater(
        o.rotateKey!.check('$pass '),
        cryptoFailure('NOT_AUTHENTIC'),
      );
      await expectLater(
        o.rotateKey!.rotate(current: '$pass ', recoveryKey: newKey),
        cryptoFailure('NOT_AUTHENTIC'),
      );
      await o.rotateKey!.check(pass);
      expect(raw.text, before);

      final dir = await Directory.systemTemp.createTemp('s002r-wrong');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/vault.hhosvault');
      final (fo, _) = await vaultWithRecords(vaultOn(FileLogSink(file)));
      final bytes = await file.readAsBytes();
      final modified = await file.lastModified();
      await expectLater(
        fo.rotateKey!.rotate(
          current: 'not the passphrase',
          recoveryKey: newKey,
        ),
        cryptoFailure('NOT_AUTHENTIC'),
      );
      await expectLater(
        fo.rotateKey!.rotate(current: pass, recoveryKey: 'not a key'),
        throwsA(isA<RecoveryKeyFormatError>()),
      );
      expect(await file.readAsBytes(), bytes);
      expect(await file.lastModified(), modified);
      expect(tempsOf(file), isEmpty);
    });

    test('a passphrase slot from another key (same vault id) is never '
        'replaced: VAULT_CHANGED, nothing written', () async {
      final a = MemoryLogSink();
      final b = MemoryLogSink();
      final (oa, _) = await vaultWithRecord(vaultOn(a, ids: FirstId('same')));
      await vaultWithRecord(vaultOn(b, ids: FirstId('same')));
      a.text = '${firstLine(b.text!)}\n${afterFirstLine(a.text!)}';
      final before = a.text;
      await expectLater(
        oa.rotateKey!.rotate(current: pass, recoveryKey: newKey),
        refused('VAULT_CHANGED'),
      );
      expect(a.text, before);
    });

    test(
      'a vault with an entry it cannot read is not rotated '
      '(VAULT_NOT_WHOLE): the entry would be lost; nothing written',
      () async {
        final raw = MemoryLogSink();
        final vault = vaultOn(raw);
        await vaultWithRecords(vault);
        final lines = raw.text!.split('\n');
        final m = (jsonDecode(lines[2]) as Map).cast<String, Object?>();
        final c = base64Decode(m['c']! as String)..[0] ^= 1;
        lines[2] = jsonEncode({...m, 'c': base64Encode(c)});
        raw.text = lines.join('\n');
        final o = await vault.unlock(pass);
        expect(o.report.warnings, isNotEmpty);
        final before = raw.text;
        await expectLater(
          o.rotateKey!.rotate(current: pass, recoveryKey: newKey),
          rotationRefused('VAULT_NOT_WHOLE'),
        );
        expect(raw.text, before);
      },
    );

    test('a new file that does not read back as the same entries is never '
        'put in place: ROTATION_NOT_VERIFIED, the log unchanged', () async {
      final raw = _CorruptsStaged();
      final (o, me) = await vaultWithRecords(vaultOn(raw));
      final before = raw.text;
      raw.corrupt = true;
      await expectLater(
        o.rotateKey!.rotate(current: pass, recoveryKey: newKey),
        rotationRefused('ROTATION_NOT_VERIFIED'),
      );
      expect(raw.text, before);
      // The session still saves with the old key.
      await HeartbeatService(o.repository)
          .recordWeightKg(profileId: me, input: '69,0');
      expect(
        await (await reopen(raw.text!, pass)).repository.records(me),
        hasLength(4),
      );
    });

    test('a log that changed after it was read is not replaced: '
        'VAULT_CHANGED (memory and a real file)', () async {
      final raw = MemoryLogSink();
      final (o, _) = await vaultWithRecords(vaultOn(raw));
      String? grown;
      await expectLater(
        o.repository.exclusive(
          () => o.sink.rotateDataKey(
            current: pass,
            recoveryKey: newKey,
            newKdf: cheap,
            at: (step) async {
              if (step == KeyRotationStep.afterVerify) {
                raw.text = grown = '${raw.text}{"s":99}\n';
              }
            },
          ),
        ),
        refused('VAULT_CHANGED'),
      );
      expect(raw.text, grown);

      final dir = await Directory.systemTemp.createTemp('s002r-grown');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/vault.hhosvault');
      final (fo, _) = await vaultWithRecords(vaultOn(FileLogSink(file)));
      late List<int> bytes;
      await expectLater(
        fo.sink.rotateDataKey(
          current: pass,
          recoveryKey: newKey,
          newKdf: cheap,
          at: (step) async {
            if (step == KeyRotationStep.afterVerify) {
              await file.writeAsString('{"s":99}\n', mode: FileMode.append);
              bytes = await file.readAsBytes();
            }
          },
        ),
        refused('VAULT_CHANGED'),
      );
      expect(await file.readAsBytes(), bytes);
      expect(tempsOf(file), isEmpty, reason: 'the new file was removed');
    });

    test('a full disk part way through the new file: VAULT_WRITE_FAILED, the '
        'log byte for byte as it was, no temporary file left', () async {
      final dir = await Directory.systemTemp.createTemp('s002r-full');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/vault.hhosvault');
      final (o, me) = await vaultWithRecords(vaultOn(FileLogSink(file)));
      final bytes = await file.readAsBytes();
      final budget = DiskBudget()..left = 100;
      await IOOverrides.runZoned(
        () => expectLater(
          o.rotateKey!.rotate(current: pass, recoveryKey: newKey),
          refused('VAULT_WRITE_FAILED'),
        ),
        createFile: (path) => FullDiskFile(path, budget),
      );
      expect(await file.readAsBytes(), bytes);
      expect(tempsOf(file), isEmpty);
      final again = await vaultOn(FileLogSink(file)).unlock(pass);
      expect(await again.repository.records(me), hasLength(3));
    });

    for (final step in [null, ...KeyRotationStep.values]) {
      final name = step?.name ?? 'midWrite';
      test('a crash at $name: after a restart the vault opens with the '
          'passphrase and one of the two keys, every record intact; leftovers '
          'are removed when it opens', () async {
        final dir = await Directory.systemTemp.createTemp('s002r-crash');
        addTearDown(() => dir.delete(recursive: true));
        final file = File('${dir.path}/vault.hhosvault');
        final (o, me) = await vaultWithRecords(vaultOn(FileLogSink(file)));
        final before = await file.readAsString();
        final innerBefore = o.sink.open(before).inner;

        // The process stops at the step for good: nothing after it runs.
        final reached = Completer<void>();
        final never = Completer<void>().future;
        Future<void> at(KeyRotationStep s) async {
          if (s != step) return;
          reached.complete();
          await never;
        }

        if (step == null) {
          IOOverrides.runZoned(
            () => unawaited(
              o.sink.rotateDataKey(
                current: pass,
                recoveryKey: newKey,
                newKdf: cheap,
              ),
            ),
            createFile: (path) => path.endsWith('.tmp')
                ? _HalfThenStops(path, reached)
                : FullDiskFile(path, DiskBudget()),
          );
        } else {
          unawaited(
            o.sink.rotateDataKey(
              current: pass,
              recoveryKey: newKey,
              newKdf: cheap,
              at: at,
            ),
          );
        }
        await reached.future.timeout(const Duration(seconds: 20));

        final renamed = step == KeyRotationStep.afterRename;
        final leftover = tempsOf(file);
        expect(
          leftover,
          hasLength(switch (step) {
            null ||
            KeyRotationStep.afterWrite ||
            KeyRotationStep.afterVerify => 1,
            _ => 0,
          }),
          reason: 'what the crash leaves beside the log',
        );
        for (final t in leftover) {
          expect(
            await t.readAsString(),
            isNot(contains('body.weight')),
            reason: 'the new file holds sealed lines only',
          );
        }

        // Restart: a new process, a new sink over the same file.
        final restarted = vaultOn(FileLogSink(file));
        final again = await restarted.unlock(pass);
        expect(again.report.warnings, isEmpty);
        expect(await again.repository.records(me), hasLength(3));
        final now = await file.readAsString();
        expect(again.sink.open(now).inner, innerBefore, reason: 'same log');
        expect(now == before, !renamed, reason: 'old or new file, whole');
        expect(tempsOf(file), isEmpty, reason: 'removed when it opened');

        final good = renamed ? newKey : recoveryKey;
        final bad = renamed ? recoveryKey : newKey;
        final byKey = await reopen(now, good, recovery: true);
        expect(await byKey.repository.records(me), hasLength(3));
        await expectLater(
          reopen(now, bad, recovery: true),
          cryptoFailure('NOT_AUTHENTIC'),
        );
      });
    }

    test('refused once the session stopped writing (restore, import switch, '
        'app lock); nothing written', () async {
      for (final stop in <Future<void> Function(OpenedVault)>[
        (o) async => o.repository.lock('VAULT_REPLACED'),
        (o) => o.repository.lockAndDrain('RESTART_REQUIRED'),
        (o) async {
          await o.repository.close();
          o.sink.close();
        },
      ]) {
        final raw = MemoryLogSink();
        final (o, _) = await vaultWithRecords(vaultOn(raw));
        final before = raw.text;
        await stop(o);
        await expectLater(
          o.rotateKey!.rotate(current: pass, recoveryKey: newKey),
          throwsA(isA<StorageWriteRefused>()),
        );
        await expectLater(
          o.rotateKey!.check(pass),
          throwsA(isA<StorageWriteRefused>()),
        );
        expect(raw.text, before);
      }
    });

    test('the app lock during a rotation: the key is dropped and never comes '
        'back, the file opens with the passphrase', () async {
      final raw = MemoryLogSink();
      final vault = vaultOn(raw);
      final (o, me) = await vaultWithRecords(vault);
      final rotating = o.sink.rotateDataKey(
        current: pass,
        recoveryKey: newKey,
        newKdf: cheap,
        at: (step) async {
          if (step == KeyRotationStep.afterVerify) o.sink.close();
        },
      );
      await rotating;
      expect(o.sink.isClosed, isTrue);
      expect(o.sink.keyWiped, isTrue, reason: 'the new key never landed');
      expect(() => o.sink.sealPreferences('{}'), throwsA(anything));
      final again = await vault.unlock(pass);
      expect(await again.repository.records(me), hasLength(3));
    });

    test(
      'a second rotation while one runs is refused at once '
      '(KEY_ROTATION_RUNNING); saves in flight before and after both land',
      () async {
        final raw = MemoryLogSink();
        final vault = vaultOn(raw);
        final (o, me) = await vaultWithRecords(vault);
        final svc = HeartbeatService(o.repository);
        final saving = svc.recordWeightKg(profileId: me, input: '72,2');
        final first = o.rotateKey!.rotate(current: pass, recoveryKey: newKey);
        final second = o.rotateKey!.rotate(
          current: pass,
          recoveryKey: newRecoveryKey(),
        );
        final saving2 = svc.recordWeightKg(profileId: me, input: '72,3');
        await expectLater(second, rotationRefused('KEY_ROTATION_RUNNING'));
        await Future.wait([saving, first, saving2]);
        final again = await vault.unlock(pass);
        expect(await again.repository.records(me), hasLength(5));
        expect(again.report.warnings, isEmpty);
        final byNew = await reopen(raw.text!, newKey, recovery: true);
        expect(await byNew.repository.records(me), hasLength(5));
        // Once it ended, another rotation may run.
        await o.rotateKey!.rotate(current: pass, recoveryKey: recoveryKey);
        final back = await reopen(raw.text!, recoveryKey, recovery: true);
        expect(await back.repository.records(me), hasLength(5));
      },
    );

    test('every key derived for the rotation is overwritten with zeros once '
        'used; the new slots have fresh salts', () async {
      final derived = <Uint8List>[];
      Future<Uint8List> recording(String secret, KdfParams p) async {
        final k = deriveKey(secret, p);
        derived.add(k);
        return k;
      }

      final raw = MemoryLogSink();
      final vault = EncryptedVault(
        raw: raw,
        location: 'test',
        newKdf: cheap,
        derive: recording,
      );
      final (o, me) = await vaultWithRecords(vault);
      final before = raw.text!;
      derived.clear();
      await o.rotateKey!.rotate(current: pass, recoveryKey: newKey);
      expect(o.sink.keyWiped, isFalse, reason: 'the new key is in use');
      // Check, wrap twice, read both slots back.
      expect(derived, hasLength(5));
      for (final k in derived) {
        expect(k, everyElement(0));
      }
      final h0 = EnvelopeHeader.parse(firstLine(before));
      final h1 = EnvelopeHeader.parse(firstLine(raw.text!));
      for (final kind in KeyKind.values) {
        expect(h1.slot(kind)!.kdf.salt, isNot(h0.slot(kind)!.kdf.salt));
      }
      expect(
        await (await vault.unlock(pass)).repository.records(me),
        hasLength(3),
      );
    });

    test('display preferences sealed beside the vault are sealed again under '
        'the new key', () async {
      final raw = MemoryLogSink();
      String? stored;
      final vault = EncryptedVault(
        raw: raw,
        location: 'test',
        newKdf: cheap,
        preferencesFor: (sink) => SealedAppearanceStore(
          sink: sink,
          read: () async => stored,
          write: (t) async => stored = t,
        ),
      );
      final (o, _) = await vaultWithRecords(vault);
      await o.preferences!.save(
        const AppearanceSettings(language: LanguageChoice.tr),
      );
      final sealedBefore = stored;
      await o.rotateKey!.rotate(current: pass, recoveryKey: newKey);
      expect(stored, isNot(sealedBefore));
      final again = await vault.unlock(pass);
      final prefs = await again.preferences!.load();
      expect(prefs.language, LanguageChoice.tr);
      expect(again.preferences!.state, SealedPreferencesState.readable);
    });
  });
}

/// Hands the rotation's check a staged copy with one sealed byte changed.
class _CorruptsStaged extends MemoryLogSink {
  bool corrupt = false;

  @override
  Future<void> replaceVerified({
    required String expected,
    required String text,
    required Future<void> Function(String staged) verify,
    void Function()? onReplaced,
  }) => super.replaceVerified(
    expected: expected,
    text: text,
    verify: (staged) {
      if (!corrupt) return verify(staged);
      final lines = staged.split('\n');
      final m = (jsonDecode(lines[2]) as Map).cast<String, Object?>();
      final c = base64Decode(m['c']! as String)..[3] ^= 0x10;
      lines[2] = jsonEncode({...m, 'c': base64Encode(c)});
      return verify(lines.join('\n'));
    },
    onReplaced: onReplaced,
  );
}

/// A temporary file whose write stores half of its bytes, then the process
/// stops (the future never completes).
class _HalfThenStops extends FullDiskFile {
  _HalfThenStops(String path, this.reached) : super(path, DiskBudget());

  final Completer<void> reached;

  @override
  Future<File> writeAsBytes(
    List<int> bytes, {
    FileMode mode = FileMode.write,
    bool flush = false,
  }) async {
    await real.writeAsBytes(bytes.sublist(0, bytes.length ~/ 2), flush: true);
    reached.complete();
    await Completer<void>().future;
    return this;
  }
}
