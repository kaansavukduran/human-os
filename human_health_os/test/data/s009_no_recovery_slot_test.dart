// S009 (S008 review F-4, D-064): a line 1 without a recovery slot (removed
// outside Human OS under the MAC, or a version-1 list that never had one).
// The data layer refuses a recovery with `NO_SUCH_KEY` before any key is
// derived and writes nothing; a passphrase unlock still refuses a list the
// MAC no longer proves. The words the gate shows for it name a key-slot
// state, never damage. Synthetic data only; cheap Argon2id parameters.
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'encrypted_vault_test.dart' show envelopeError;
import 's001_change_passphrase_test.dart' show next, recoveryKey, vaultOn;
import 's007_key_slot_set_test.dart'
    show changed, edited, keysOf, legacyOf, memoryWith, pass, storedVault;

/// [text] with the recovery slot removed from line 1 (the MAC, if any,
/// kept as it was: it no longer proves the list).
String withoutRecoverySlot(String text) => edited(text, (h) {
  h['keys'] = [
    for (final k in keysOf(h))
      if (k['kind'] != 'recovery') k,
  ];
});

Future<void> expectRecoveryNoSuchKey(String text) async {
  for (final rebuild in [false, true]) {
    final raw = memoryWith(text);
    await expectLater(
      vaultOn(raw).recover(
        recoveryKey: recoveryKey,
        newPassphrase: next,
        rebuildKeySlots: rebuild,
      ),
      envelopeError('NO_SUCH_KEY'),
      reason: 'rebuild: $rebuild',
    );
    expect(raw.text, text, reason: 'nothing written (rebuild: $rebuild)');
  }
}

void main() {
  group('S009: no recovery slot on line 1', () {
    test('version 2, recovery slot removed under the MAC: recovery is '
        'refused as NO_SUCH_KEY (also when asked to rebuild), the '
        'passphrase as KEY_SLOTS_CHANGED; nothing is written', () async {
      final text = withoutRecoverySlot(await storedVault());
      expect(text, contains('"mac"'), reason: 'the MAC stays on line 1');
      await expectRecoveryNoSuchKey(text);
      final raw = memoryWith(text);
      await expectLater(vaultOn(raw).unlock(pass), envelopeError(changed));
      expect(raw.text, text);
    });

    test('version 1 without a recovery slot: recovery is refused as '
        'NO_SUCH_KEY with nothing written; the passphrase still opens it '
        '(no lockout), so the gate may point to it', () async {
      final text = withoutRecoverySlot(legacyOf(await storedVault()));
      await expectRecoveryNoSuchKey(text);
      final raw = memoryWith(text);
      final o = await vaultOn(raw).unlock(pass);
      o.sink.close();
      expect(raw.text, text);
    });

    test('no slot at all: both secrets are refused as NO_SUCH_KEY, nothing '
        'written', () async {
      final text = edited(await storedVault(), (h) => h['keys'] = <Object>[]);
      await expectRecoveryNoSuchKey(text);
      final raw = memoryWith(text);
      await expectLater(
        vaultOn(raw).unlock(pass),
        envelopeError('NO_SUCH_KEY'),
      );
      expect(raw.text, text);
    });
  });

  group('S009: the gate\'s words for it (EN and TR)', () {
    for (final lang in AppLang.values) {
      final s = S(lang);
      final damaged = lang == AppLang.en ? 'damaged' : 'hasarlı';
      final unchanged = lang == AppLang.en
          ? 'nothing was changed'
          : 'hiçbir şey değiştirilmedi';
      final backup = lang == AppLang.en ? 'backup' : 'yedek';
      final copy = lang == AppLang.en ? 'this copy' : 'bu kopya';

      test('${lang.name}: never "damaged"; say nothing was changed, '
          'speak of this copy and name a backup', () {
        for (final body in [s.noRecoveryKeyBody, s.noKeyOpensBody]) {
          expect(body.toLowerCase(), isNot(contains(damaged)));
          expect(body, contains(unchanged));
          expect(body.toLowerCase(), contains(copy));
          expect(body, contains(backup));
        }
        expect(s.noRecoveryKeyBody, isNot(s.noKeyOpensBody));
        expect(s.noKeyOpensBody, contains(s.yourData));
        expect(s.wrongPassphraseNoRecovery, contains(backup));
        expect(
          s.wrongPassphraseNoRecovery,
          isNot(contains(s.keySlotsUseRecovery.toLowerCase())),
        );
        // The way on is the passphrase, not the recovery key.
        expect(s.unlockWithPassphrase, isNot(s.keySlotsUseRecovery));
      });
    }
  });
}
