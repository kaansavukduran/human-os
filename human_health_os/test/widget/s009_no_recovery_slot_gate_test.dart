// S009 (S008 review F-4, D-064): a recovery on a vault whose line 1 holds
// no recovery slot (removed outside Human OS under the MAC, or a version-1
// list without one) is a key-slot state, not a damaged file. The gate says
// this copy has no recovery key and points to the passphrase; once the
// passphrase is refused for the key list too, it says honestly that this
// copy cannot be opened and names a backup. Nothing is written on any of
// these steps and no refusal is weakened. EN and TR. Synthetic data only.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import '../data/s007_key_slot_set_test.dart' show edited, keysOf, legacyOf;
import 'f006_vault_gate_test.dart';

const newPass = 'yeni uzun parola 2026';

/// A vault made through the data layer, as stored.
Future<String> made(WidgetTester tester) async {
  final disk = Disk();
  await tester.runAsync(() async {
    final g = await gateOn(disk);
    final o = await g.vault.create(
      passphrase: pass,
      recoveryKey: newRecoveryKeyForTest,
    );
    o.sink.close();
  });
  return disk.raw.text!;
}

String withoutRecoverySlot(String text) => edited(text, (h) {
  h['keys'] = [
    for (final k in keysOf(h))
      if (k['kind'] != 'recovery') k,
  ];
});

Future<void> tryRecovery(WidgetTester tester) async {
  await type(tester, 'gate-recovery-input', newRecoveryKeyForTest);
  await type(tester, 'gate-passphrase', newPass);
  await type(tester, 'gate-passphrase-confirm', newPass);
  await tapKey(tester, 'gate-recover');
}

Finder byKey(String k) => find.byKey(ValueKey(k));

void expectNotDamaged(WidgetTester tester, S s) {
  expect(byKey('gate-unreadable-body'), findsNothing);
  expect(find.textContaining(s.unreadableBody('NO_SUCH_KEY')), findsNothing);
}

