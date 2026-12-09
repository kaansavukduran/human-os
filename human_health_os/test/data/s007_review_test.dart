// S007 independent review (G-39, D-064): gaps the S007 tests left open.
// - The MAC's encoding is pinned by a known answer computed outside Dart
//   (HKDF-SHA-256 and HMAC-SHA-256 of Python's standard library), so a
//   field dropped from it (the vault id, a key-cost field, the slot count,
//   the length framing) or the data key used as the MAC key is caught.
// - An open session that saw the MAC refuses a line 1 without it at the
//   passphrase change and the rotation check, not only at a save.
// - A version-1 line 1 without the usual two slots is never sealed by a
//   passphrase change: the MAC would then vouch for a list someone else cut
//   down (the recovery slot removed), and the recovery key would stop
//   opening the vault without anyone being told.
// Synthetic data only; cheap Argon2id parameters.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/data/crypto/vault_crypto.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/data/local/vault_envelope.dart';

import 's001_change_passphrase_test.dart'
    show next, recoveryKey, refused, vaultOn, vaultWithRecord;
import 's007_key_slot_set_test.dart'
    show
        changed,
        edited,
        headOf,
        keysOf,
        legacyOf,
        memoryWith,
        pass,
        storedVault,
        withHead;

/// [text] with its line 1 put back in envelope version 1: the MAC dropped,
/// the slots as they are.
String withoutMac(String text) {
  final h = headOf(text)
    ..remove('mac')
    ..['envelope_version'] = 1;
  return withHead(text, h);
}

void main() {
  group('S007 review: the line-1 MAC', () {
    test('known answer: format, version, vault id, cipher, slot count and '
        'every slot field, each framed by its length, under HKDF-SHA-256 of '
        'the data key with its own label', () {
      KeySlot slot(
        KeyKind kind,
        int salt,
        int nonce,
        int wrapped,
        int m,
        int t,
        int p,
      ) => KeySlot(
        kind: kind,
        kdf: KdfParams(
          salt: Uint8List.fromList(List.filled(16, salt)),
          memoryKib: m,
          iterations: t,
          parallelism: p,
        ),
        nonce: Uint8List.fromList(List.filled(12, nonce)),
        wrapped: Uint8List.fromList(List.filled(48, wrapped)),
      );
      final h = EnvelopeHeader.sealed(
        vaultId: 'kat-vault',
        slots: [
          slot(KeyKind.passphrase, 0x11, 0x22, 0x33, 19456, 2, 1),
          slot(KeyKind.recovery, 0x44, 0x55, 0x66, 65536, 3, 4),
        ],
        dataKey: Uint8List.fromList(List.generate(32, (i) => i)),
      );
      expect(
        base64Encode(h.mac!),
        'OXoaVfnSA1AiNQUqMzbdeay+Buo+7D6X3WOTWBs4M/U=',
      );
    });
  });

  group('S007 review: no downgrade behind an open session', () {
    test('line 1 put back without the MAC (slots wrapped the old way): the '
        'passphrase change and the rotation check are refused, nothing '
        'written', () async {
      final raw = MemoryLogSink();
      final (o, _) = await vaultWithRecord(vaultOn(raw));
      final downgraded = legacyOf(raw.text!);
      raw.text = downgraded;
      await expectLater(
        o.changePassphrase!(current: pass, next: next),
        refused(changed),
      );
      await expectLater(o.rotateKey!.check(pass), refused(changed));
      expect(raw.text, downgraded, reason: 'nothing written');
    });
  });

  group('S007 review: writes that must check what is stored', () {
    test('the migration at unlock writes nothing when line 1 changed after '
        'the vault was read (another window): its line 1 stays', () async {
      final legacy = legacyOf(await storedVault());
      final moved = edited(legacy, (h) {
        h['keys'] = keysOf(h).reversed.toList();
      });
      final raw = _LineMovesOnFirstLook(moved)..text = legacy;
      final o = await vaultOn(raw).unlock(pass);
      o.sink.close();
      expect(raw.looked, isTrue, reason: 'the migration looked at line 1');
      expect(raw.text, moved, reason: 'not overwritten by the MAC write');
    });

    test('a rotation whose new file reads back with its slots in another '
        'order (both still open, the MAC no longer proves the list) is '
        'never put in place: ROTATION_NOT_VERIFIED', () async {
      final raw = _ReordersStagedSlots();
      final (o, _) = await vaultWithRecord(vaultOn(raw));
      final before = raw.text;
      await expectLater(
        o.rotateKey!.rotate(current: pass, recoveryKey: recoveryKey),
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
  });

  group('S007 review: a version-1 list without its recovery slot', () {
    test('opens with the passphrase (no lockout), but a passphrase change '
        'does not seal the cut-down list under a MAC', () async {
      final noRecovery = edited(legacyOf(await storedVault()), (h) {
        h['keys'] = [
          for (final k in keysOf(h))
            if (k['kind'] != 'recovery') k,
        ];
      });
      final raw = memoryWith(noRecovery);
      final o = await vaultOn(raw).unlock(pass);
      await expectLater(
        o.changePassphrase!(current: pass, next: next),
        refused(changed),
      );
      expect(raw.text, noRecovery, reason: 'nothing written');
      o.sink.close();
    });

    test('open remainder (D-064 limits): a vault that gained the MAC at '
        'unlock keeps its older slots, so in a new session its list with '
        'the MAC dropped and the recovery slot removed still opens with the '
        'passphrase; a passphrase change is refused, so the MAC never '
        'vouches for that list', () async {
      final raw = memoryWith(legacyOf(await storedVault()));
      (await vaultOn(raw).unlock(pass)).sink.close();
      expect(headOf(raw.text!)['envelope_version'], 2, reason: 'migrated');
      final stripped = edited(withoutMac(raw.text!), (h) {
        h['keys'] = [
          for (final k in keysOf(h))
            if (k['kind'] != 'recovery') k,
        ];
      });
      raw.text = stripped;
      final o = await vaultOn(raw).unlock(pass);
      await expectLater(
        o.changePassphrase!(current: pass, next: next),
        refused(changed),
      );
      expect(raw.text, stripped);
      o.sink.close();
      // The recovery key no longer has a slot there: the person is told
      // when it is used, and a rotation gives a new one.
      await expectLater(
        vaultOn(raw).recover(recoveryKey: recoveryKey, newPassphrase: next),
        throwsA(isA<VaultEnvelopeError>()),
      );
    });
  });
}

/// Line 1 is changed to [moved] (another window) the first time line 1 is
/// looked at on its own, which is the migration's check after the unlock.
class _LineMovesOnFirstLook extends MemoryLogSink {
  _LineMovesOnFirstLook(this.moved);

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

/// Hands the rotation's check its new file with the two slots of line 1 in
/// the other order (the MAC and everything else as written).
class _ReordersStagedSlots extends MemoryLogSink {
  @override
  Future<void> replaceVerified({
    required String expected,
    required String text,
    required Future<void> Function(String staged) verify,
    void Function()? onReplaced,
  }) => super.replaceVerified(
    expected: expected,
    text: text,
    verify: (staged) => verify(
      edited(staged, (h) {
        h['keys'] = keysOf(h).reversed.toList();
      }),
    ),
    onReplaced: onReplaced,
  );
}
