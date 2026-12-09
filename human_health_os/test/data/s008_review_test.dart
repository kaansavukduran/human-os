// S008 review (G-39, D-064): what is left after the rewrap at migration,
// pinned so a later change to it is seen, and the nonce rule of the rewrap.
// Synthetic data only; cheap Argon2id parameters.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/data/crypto/vault_crypto.dart';
import 'package:human_health_os/src/data/local/vault_envelope.dart';

import 's001_change_passphrase_test.dart' show firstLine, next, vaultOn;
import 's007_key_slot_set_test.dart'
    show
        edited,
        expectUnlockRefused,
        headOf,
        keysOf,
        legacyOf,
        memoryWith,
        pass,
        storedVault;
import 's007_review_test.dart' show withoutMac;

void main() {
  group('S008 review: the remainder is an older passphrase slot', () {
    test('after the migration, the MAC stripped and the passphrase slot of '
        'the line 1 from before it put back: that copy\'s passphrase opens '
        '(documented remainder, D-064 Limits); alone or beside the current '
        'recovery slot. With the slot as migrated it is refused', () async {
      final legacy = legacyOf(await storedVault());
      final raw = memoryWith(legacy);
      (await vaultOn(raw).unlock(pass)).sink.close();
      final migrated = raw.text!;
      final oldPass = keysOf(headOf(legacy))[0];
      expect(oldPass['kind'], 'passphrase');
      final mixed = edited(withoutMac(migrated), (h) {
        h['keys'] = [oldPass, keysOf(h)[1]];
      });
      final alone = edited(withoutMac(migrated), (h) {
        h['keys'] = [oldPass];
      });
      for (final t in [mixed, alone]) {
        final r = memoryWith(t);
        (await vaultOn(r).unlock(pass)).sink.close();
      }
      await expectUnlockRefused(withoutMac(migrated), pass);
    });

    test('a passphrase changed after the migration: the older slot still '
        'opens with the older passphrase once the MAC is stripped (the '
        'same as putting back the whole older line 1); the new passphrase '
        'does not open it', () async {
      final legacy = legacyOf(await storedVault());
      final raw = memoryWith(legacy);
      final o = await vaultOn(raw).unlock(pass);
      await o.changePassphrase!(current: pass, next: next);
      o.sink.close();
      final changed = raw.text!;
      final oldPass = keysOf(headOf(legacy))[0];
      final back = edited(withoutMac(changed), (h) {
        h['keys'] = [oldPass, keysOf(h)[1]];
      });
      (await vaultOn(memoryWith(back)).unlock(pass)).sink.close();
      await expectLater(
        vaultOn(memoryWith(back)).unlock(next),
        throwsA(isA<CryptoFailure>()),
      );
    });
  });

  test('S008 review: every rewrap draws a fresh nonce, never the stored '
      'one, and opens only with the version-2 associated data', () async {
    final legacy = legacyOf(await storedVault());
    final h = EnvelopeHeader.parse(firstLine(legacy));
    final slot = h.slot(KeyKind.passphrase)!;
    final seen = <String>{base64Encode(slot.nonce)};
    for (var i = 0; i < 3; i++) {
      final o = await slot.openSlot(
        pass,
        h.vaultId,
        (s, p) async => deriveKey(s, p),
        rebind: true,
      );
      expect(o.bound, isFalse);
      final r = o.rebound!;
      expect(seen.add(base64Encode(r.nonce)), isTrue, reason: 'fresh nonce');
      expect(jsonEncode(r.kdf.toJson()), jsonEncode(slot.kdf.toJson()));
      final again = await r.openSlot(
        pass,
        h.vaultId,
        (s, p) async => deriveKey(s, p),
        rebind: true,
      );
      expect(again.bound, isTrue);
      expect(again.rebound, isNull, reason: 'a bound slot is not rewrapped');
      expect(again.key, o.key);
    }
  });
}