void main() {
  for (final lang in AppLang.values) {
    final s = S(lang);
    final locale = Locale(lang.name);

    testWidgets('${lang.name}: recovery slot removed under the MAC: the '
        'recovery says this copy has no recovery key and points to the '
        'passphrase; the passphrase is refused for the key list, so the '
        'page says this copy cannot be opened and names a backup; nothing '
        'written', (tester) async {
      final tampered = withoutRecoverySlot(await made(tester));
      final disk = Disk()..raw.text = tampered;
      await launch(tester, disk, locale: locale);

      await tapKey(tester, 'gate-use-recovery');
      await tryRecovery(tester);
      expect(byKey('vault-gate-noRecoveryKey'), findsOneWidget);
      expect(textOf(tester, 'gate-no-recovery-body'), s.noRecoveryKeyBody);
      expect(find.text(s.noRecoveryKeyTitle), findsOneWidget);
      expectNotDamaged(tester, s);
      expect(byKey('gate-start-new'), findsNothing);
      // The typed recovery key and passphrases are dropped.
      expect(find.text(newRecoveryKeyForTest), findsNothing);
      expect(disk.raw.text, tampered);

      // Plain colours (a key-slot state, not an error), read out once.
      final body = tester.widget<Text>(byKey('gate-no-recovery-body'));
      expect(
        body.style?.color,
        isNot(
          Theme.of(tester.element(byKey('gate-no-recovery-body')))
              .colorScheme
              .error,
        ),
      );
      expect(
        find.ancestor(
          of: byKey('gate-no-recovery-body'),
          matching: find.byWidgetPredicate(
            (w) => w is Semantics && (w.properties.liveRegion ?? false),
          ),
        ),
        findsOneWidget,
      );

      await tapKey(tester, 'gate-unlock-instead');
      expect(byKey('vault-gate-unlock'), findsOneWidget);
      await type(tester, 'gate-passphrase', pass);
      await tapKey(tester, 'gate-unlock');
      expect(byKey('vault-gate-noRecoveryKey'), findsOneWidget);
      expect(textOf(tester, 'gate-no-recovery-body'), s.noKeyOpensBody);
      expect(find.text(s.noKeyOpensTitle), findsOneWidget);
      expectNotDamaged(tester, s);
      expect(byKey('gate-unlock-instead'), findsNothing);
      expect(byKey('gate-use-recovery'), findsNothing);
      expect(byKey('gate-start-new'), findsOneWidget);
      expect(byKey('gate-memory-only'), findsOneWidget);
      expect(disk.raw.text, tampered);

      // The new vault keeps this copy aside, as everywhere else.
      await tapKey(tester, 'gate-start-new');
      await tapKey(tester, 'confirm-start-new');
      expect(byKey('vault-gate-create'), findsOneWidget);
      expect(disk.keptAside, tampered);
    });

    testWidgets('${lang.name}: the passphrase refused first (changed key '
        'list), then the recovery finds no recovery slot: straight to "this '
        'copy cannot be opened"', (tester) async {
      final tampered = withoutRecoverySlot(await made(tester));
      final disk = Disk()..raw.text = tampered;
      await launch(tester, disk, locale: locale);

      await type(tester, 'gate-passphrase', pass);
      await tapKey(tester, 'gate-unlock');
      expect(textOf(tester, 'gate-unreadable-body'), s.keySlotsChangedBody);
      await tapKey(tester, 'gate-use-recovery');
      await tryRecovery(tester);
      expect(textOf(tester, 'gate-no-recovery-body'), s.noKeyOpensBody);
      expectNotDamaged(tester, s);
      expect(disk.raw.text, tampered);

      // Back to unlock: the passphrase is still refused (never weakened),
      // and the page stays honest.
      await tapKey(tester, 'gate-back');
      await type(tester, 'gate-passphrase', pass);
      await tapKey(tester, 'gate-unlock');
      expect(textOf(tester, 'gate-no-recovery-body'), s.noKeyOpensBody);
      expect(disk.raw.text, tampered);
    });

    testWidgets('${lang.name}: a version-1 list without a recovery slot: '
        'the recovery points to the passphrase; a wrong passphrase does not '
        'send back to the recovery key; the right one opens the vault', (
      tester,
    ) async {
      final tampered = withoutRecoverySlot(
        legacyOf(await made(tester), passphrase: pass),
      );
      final disk = Disk()..raw.text = tampered;
      await launch(tester, disk, locale: locale);

      await tapKey(tester, 'gate-use-recovery');
      await tryRecovery(tester);
      expect(textOf(tester, 'gate-no-recovery-body'), s.noRecoveryKeyBody);
      expect(disk.raw.text, tampered);

      await tapKey(tester, 'gate-unlock-instead');
      await type(tester, 'gate-passphrase', 'not the passphrase at all');
      await tapKey(tester, 'gate-unlock');
      expect(textOf(tester, 'gate-error'), s.wrongPassphraseNoRecovery);
      expect(disk.raw.text, tampered);

      await type(tester, 'gate-passphrase', pass);
      await tapKey(tester, 'gate-unlock');
      expect(byKey('screen-today'), findsOneWidget);
    });

    testWidgets('${lang.name}: a whole vault: a wrong recovery key is still '
        'just a wrong key, and a wrong passphrase still offers the recovery '
        'key', (tester) async {
      final text = await made(tester);
      final disk = Disk()..raw.text = text;
      await launch(tester, disk, locale: locale);
      await type(tester, 'gate-passphrase', 'not the passphrase at all');
      await tapKey(tester, 'gate-unlock');
      expect(textOf(tester, 'gate-error'), s.wrongPassphrase);
      await tapKey(tester, 'gate-use-recovery');
      await type(
        tester,
        'gate-recovery-input',
        'ZZZZ-ZZZZ-ZZZZ-ZZZZ-ZZZZ-ZZZZ-ZZZZ-ZZZZ',
      );
      await type(tester, 'gate-passphrase', newPass);
      await type(tester, 'gate-passphrase-confirm', newPass);
      await tapKey(tester, 'gate-recover');
      expect(textOf(tester, 'gate-error'), s.wrongRecoveryKey);
      expect(byKey('vault-gate-recover'), findsOneWidget);
      expect(disk.raw.text, text);
    });
  }
}
