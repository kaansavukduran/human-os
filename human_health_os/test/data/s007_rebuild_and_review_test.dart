// S007: the published answers of the MAC primitives; a recovery that
// rebuilds a changed slot list only with the person's say (G-39, D-064);
// and the S006 review items: a preference save that hangs refuses a
// rotation instead of stopping the session's saving (F-2), and leftover
// preference files go in the background once the vault opens (F-4).
// Synthetic data only; cheap Argon2id parameters.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/application/heartbeat_service.dart';
import 'package:human_health_os/src/data/crypto/vault_crypto.dart';
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/data/local/sealed_preferences.dart';
import 'package:human_health_os/src/data/local/vault_envelope.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';

import 'encrypted_vault_test.dart' show cheap, cryptoFailure, envelopeError;
import 's001_change_passphrase_test.dart'
    show next, recoveryKey, vaultOn, vaultWithRecord;
import 's006_rotation_followups_test.dart' show fileVault;
import 's007_key_slot_set_test.dart'
    show edited, headOf, keysOf, legacyOf, memoryWith, pass, storedVault;

String hex(List<int> b) =>
    b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

/// A vault whose passphrase was changed, with the slot of the first
/// passphrase put back into the current list (the G-39 attack).
Future<String> replayedVault() async {
  final raw = MemoryLogSink();
  final (o, _) = await vaultWithRecord(vaultOn(raw));
  final before = raw.text!;
  await o.changePassphrase!(current: pass, next: next);
  o.sink.close();
  final older = keysOf(headOf(before))
      .firstWhere((k) => k['kind'] == 'passphrase');
  return edited(raw.text!, (h) {
    h['keys'] = [
      for (final k in keysOf(h))
        if (k['kind'] == 'passphrase') older else k,
    ];
  });
}

/// A preference store whose writes hang until [release] completes.
class HangingWrites {
  final release = Completer<void>();
  var writes = 0;
  String? stored;

  SealedAppearanceStore storeFor(EncryptedLogSink sink) =>
      SealedAppearanceStore(
        sink: sink,
        read: () async => stored,
        write: (text) async {
          writes++;
          await release.future;
          stored = text;
        },
      );
}

