// S007 (G-39, D-064): the key slots on line 1 of an encrypted vault are
// authenticated as a set. A slot removed, put back from an older copy,
// edited or reordered, and the MAC dropped from a vault that had it, are
// refused at unlock, recovery, every re-read of line 1, passphrase change,
// rotation and backup, with nothing written; a vault from before S007 still
// opens and gains the MAC, also across a crash of that write. Only APIs
// that existed before S007 are used here, so every test runs (and fails)
// on the code before it. Synthetic data only; cheap Argon2id parameters.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/application/heartbeat_service.dart';
import 'package:human_health_os/src/data/backup/backup_bundle.dart';
import 'package:human_health_os/src/data/backup/data_files.dart';
import 'package:human_health_os/src/data/backup/data_files_io.dart';
import 'package:human_health_os/src/data/crypto/vault_crypto.dart';
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/data/local/storage_io.dart';
import 'package:human_health_os/src/data/local/vault_envelope.dart';

import 'encrypted_vault_test.dart' show cheap, cryptoFailure, envelopeError;
import 's001_change_passphrase_test.dart'
    show
        afterFirstLine,
        firstLine,
        next,
        recoveryKey,
        refused,
        tempsOf,
        vaultOn,
        vaultWithRecord;
import 'encrypted_vault_test.dart' as ev show pass;

const pass = ev.pass;
const changed = 'KEY_SLOTS_CHANGED';

Map<String, Object?> headOf(String text) =>
    (jsonDecode(firstLine(text)) as Map).cast<String, Object?>();

List<Map<String, Object?>> keysOf(Map<String, Object?> h) => [
  for (final k in h['keys']! as List) (k as Map).cast<String, Object?>(),
];

/// [text] with line 1 replaced by [h], every byte after it kept.
String withHead(String text, Map<String, Object?> h) =>
    '${jsonEncode(h)}\n${afterFirstLine(text)}';

/// [text] with line 1 changed by [change].
String edited(String text, void Function(Map<String, Object?> h) change) {
  final h = headOf(text);
  change(h);
  return withHead(text, h);
}

Uint8List _utf8(String s) => Uint8List.fromList(utf8.encode(s));

/// The data key of [text], opened from its [kind] slot with [secret], by
/// the published primitives alone (either version's associated data).
Uint8List dataKeyOf(String text, String secret, String kind) {
  final h = headOf(text);
  final id = h['vault_id']! as String;
  final slot = keysOf(h).firstWhere((k) => k['kind'] == kind);
  final kek = deriveKey(
    canonicalSecret(KeyKind.values.byName(kind), secret),
    KdfParams.fromJson((slot['kdf']! as Map).cast<String, Object?>()),
  );
  for (final aad in [
    'hhos-vault-enc/2|$id|key:$kind|in-mac-set',
    'hhos-vault-enc/1|$id|key:$kind',
  ]) {
    try {
      return openSealed(
        kek,
        base64Decode(slot['nonce']! as String),
        base64Decode(slot['wrapped']! as String),
        _utf8(aad),
      );
    } on CryptoFailure {
      // The other version's associated data.
    }
  }
  throw const CryptoFailure('NOT_AUTHENTIC');
}

/// A slot of [kind] wrapping [dataKey] under [secret] exactly as every app
/// before S007 wrapped it (envelope version 1).
Map<String, Object?> legacySlot(
  String kind,
  String secret,
  Uint8List dataKey,
  String vaultId,
) {
  final kdf = cheap();
  final kek = deriveKey(
    canonicalSecret(KeyKind.values.byName(kind), secret),
    kdf,
  );
  final s = seal(kek, dataKey, _utf8('hhos-vault-enc/1|$vaultId|key:$kind'));
  return {
    'kind': kind,
    'kdf': kdf.toJson(),
    'nonce': base64Encode(s.nonce),
    'wrapped': base64Encode(s.sealed),
  };
}

