// S008 (S007 review F-3, G-39, D-064): at the first unlock of a vault whose
// line 1 holds a key slot an older app wrapped (unbound to the MAC), the
// same crash-safe line-1 write that adds the MAC wraps the opening slot
// again with the associated data of a version-2 slot, reusing the wrapping
// key the unlock derived (no second key derivation). A recovery does the
// same for the recovery slot. Afterwards a line 1 stripped of its MAC, with
// or without its recovery slot, is refused in a fresh session; old backups
// still restore; a crash at any step leaves a vault the passphrase opens.
// Synthetic data only; cheap Argon2id parameters.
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
import 'package:human_health_os/src/domain/ports/health_repository.dart'
    show StorageWriteRefused;

import 'encrypted_vault_test.dart' show cheap;
import 's001_change_passphrase_test.dart'
    show
        afterFirstLine,
        firstLine,
        next,
        recoveryKey,
        tempsOf,
        vaultOn,
        vaultWithRecord;
import 's007_key_slot_set_test.dart'
    show
        dataKeyOf,
        edited,
        expectRecoveryRefused,
        expectUnlockRefused,
        headOf,
        keysOf,
        legacyOf,
        memoryWith,
        pass,
        storedVault;
import 's007_review_test.dart' show withoutMac;

Uint8List _utf8(String s) => Uint8List.fromList(utf8.encode(s));

/// Whether the [kind] slot of [text] is bound to the MAC'd line 1 (opens
/// only with the version-2 associated data), judged with the published
/// primitives alone: true bound, false unbound (an older app's slot).
bool boundOf(String text, String secret, String kind) {
  final h = headOf(text);
  final id = h['vault_id']! as String;
  final slot = keysOf(h).firstWhere((k) => k['kind'] == kind);
  final kek = deriveKey(
    canonicalSecret(KeyKind.values.byName(kind), secret),
    KdfParams.fromJson((slot['kdf']! as Map).cast<String, Object?>()),
  );
  bool opens(String aad) {
    try {
      openSealed(
        kek,
        base64Decode(slot['nonce']! as String),
        base64Decode(slot['wrapped']! as String),
        _utf8(aad),
      );
      return true;
    } on CryptoFailure {
      return false;
    }
  }

  final bound = opens('hhos-vault-enc/2|$id|key:$kind|in-mac-set');
  final unbound = opens('hhos-vault-enc/1|$id|key:$kind');
  expect(bound != unbound, isTrue, reason: 'opens with exactly one');
  return bound;
}

/// [legacy] as S007 left it after its migration: envelope version 2 with a
/// MAC over the very slots the older app wrapped (both unbound).
String s007Migrated(String legacy) {
  final key = dataKeyOf(legacy, pass, 'passphrase');
  final h = EnvelopeHeader.parse(firstLine(legacy)).sealedWith(key);
  return '${h.encode()}\n${afterFirstLine(legacy)}';
}

/// [text] with its recovery slot removed (MAC, if any, as it is).
String withoutRecovery(String text) => edited(text, (h) {
  h['keys'] = [
    for (final k in keysOf(h))
      if (k['kind'] != 'recovery') k,
  ];
});

/// [text] in envelope version 2 without its `mac` field.
String v2WithoutMac(String text) => edited(text, (h) => h.remove('mac'));

/// Counts key derivations.
class Counting {
  int calls = 0;
  Future<Uint8List> derive(String secret, KdfParams params) async {
    calls++;
    return deriveKey(secret, params);
  }
}

/// Every line 1 an attacker who can write the file makes from [migrated]
/// without a secret: the MAC dropped (version 1, or version 2 without it),
/// with or without the recovery slot, and the recovery slot removed under
/// the MAC.
Map<String, String> strippings(String migrated) => {
  'MAC dropped (version 1)': withoutMac(migrated),
  'MAC dropped, version 2': v2WithoutMac(migrated),
  'MAC dropped, recovery slot removed': withoutRecovery(withoutMac(migrated)),
  'recovery slot removed under the MAC': withoutRecovery(migrated),
};

/// Replaces line 1 by failing [before] or [after] it was changed (a crash
/// standing in, in memory).
class _CrashingLine1 extends MemoryLogSink {
  _CrashingLine1({required this.afterChange});

  final bool afterChange;
  int crashes = 0;