void main() {
  group('S007: MAC primitives give the published answers', () {
    test('HKDF-SHA-256, RFC 5869 A.3 (no salt, no info)', () {
      final okm = hkdfSha256(
        Uint8List.fromList(List.filled(22, 0x0b)),
        Uint8List(0),
        length: 42,
      );
      expect(
        hex(okm),
        '8da4e775a563c18f715f802a063c5a31b8a11f5c5ee1879ec3454e5f3c738d2d'
        '9d201395faa4b61a96c8',
      );
    });

    test('HMAC-SHA-256, RFC 4231 test case 2', () {
      expect(
        hex(
          hmacSha256(
            Uint8List.fromList(utf8.encode('Jefe')),
            Uint8List.fromList(utf8.encode('what do ya want for nothing?')),
          ),
        ),
        '5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843',
      );
    });
  });

  group('S007: recovery rebuilds a changed slot list only when asked', () {
    test(
      'an older passphrase slot put back: refused first; rebuilt with '
      'the person\'s say, only the new passphrase and the recovery key '
      'open it, the MAC proves the new list, entries byte for byte',
      () async {
        final replayed = await replayedVault();
        final raw = memoryWith(replayed);
        await expectLater(
          vaultOn(raw).recover(
            recoveryKey: recoveryKey,
            newPassphrase: 'third passphrase!',
          ),
          envelopeError('KEY_SLOTS_CHANGED'),
        );
        expect(raw.text, replayed, reason: 'nothing written before the say');
        final o = await vaultOn(raw).recover(
          recoveryKey: recoveryKey,
          newPassphrase: 'third passphrase!',
          rebuildKeySlots: true,
        );
        expect(o.report.warnings, isEmpty);
        o.sink.close();
        final after = raw.text!;
        expect(
          after.substring(after.indexOf('\n')),
          replayed.substring(replayed.indexOf('\n')),
          reason: 'entries untouched',
        );
        final keys = keysOf(headOf(after));
        expect(keys.map((k) => k['kind']), ['passphrase', 'recovery']);
        expect(
          jsonEncode(keys.last),
          jsonEncode(
            keysOf(headOf(replayed)).firstWhere((k) => k['kind'] == 'recovery'),
          ),
          reason: 'the recovery slot that opened it is kept as it was',
        );
        for (final old in [pass, next]) {
          await expectLater(
            vaultOn(raw).unlock(old),
            cryptoFailure('NOT_AUTHENTIC'),
          );
        }
        (await vaultOn(raw).unlock('third passphrase!')).sink.close();
        (await vaultOn(raw).recover(
          recoveryKey: recoveryKey,
          newPassphrase: 'fourth one, long',
        )).sink.close();
      },
    );

    test(
      'a wrong recovery key never reaches the question; nothing written',
      () async {
        final replayed = await replayedVault();
        final raw = memoryWith(replayed);
        await expectLater(
          vaultOn(raw).recover(
            recoveryKey: 'ZZZZ-ZZZZ-ZZZZ-ZZZZ-ZZZZ-ZZZZ-ZZZZ-ZZZZ',
            newPassphrase: 'third passphrase!',
            rebuildKeySlots: true,
          ),
          cryptoFailure('NOT_AUTHENTIC'),
        );
        expect(raw.text, replayed);
      },
    );

    test(
      'a vault from before S007 without its passphrase slot: rebuilt '
      'with the person\'s say, it gets a passphrase slot and the MAC',
      () async {
        final noPass = edited(legacyOf(await storedVault()), (h) {
          h['keys'] = [
            for (final k in keysOf(h))
              if (k['kind'] != 'passphrase') k,
          ];
        });
        final raw = memoryWith(noPass);
        (await vaultOn(raw).recover(
          recoveryKey: recoveryKey,
          newPassphrase: next,
          rebuildKeySlots: true,
        )).sink.close();
        expect(headOf(raw.text!)['envelope_version'], 2);
        expect((await vaultOn(raw).unlock(next)).report.warnings, isEmpty);
      },
    );

    test('a proven list is not rebuilt: a recovery keeps the slots as they '
        'are apart from the passphrase slot', () async {
      final raw = memoryWith(await storedVault());
      final before = keysOf(headOf(raw.text!));
      (await vaultOn(raw).recover(
        recoveryKey: recoveryKey,
        newPassphrase: next,
        rebuildKeySlots: true,
      )).sink.close();
      final after = keysOf(headOf(raw.text!));
      expect(jsonEncode(after.last), jsonEncode(before.last));
      expect(jsonEncode(after.first), isNot(jsonEncode(before.first)));
    });
  });

  group('S007 (S006 review F-2): a preference save that hangs', () {
    test('refuses the rotation after a bounded wait, writes nothing, and '
        'the session keeps saving; the rotation never runs later', () async {
      final raw = MemoryLogSink();
      final hanging = HangingWrites();
      final vault = EncryptedVault(
        raw: raw,
        location: 'test',
        newKdf: cheap,
        preferencesFor: hanging.storeFor,
      );
      final (o, me) = await vaultWithRecord(vault);
      final prefs = o.preferences!;
      unawaited(
        prefs.save(const AppearanceSettings(language: LanguageChoice.tr)),
      );
      await Future<void>.delayed(Duration.zero);
      expect(hanging.writes, 1, reason: 'the save hangs on the disk');
      final before = raw.text;
      // The vault's own rotation, over a queue that gives up after 1 s.
      final shortQueue = LogRepository(
        sink: o.sink,
        durability: StorageDurability.memoryOnly,
        location: 'test',
        encrypted: true,
        slowAfter: const Duration(milliseconds: 200),
        giveUpAfter: const Duration(seconds: 1),
      );
      expect(
        preferencesWaitBefore(shortQueue),
        const Duration(milliseconds: 500),
      );
      expect(
        preferencesWaitBefore(o.repository),
        preferencesWaitBeforeRotation,
      );
      final watch = Stopwatch()..start();
      await expectLater(
        vault
            .rotateKeyOf(shortQueue, o.sink, prefs)
            .rotate(current: pass, recoveryKey: newRecoveryKeyText),
        throwsA(
          isA<KeyRotationRefused>().having(
            (e) => e.code,
            'code',
            'PREFERENCES_NOT_RESPONDING',
          ),
        ),
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 1)));
      expect(raw.text, before, reason: 'nothing written');
      expect(shortQueue.stalled, isFalse, reason: 'saving did not stop');
      await HeartbeatService(o.repository)
          .recordWeightKg(profileId: me, input: '70');
      final saved = raw.text;
      // The hung save ends; the refused rotation must not run then.
      hanging.release.complete();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(raw.text, saved);
      (await vaultOn(raw).unlock(pass)).sink.close();
    });
  });

  group('S007 (S006 review F-4): preference leftovers', () {
    test('go once the vault opens, without any read of the store; other '
        'files stay', () async {
      final dir = await Directory.systemTemp.createTemp('s007-f4-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/vault.hhosvault');
      final vault = fileVault(file);
      final (o, _) = await vaultWithRecord(vault);
      o.sink.close();
      final leftover = File('${file.path}.prefs.0123456789abcdef.tmp')
        ..writeAsStringSync('{"format":"sealed leftover"}');
      final other = File('${dir.path}/notes.prefs.tmp')
        ..writeAsStringSync('not ours');
      final again = await vault.unlock(pass);
      // Nobody reads the store; the clean-up started by the open ends.
      for (var i = 0; i < 100 && leftover.existsSync(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(leftover.existsSync(), isFalse);
      expect(other.existsSync(), isTrue);
      again.sink.close();
    });
  });
}

const newRecoveryKeyText = 'QRST-UVWX-YZ23-4567-ABCD-EFGH-IJKL-MNOP';