/// [text] as an app before S007 would have stored it: line 1 in envelope
/// version 1, no MAC, both slots wrapped the old way; entries unchanged.
String legacyOf(
  String text, {
  String passphrase = pass,
  String recovery = recoveryKey,
}) {
  final h = headOf(text);
  final id = h['vault_id']! as String;
  final key = dataKeyOf(text, passphrase, 'passphrase');
  return withHead(text, {
    'format': 'hhos-vault-enc',
    'envelope_version': 1,
    'vault_id': id,
    'aead': 'chacha20-poly1305',
    'keys': [
      legacySlot('passphrase', passphrase, key, id),
      legacySlot('recovery', recovery, key, id),
    ],
  });
}

/// A vault created and closed, as stored (one weight).
Future<String> storedVault() async {
  final raw = MemoryLogSink();
  final (o, _) = await vaultWithRecord(vaultOn(raw));
  o.sink.close();
  return raw.text!;
}

MemoryLogSink memoryWith(String text) => MemoryLogSink()..text = text;

Future<void> expectUnlockRefused(String text, String secret) async {
  final raw = memoryWith(text);
  await expectLater(vaultOn(raw).unlock(secret), envelopeError(changed));
  expect(raw.text, text, reason: 'nothing written');
}

Future<void> expectRecoveryRefused(String text) async {
  final raw = memoryWith(text);
  await expectLater(
    vaultOn(raw).recover(recoveryKey: recoveryKey, newPassphrase: next),
    envelopeError(changed),
  );
  expect(raw.text, text, reason: 'nothing written');
}