  @override
  Future<void> replaceFirstLine(String line) async {
    if (crashes == 0) {
      crashes++;
      if (afterChange) await super.replaceFirstLine(line);
      throw const FileSystemException('power lost (stand-in)');
    }
    await super.replaceFirstLine(line);
  }
}

void main() {
  group('S008: the first passphrase unlock rewraps the passphrase slot', () {
    for (final onFiles in [false, true]) {
      test('${onFiles ? 'real files' : 'memory'}: a version-1 vault: the '
          'passphrase slot becomes bound in the same write that adds the '
          'MAC (same key cost and salt, one key derivation in all); the '
          'recovery slot and every entry stay byte for byte', () async {
        final legacy = legacyOf(await storedVault());
        expect(boundOf(legacy, pass, 'passphrase'), isFalse);
        final LogSink raw;
        File? file;
        if (onFiles) {
          final dir = await Directory.systemTemp.createTemp('s008-');
          addTearDown(() => dir.delete(recursive: true));
          file = File('${dir.path}/vault.hhosvault')..writeAsStringSync(legacy);
          raw = FileLogSink(file);
        } else {
          raw = memoryWith(legacy);
        }
        final counting = Counting();
        final o = await EncryptedVault(
          raw: raw,
          location: 'test',
          newKdf: cheap,
          derive: counting.derive,
        ).unlock(pass);
        expect(o.report.warnings, isEmpty);
        o.sink.close();
        expect(counting.calls, 1, reason: 'the unlock key is reused');
        final after = (await raw.read())!;
        expect(afterFirstLine(after), afterFirstLine(legacy));
        final h0 = headOf(legacy), h1 = headOf(after);
        expect(h1['envelope_version'], 2);
        expect(h1['mac'], isA<String>());
        final k0 = keysOf(h0), k1 = keysOf(h1);
        expect([for (final k in k1) k['kind']], ['passphrase', 'recovery']);
        expect(jsonEncode(k1[0]['kdf']), jsonEncode(k0[0]['kdf']));
        expect(k1[0]['nonce'], isNot(k0[0]['nonce']));
        expect(jsonEncode(k1[1]), jsonEncode(k0[1]));
        expect(boundOf(after, pass, 'passphrase'), isTrue);
        expect(boundOf(after, recoveryKey, 'recovery'), isFalse);
        if (file != null) expect(tempsOf(file), isEmpty);
        // Opens again with the passphrase, without writing again.
        (await vaultOn(raw).unlock(pass)).sink.close();
        expect((await raw.read())!, after);
      });
    }

    test('a vault S007 gave the MAC with its older slots: written again '
        'once, the passphrase slot bound under a new MAC', () async {
      final migrated = s007Migrated(legacyOf(await storedVault()));
      expect(boundOf(migrated, pass, 'passphrase'), isFalse);
      final raw = memoryWith(migrated);
      (await vaultOn(raw).unlock(pass)).sink.close();
      final after = raw.text!;
      expect(headOf(after)['mac'], isNot(headOf(migrated)['mac']));
      expect(boundOf(after, pass, 'passphrase'), isTrue);
      expect(
        jsonEncode(keysOf(headOf(after))[1]),
        jsonEncode(keysOf(headOf(migrated))[1]),
      );
      expect(afterFirstLine(after), afterFirstLine(migrated));
      (await vaultOn(raw).unlock(pass)).sink.close();
      expect(raw.text, after, reason: 'written once');
    });

    test(
      'a vault of this app (both slots bound): unlock writes nothing',
      () async {
        final text = await storedVault();
        final raw = memoryWith(text);
        (await vaultOn(raw).unlock(pass)).sink.close();
        expect(raw.text, text);
      },
    );
  });

  group('S008: after the migration a stripped line 1 is refused in a fresh '
      'session (KEY_SLOTS_CHANGED), nothing written', () {
    for (final from in ['version 1', 'S007 migration']) {
      test('from a $from vault', () async {
        final legacy = legacyOf(await storedVault());
        final raw = memoryWith(
          from == 'version 1' ? legacy : s007Migrated(legacy),
        );
        (await vaultOn(raw).unlock(pass)).sink.close();
        final migrated = raw.text!;
        for (final c in strippings(migrated).entries) {
          await expectUnlockRefused(c.value, pass);
          expect(c.value, isNot(migrated), reason: c.key);
        }
        // The vault as migrated still opens.
        (await vaultOn(memoryWith(migrated)).unlock(pass)).sink.close();
      });
    }

    test('passphrase opener: the recovery slot cannot be rewrapped (the '
        'unlock has no recovery key). A recovery on the stripped line 1 '
        'still sets a new passphrase and leaves exactly the new passphrase '
        'slot and the recovery slot, both bound, under a MAC', () async {
      final raw = memoryWith(legacyOf(await storedVault()));
      (await vaultOn(raw).unlock(pass)).sink.close();
      raw.text = withoutMac(raw.text!);
      final o = await vaultOn(raw)
          .recover(recoveryKey: recoveryKey, newPassphrase: next);
      o.sink.close();
      final after = raw.text!;
      expect(headOf(after)['envelope_version'], 2);
      expect(
        [for (final k in keysOf(headOf(after))) k['kind']],
        ['passphrase', 'recovery'],
      );
      expect(boundOf(after, next, 'passphrase'), isTrue);
      expect(boundOf(after, recoveryKey, 'recovery'), isTrue);
      await expectUnlockRefused(withoutMac(after), next);
      await expectRecoveryRefused(withoutMac(after));
    });
  });

  group('S008: a recovery rewraps the recovery slot', () {
    for (final from in ['version 1', 'S007 migration']) {
      test('from a $from vault: both slots bound afterwards; a stripped '
          'line 1 refuses the passphrase and the recovery key', () async {
        final legacy = legacyOf(await storedVault());
        final start = from == 'version 1' ? legacy : s007Migrated(legacy);
        final raw = memoryWith(start);
        final counting = Counting();
        final o = await EncryptedVault(
          raw: raw,
          location: 'test',
          newKdf: cheap,
          derive: counting.derive,
        ).recover(recoveryKey: recoveryKey, newPassphrase: next);
        o.sink.close();
        expect(counting.calls, 2, reason: 'recovery key, new passphrase');
        final after = raw.text!;
        final r0 = keysOf(headOf(start))[1], r1 = keysOf(headOf(after))[1];
        expect(jsonEncode(r1['kdf']), jsonEncode(r0['kdf']));
        expect(r1['wrapped'], isNot(r0['wrapped']));
        expect(boundOf(after, recoveryKey, 'recovery'), isTrue);
        expect(boundOf(after, next, 'passphrase'), isTrue);
        expect(afterFirstLine(after), afterFirstLine(start));
        await expectUnlockRefused(withoutMac(after), next);
        await expectRecoveryRefused(withoutMac(after));
        (await vaultOn(raw).unlock(next)).sink.close();
        expect(raw.text, after, reason: 'nothing more to bind');
      });
    }

    test('a recovery that rebuilds a changed version-1 list writes the '
        'recovery slot bound too', () async {
      final noPass = edited(legacyOf(await storedVault()), (h) {
        h['keys'] = [
          for (final k in keysOf(h))
            if (k['kind'] != 'passphrase') k,
        ];
      });
      final raw = memoryWith(noPass);
      final o = await vaultOn(raw).recover(
        recoveryKey: recoveryKey,
        newPassphrase: next,
        rebuildKeySlots: true,
      );
      o.sink.close();
      expect(boundOf(raw.text!, recoveryKey, 'recovery'), isTrue);
      expect(boundOf(raw.text!, next, 'passphrase'), isTrue);
    });
  });

  group('S008 (S007 review F-2): the way on the refusal names helps', () {
    test('a version-1 list without its recovery slot: the passphrase change '
        'is refused, "Rotate the key" works (new recovery key, both slots '
        'bound under a MAC), and then the passphrase can be changed', () async {
      final noRecovery = withoutRecovery(legacyOf(await storedVault()));
      final raw = memoryWith(noRecovery);
      final o = await vaultOn(raw).unlock(pass);
      await expectLater(
        o.changePassphrase!(current: pass, next: next),
        throwsA(
          isA<StorageWriteRefused>().having(
            (e) => e.code,
            'code',
            'KEY_SLOTS_CHANGED',
          ),
        ),
      );
      expect(raw.text, noRecovery);
      const fresh = 'QRST-UVWX-YZ23-4567-ABCD-EFGH-IJKL-MNOP';
      await o.rotateKey!.rotate(current: pass, recoveryKey: fresh);
      expect(boundOf(raw.text!, pass, 'passphrase'), isTrue);
      expect(boundOf(raw.text!, fresh, 'recovery'), isTrue);
      await o.changePassphrase!(current: pass, next: next);
      o.sink.close();
      (await vaultOn(raw).unlock(next)).sink.close();
      final r = await vaultOn(
        raw,
      ).recover(recoveryKey: fresh, newPassphrase: 'a third long passphrase');
      r.sink.close();
    });
  });

  group('S008: the S007 guards still hold', () {
    test('line 1 changed after the unlock read it (another window): '
        'nothing written', () async {
      final migrated = s007Migrated(legacyOf(await storedVault()));
      final moved = edited(migrated, (h) {
        h['keys'] = keysOf(h).reversed.toList();
      });
      final raw = _MovesOnFirstLook(moved)..text = migrated;
      (await vaultOn(raw).unlock(pass)).sink.close();
      expect(raw.looked, isTrue);
      expect(raw.text, moved);
    });

    test(
      'a store that cannot replace line 1 on its own: nothing written',
      () async {
        final migrated = s007Migrated(legacyOf(await storedVault()));
        final raw = _NoLineReplace()..text = migrated;
        (await vaultOn(raw).unlock(pass)).sink.close();
        expect(raw.text, migrated);
      },
    );

    test(
      'a version-1 list without its recovery slot: opens, not written',
      () async {
        final noRecovery = withoutRecovery(legacyOf(await storedVault()));
        final raw = memoryWith(noRecovery);
        (await vaultOn(raw).unlock(pass)).sink.close();
        expect(raw.text, noRecovery);
      },
    );

    test('a slot wrapped again for another slot (other key cost or salt) is '
        'never put in its place', () async {
      final legacy = legacyOf(await storedVault());
      final h = EnvelopeHeader.parse(firstLine(legacy));
      final p = h.slot(KeyKind.passphrase)!;
      final other = KeySlot(
        kind: KeyKind.passphrase,
        kdf: cheap(),
        nonce: p.nonce,
        wrapped: p.wrapped,
      );
      expect(h.withRebound(other), isNull);
      final same = KeySlot(
        kind: KeyKind.passphrase,
        kdf: p.kdf,
        nonce: p.nonce,
        wrapped: Uint8List.fromList(p.wrapped.reversed.toList()),
      );
      final swapped = h.withRebound(same)!;
      expect(swapped.slot(KeyKind.passphrase)!.wrapped, same.wrapped);
      expect(
        jsonEncode(swapped.slot(KeyKind.recovery)!.toJson()),
        jsonEncode(h.slot(KeyKind.recovery)!.toJson()),
      );
    });
  });

  group('S008: a crash at each step of the migration write', () {
    for (final afterChange in [false, true]) {
      test('memory, ${afterChange ? 'after' : 'before'} line 1 changed: '
          'the vault opens with the passphrase (as it was or migrated), and '
          'the next unlock leaves it migrated', () async {
        final legacy = legacyOf(await storedVault());
        final raw = _CrashingLine1(afterChange: afterChange)..text = legacy;
        final o = await vaultOn(raw).unlock(pass);
        expect(o.report.warnings, isEmpty, reason: 'opened all the same');
        expect(raw.crashes, 1);
        // The session goes on: a save after the crash lands and opens.
        final svc = HeartbeatService(o.repository);
        final me = (await svc.ensureSelfProfile()).id;
        await svc.recordWeightKg(profileId: me, input: '70,1');
        o.sink.close();
        expect(headOf(raw.text!)['envelope_version'], afterChange ? 2 : 1);
        final again = await vaultOn(raw).unlock(pass);
        expect(again.report.warnings, isEmpty);
        again.sink.close();
        expect(boundOf(raw.text!, pass, 'passphrase'), isTrue);
        expect(afterFirstLine(raw.text!), startsWith(afterFirstLine(legacy)));
        expect(raw.text!.length, greaterThan(legacy.length), reason: 'saved');
      });
    }

    for (final step in ['before the rename', 'right after the rename']) {
      test('real files, $step: opens with the passphrase; the next unlock '
          'leaves it migrated and no temporary file behind', () async {
        final dir = await Directory.systemTemp.createTemp('s008-crash-');
        addTearDown(() => dir.delete(recursive: true));
        final file = File('${dir.path}/vault.hhosvault');
        final legacy = legacyOf(await storedVault());
        file.writeAsStringSync(legacy);
        final crashing = EncryptedVault(
          raw: FileLogSink(
            file,
            rename: (tmp, to) async {
              if (step != 'before the rename') await tmp.rename(to);
              throw const FileSystemException('power lost (stand-in)');
            },
          ),
          location: file.path,
          newKdf: cheap,
        );
        final o = await crashing.unlock(pass);
        expect(o.report.warnings, isEmpty);
        o.sink.close();
        final mid = file.readAsStringSync();
        if (step == 'before the rename') {
          expect(mid, legacy, reason: 'old line 1 in place');
        } else {
          expect(boundOf(mid, pass, 'passphrase'), isTrue);
        }
        final again = await vaultOn(FileLogSink(file)).unlock(pass);
        expect(again.report.warnings, isEmpty);
        again.sink.close();
        expect(tempsOf(file), isEmpty);
        final end = file.readAsStringSync();
        expect(headOf(end)['envelope_version'], 2);
        expect(boundOf(end, pass, 'passphrase'), isTrue);
        expect(afterFirstLine(end), afterFirstLine(legacy));
        await expectUnlockRefused(withoutMac(end), pass);
      });
    }

    test('right after the rename, the session that saw the write fail '
        'saves on: the file it reads again proves its list', () async {
      final dir = await Directory.systemTemp.createTemp('s008-crash3-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/vault.hhosvault');
      file.writeAsStringSync(legacyOf(await storedVault()));
      final o = await EncryptedVault(
        raw: FileLogSink(
          file,
          rename: (tmp, to) async {
            await tmp.rename(to);
            throw const FileSystemException('reported wrongly (stand-in)');
          },
        ),
        location: file.path,
        newKdf: cheap,
      ).unlock(pass);
      final before = file.lengthSync();
      await o.sink.appendLine('{"synthetic":"line"}');
      expect(file.lengthSync(), greaterThan(before));
      o.sink.close();
      final after = file.readAsStringSync();
      expect(boundOf(after, pass, 'passphrase'), isTrue);
      final again = await vaultOn(FileLogSink(file)).unlock(pass);
      again.sink.close();
      expect(file.readAsStringSync(), after, reason: 'nothing more to bind');
    });
  });

  group('S008: backups', () {
    late Directory tmp;
    late File file;
    setUp(() {
      tmp = Directory.systemTemp.createTempSync('s008-backup-');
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

    for (final from in ['version 1', 'S007 migration']) {
      test('a backup of a $from vault still restores byte for byte; the '
          'restored vault opens and its passphrase slot is bound', () async {
        final (o, _) = await vaultWithRecord(vault());
        final both = await o.sink.readBoth();
        o.sink.close();
        final legacy = legacyOf(both.raw);
        final old = from == 'version 1' ? legacy : s007Migrated(legacy);
        final bundle = createEncryptedBackupBundle(
          envelopeText: old,
          innerLogText: both.opened.inner,
          appVersion: 't',
          sourceRevision: 't',
          createdAt: DateTime.utc(2026, 12, 9),
        );
        file.deleteSync();
        final fresh = await vault().create(
          passphrase: 'another long passphrase',
          recoveryKey: recoveryKey,
        );
        final staged = await unlockStagedRestore(
          stageRestore(bundle),
          pass,
          kind: KeyKind.passphrase,
        );
        await fresh.files!.restore(staged, now: DateTime.utc(2026, 12, 9));
        fresh.sink.close();
        expect(file.readAsStringSync(), old, reason: 'restored as it was');
        final opened = await vault().unlock(pass);
        expect(opened.report.warnings, isEmpty);
        opened.sink.close();
        final end = file.readAsStringSync();
        expect(boundOf(end, pass, 'passphrase'), isTrue);
        await expectUnlockRefused(withoutMac(end), pass);
      });
    }
  });
}

/// Line 1 changes to [moved] the first time it is looked at on its own (the
/// migration's check after the unlock).
class _MovesOnFirstLook extends MemoryLogSink {
  _MovesOnFirstLook(this.moved);

  final String moved;
  bool looked = false;

  @override
  Future<String?> firstLine() async {
    if (!looked) {
      looked = true;
      text = moved;
    }
    return super.firstLine();
  }
}

/// A store that can only append and create (no line-1 replacement).
class _NoLineReplace implements LogSink {
  String? text;

  @override
  Future<String?> read() async => text;

  @override
  Future<void> create(String header) async => text = '$header\n';

  @override
  Future<void> appendLine(String line) async => text = '${text ?? ''}$line\n';
}