void main() {
  group('S007: line 1 of a new vault', () {
    test('carries envelope version 2 and a MAC; every slot is bound to it '
        '(it does not open as a slot of an older app)', () async {
      final text = await storedVault();
      final h = headOf(text);
      expect(h['envelope_version'], 2);
      expect(base64Decode(h['mac']! as String), hasLength(32));
      final id = h['vault_id']! as String;
      for (final (kind, secret) in [
        ('passphrase', pass),
        ('recovery', recoveryKey),
      ]) {
        final slot = keysOf(h).firstWhere((k) => k['kind'] == kind);
        final kek = deriveKey(
          canonicalSecret(KeyKind.values.byName(kind), secret),
          KdfParams.fromJson((slot['kdf']! as Map).cast<String, Object?>()),
        );
        expect(
          () => openSealed(
            kek,
            base64Decode(slot['nonce']! as String),
            base64Decode(slot['wrapped']! as String),
            _utf8('hhos-vault-enc/1|$id|key:$kind'),
          ),
          cryptoFailure('NOT_AUTHENTIC'),
          reason: kind,
        );
      }
      // Sealed entries keep their format and associated data.
      final first = (jsonDecode(afterFirstLine(text).split('\n').first) as Map)
          .cast<String, Object?>();
      final key = dataKeyOf(text, pass, 'passphrase');
      expect(
        utf8.decode(
          openSealed(
            key,
            base64Decode(first['n']! as String),
            base64Decode(first['c']! as String),
            _utf8('hhos-vault-enc/1|$id|entry:0'),
          ),
        ),
        contains('hhos-vault-log'),
      );
    });
  });

  group('S007: a changed slot list is refused at unlock and recovery, '
      'nothing written', () {
    test('a removed recovery slot: the passphrase does not open it', () async {
      final text = await storedVault();
      await expectUnlockRefused(
        edited(text, (h) {
          h['keys'] = [
            for (final k in keysOf(h))
              if (k['kind'] != 'recovery') k,
          ];
        }),
        pass,
      );
    });

    test('a removed passphrase slot: the recovery key does not put one back '
        'silently', () async {
      final text = await storedVault();
      final noPass = edited(text, (h) {
        h['keys'] = [
          for (final k in keysOf(h))
            if (k['kind'] != 'passphrase') k,
        ];
      });
      await expectRecoveryRefused(noPass);
    });

    test(
      'an older passphrase slot put back after a passphrase change: '
      'neither passphrase opens it, nor does the recovery key go on',
      () async {
        final raw = MemoryLogSink();
        final (o, _) = await vaultWithRecord(vaultOn(raw));
        final before = raw.text!;
        await o.changePassphrase!(current: pass, next: next);
        o.sink.close();
        final now = raw.text!;
        final older = keysOf(headOf(before))
            .firstWhere((k) => k['kind'] == 'passphrase');
        final replayed = edited(now, (h) {
          h['keys'] = [
            for (final k in keysOf(h))
              if (k['kind'] == 'passphrase') older else k,
          ];
        });
        await expectUnlockRefused(replayed, pass);
        // The new passphrase has no slot in that list any more.
        await expectLater(
          vaultOn(memoryWith(replayed)).unlock(next),
          cryptoFailure('NOT_AUTHENTIC'),
        );
        await expectRecoveryRefused(replayed);
        // The file as written opens with the new passphrase only.
        await expectLater(
          vaultOn(memoryWith(now)).unlock(pass),
          cryptoFailure('NOT_AUTHENTIC'),
        );
        expect(
          (await vaultOn(memoryWith(now)).unlock(next)).sink.vaultId,
          isNotEmpty,
        );
      },
    );

    test('an edited slot (key cost, salt or wrapped bytes of the other '
        'slot): refused', () async {
      final text = await storedVault();
      final edits = <String, void Function(Map<String, Object?>)>{
        'iterations': (k) => (k['kdf']! as Map)['iterations'] = 2,
        'salt': (k) =>
            (k['kdf']! as Map)['salt'] = base64Encode(randomBytes(16)),
        'wrapped': (k) {
          final w = base64Decode(k['wrapped']! as String)..[3] ^= 1;
          k['wrapped'] = base64Encode(w);
        },
      };
      for (final e in edits.entries) {
        final recoveryEdited = edited(text, (h) {
          final keys = keysOf(h);
          e.value(keys.firstWhere((k) => k['kind'] == 'recovery'));
          h['keys'] = keys;
        });
        await expectUnlockRefused(recoveryEdited, pass);
        final passEdited = edited(text, (h) {
          final keys = keysOf(h);
          e.value(keys.firstWhere((k) => k['kind'] == 'passphrase'));
          h['keys'] = keys;
        });
        // The edited slot itself no longer opens (or, with its cost
        // changed, opens to nothing); the recovery key sees the change.
        await expectRecoveryRefused(passEdited);
      }
    });

    test('swapped slots (the same two, in the other order): refused', () async {
      final text = await storedVault();
      final swapped = edited(text, (h) {
        h['keys'] = keysOf(h).reversed.toList();
      });
      await expectUnlockRefused(swapped, pass);
      await expectRecoveryRefused(swapped);
    });

    test('a slot added (a copy of the passphrase slot): refused', () async {
      final text = await storedVault();
      await expectUnlockRefused(
        edited(text, (h) {
          final keys = keysOf(h);
          h['keys'] = [...keys, keys.first];
        }),
        pass,
      );
    });
  });

  group('S007: no downgrade', () {
    test('the MAC dropped (version 1, or version 2 without it, or a MAC of '
        'another set): refused, nothing written', () async {
      final text = await storedVault();
      final other = await storedVault();
      final cases = {
        'version 1, no MAC': edited(text, (h) {
          h['envelope_version'] = 1;
          h.remove('mac');
        }),
        'version 1, MAC kept': edited(text, (h) => h['envelope_version'] = 1),
        'version 2, no MAC': edited(text, (h) => h.remove('mac')),
        'version 2, MAC damaged': edited(text, (h) {
          final m = base64Decode(h['mac']! as String)..[0] ^= 1;
          h['mac'] = base64Encode(m);
        }),
        'version 2, another vault\'s MAC': edited(
          text,
          (h) => h['mac'] = headOf(other)['mac'],
        ),
      };
      for (final c in cases.entries) {
        final raw = memoryWith(c.value);
        await expectLater(
          vaultOn(raw).unlock(pass),
          envelopeError(changed),
          reason: c.key,
        );
        await expectLater(
          vaultOn(raw).recover(recoveryKey: recoveryKey, newPassphrase: next),
          envelopeError(changed),
          reason: c.key,
        );
        expect(raw.text, c.value, reason: 'nothing written: ${c.key}');
      }
    });

    test('in a session: line 1 replaced by one without the MAC (same key, '
        'slots wrapped the old way) is refused at the next save', () async {
      final raw = MemoryLogSink();
      final (o, me) = await vaultWithRecord(vaultOn(raw));
      final downgraded = legacyOf(raw.text!);
      raw.text = downgraded;
      await expectLater(
        HeartbeatService(o.repository)
            .recordWeightKg(profileId: me, input: '70'),
        refused(changed),
      );
      expect(raw.text, downgraded, reason: 'nothing appended');
    });
  });

  group('S007: line 1 changed behind an open session', () {
    late MemoryLogSink raw;
    late OpenedVault o;
    late String me;
    late String tampered;
    setUp(() async {
      raw = MemoryLogSink();
      (o, me) = await vaultWithRecord(vaultOn(raw));
      tampered = edited(raw.text!, (h) {
        h['keys'] = [
          for (final k in keysOf(h))
            if (k['kind'] != 'recovery') k,
        ];
      });
      raw.text = tampered;
    });

    test('the next save is refused; nothing appended', () async {
      await expectLater(
        HeartbeatService(o.repository)
            .recordWeightKg(profileId: me, input: '70'),
        refused(changed),
      );
      expect(raw.text, tampered);
    });

    test('a passphrase change is refused; nothing written', () async {
      await expectLater(
        o.changePassphrase!(current: pass, next: next),
        refused(changed),
      );
      expect(raw.text, tampered);
    });

    test('a key rotation is refused, also its passphrase check; nothing '
        'written', () async {
      await expectLater(o.rotateKey!.check(pass), refused(changed));
      await expectLater(
        o.rotateKey!.rotate(current: pass, recoveryKey: recoveryKey),
        refused(changed),
      );
      expect(raw.text, tampered);
    });

    test('a backup of the file is refused', () async {
      await expectLater(o.sink.readBoth(), envelopeError(changed));
    });
  });

  group('S007: a vault from before S007 (envelope version 1, no MAC)', () {
    for (final onFiles in [false, true]) {
      test('${onFiles ? 'real files' : 'memory'}: opens with its passphrase, '
          'gains the MAC right after unlock; the recovery slot and entries '
          'byte for byte (S008: the passphrase slot wrapped again); opens '
          'again with the passphrase and the recovery key', () async {
        final legacy = legacyOf(await storedVault());
        final LogSink raw;
        File? file;
        if (onFiles) {
          final dir = await Directory.systemTemp.createTemp('s007-legacy-');
          addTearDown(() => dir.delete(recursive: true));
          file = File('${dir.path}/vault.hhosvault')..writeAsStringSync(legacy);
          raw = FileLogSink(file);
        } else {
          raw = memoryWith(legacy);
        }
        final o = await vaultOn(raw).unlock(pass);
        expect(o.report.warnings, isEmpty);
        o.sink.close();
        final after = (await raw.read())!;
        expect(afterFirstLine(after), afterFirstLine(legacy));
        final h0 = headOf(legacy), h1 = headOf(after);
        expect(h1['envelope_version'], 2);
        expect(h1['mac'], isA<String>());
        // S008: the passphrase slot is wrapped again (same key cost and
        // salt) bound to the MAC; the recovery slot stays byte for byte.
        final k0 = keysOf(h0), k1 = keysOf(h1);
        expect(jsonEncode(k1[1]), jsonEncode(k0[1]));
        expect(jsonEncode(k1[0]['kdf']), jsonEncode(k0[0]['kdf']));
        expect(k1[0]['kind'], 'passphrase');
        expect(k1[0]['wrapped'], isNot(k0[0]['wrapped']));
        if (file != null) expect(tempsOf(file), isEmpty);
        final again = await vaultOn(raw).unlock(pass);
        again.sink.close();
        expect((await raw.read())!, after, reason: 'written once');
        final byKey = await vaultOn(raw)
            .recover(recoveryKey: recoveryKey, newPassphrase: next);
        byKey.sink.close();
        expect(headOf((await raw.read())!)['envelope_version'], 2);
        // Once it has the MAC, its own old line 1 with a slot changed is
        // refused like any other.
        await expectUnlockRefused(
          edited((await raw.read())!, (h) {
            h['keys'] = keysOf(h).reversed.toList();
          }),
          next,
        );
      });
    }

    test('a recovery adds the MAC too (the usual two slots)', () async {
      final raw = memoryWith(legacyOf(await storedVault()));
      final o = await vaultOn(raw)
          .recover(recoveryKey: recoveryKey, newPassphrase: next);
      o.sink.close();
      expect(headOf(raw.text!)['envelope_version'], 2);
      expect((await vaultOn(raw).unlock(next)).report.warnings, isEmpty);
    });

    test(
      'without its passphrase slot: never given the MAC at unlock, and '
      'the recovery key does not add a passphrase slot back silently',
      () async {
        final noPass = edited(legacyOf(await storedVault()), (h) {
          h['keys'] = [
            for (final k in keysOf(h))
              if (k['kind'] != 'passphrase') k,
          ];
        });
        await expectRecoveryRefused(noPass);
      },
    );

    test('without its recovery slot: opens with the passphrase (no lockout) '
        'but is not given the MAC over that set', () async {
      final noRecovery = edited(legacyOf(await storedVault()), (h) {
        h['keys'] = [
          for (final k in keysOf(h))
            if (k['kind'] != 'recovery') k,
        ];
      });
      final raw = memoryWith(noRecovery);
      final o = await vaultOn(raw).unlock(pass);
      o.sink.close();
      expect(raw.text, noRecovery);
    });

    test('a crash while the MAC is written (before the rename): the vault '
        'opens as it was, the leftover goes at the next open, which adds '
        'the MAC', () async {
      final dir = await Directory.systemTemp.createTemp('s007-crash-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/vault.hhosvault');
      final legacy = legacyOf(await storedVault());
      file.writeAsStringSync(legacy);
      final crashing = EncryptedVault(
        raw: FileLogSink(
          file,
          rename: (tmp, to) async =>
              throw const FileSystemException('power lost (stand-in)'),
        ),
        location: file.path,
        newKdf: cheap,
      );
      final o = await crashing.unlock(pass);
      expect(o.report.warnings, isEmpty, reason: 'opened all the same');
      o.sink.close();
      expect(file.readAsStringSync(), legacy, reason: 'old line 1 in place');
      expect(tempsOf(file), hasLength(1), reason: 'the crash leftover');
      final again = await vaultOn(FileLogSink(file)).unlock(pass);
      again.sink.close();
      expect(tempsOf(file), isEmpty);
      expect(headOf(file.readAsStringSync())['envelope_version'], 2);
      expect(afterFirstLine(file.readAsStringSync()), afterFirstLine(legacy));
    });

    test('a crash right after the rename: the new line 1 is complete and '
        'the vault opens with it', () async {
      final dir = await Directory.systemTemp.createTemp('s007-crash2-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/vault.hhosvault');
      final legacy = legacyOf(await storedVault());
      file.writeAsStringSync(legacy);
      final crashing = EncryptedVault(
        raw: FileLogSink(
          file,
          rename: (tmp, to) async {
            await tmp.rename(to);
            throw const FileSystemException('power lost (stand-in)');
          },
        ),
        location: file.path,
        newKdf: cheap,
      );
      (await crashing.unlock(pass)).sink.close();
      expect(headOf(file.readAsStringSync())['envelope_version'], 2);
      final again = await vaultOn(FileLogSink(file)).unlock(pass);
      expect(again.report.warnings, isEmpty);
      again.sink.close();
    });
  });

  group('S007: backups', () {
    late Directory tmp;
    late File file;
    setUp(() {
      tmp = Directory.systemTemp.createTempSync('s007-backup-');
      file = File('${tmp.path}/vault.hhosvault');
    });
    tearDown(() => tmp.deleteSync(recursive: true));

    EncryptedVault vault() => EncryptedVault(
      raw: FileLogSink(file),
      location: file.path,
      newKdf: cheap,
      filesFor: (sink) => FileDataFiles(
        dataDir: tmp,
        vault: file,
        target: RestoreTarget.encrypted(sink.open),
      ),
    );

    String bundleOf(String envelope, String inner) =>
        createEncryptedBackupBundle(
          envelopeText: envelope,
          innerLogText: inner,
          appVersion: 't',
          sourceRevision: 't',
          createdAt: DateTime.utc(2026, 12, 9),
        );

    /// Restores [bundle] (opened with [secret]) over a fresh, empty vault
    /// and returns what is stored afterwards.
    Future<String> restoreInto(String bundle, String secret) async {
      final fresh = await vault().create(
        passphrase: 'another long passphrase',
        recoveryKey: recoveryKey,
      );
      final staged = await unlockStagedRestore(
        stageRestore(bundle),
        secret,
        kind: KeyKind.passphrase,
      );
      await fresh.files!.restore(staged, now: DateTime.utc(2026, 12, 9));
      fresh.sink.close();
      return file.readAsStringSync();
    }

    test('a backup of a new vault carries line 1 with the MAC; it restores '
        'and opens', () async {
      final (o, _) = await vaultWithRecord(vault());
      final both = await o.sink.readBoth();
      expect(headOf(both.raw)['mac'], isA<String>());
      final bundle = bundleOf(both.raw, both.opened.inner);
      o.sink.close();
      file.deleteSync();
      final restored = await restoreInto(bundle, pass);
      expect(headOf(restored)['envelope_version'], 2);
      expect((await vault().unlock(pass)).report.warnings, isEmpty);
    });

    test('a backup of a vault from before S007 still restores; the restored '
        'vault opens and gains the MAC', () async {
      final (o, _) = await vaultWithRecord(vault());
      final both = await o.sink.readBoth();
      o.sink.close();
      final legacy = legacyOf(both.raw);
      final bundle = bundleOf(legacy, both.opened.inner);
      file.deleteSync();
      final restored = await restoreInto(bundle, pass);
      expect(restored, legacy, reason: 'restored byte for byte');
      final opened = await vault().unlock(pass);
      expect(opened.report.warnings, isEmpty);
      opened.sink.close();
      expect(headOf(file.readAsStringSync())['envelope_version'], 2);
    });

    test(
      'a backup whose slot list was changed (swapped, a slot removed, '
      'the MAC dropped), checksum recomputed: refused before any write',
      () async {
        final (o, _) = await vaultWithRecord(vault());
        final both = await o.sink.readBoth();
        o.sink.close();
        final cases = {
          'swapped': edited(both.raw, (h) {
            h['keys'] = keysOf(h).reversed.toList();
          }),
          'recovery removed': edited(both.raw, (h) {
            h['keys'] = [
              for (final k in keysOf(h))
                if (k['kind'] != 'recovery') k,
            ];
          }),
          'MAC dropped': edited(both.raw, (h) {
            h['envelope_version'] = 1;
            h.remove('mac');
          }),
        };
        for (final c in cases.entries) {
          await expectLater(
            unlockStagedRestore(
              stageRestore(bundleOf(c.value, both.opened.inner)),
              pass,
              kind: KeyKind.passphrase,
            ),
            throwsA(
              isA<BackupError>().having(
                (e) => e.code,
                'code',
                'BACKUP_KEY_SLOTS_CHANGED',
              ),
            ),
            reason: c.key,
          );
        }
      },
    );
  });
}
