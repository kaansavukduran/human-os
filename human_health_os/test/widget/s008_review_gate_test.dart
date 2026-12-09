// S008 review (G-39, D-064): a line 1 whose passphrase slot was removed
// outside Human OS (the MAC stripped too) is a changed key list, not a
// damaged file. The passphrase unlock says so and offers the recovery key,
// which explains and rebuilds the list (as for any changed list), instead
// of "damaged or not a Human OS vault" with only "start a new vault".
// EN and TR. Synthetic data only.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f006_vault_gate_test.dart';

const newPass = 'yeni uzun parola 2026';

/// A vault whose passphrase slot and MAC were removed from line 1: only
/// the recovery slot is left (version 1).
Future<Disk> noPassphraseSlotVault(WidgetTester tester) async {
  final disk = Disk();
  await tester.runAsync(() async {
    final g = await gateOn(disk);
    final o = await g.vault.create(
      passphrase: pass,
      recoveryKey: newRecoveryKeyForTest,
    );
    o.sink.close();
  });
  final text = disk.raw.text!;
  final cut = text.indexOf('\n');
  final h = (jsonDecode(text.substring(0, cut)) as Map).cast<String, Object?>();
  h['keys'] = [
    for (final k in h['keys']! as List)
      if ((k as Map)['kind'] != 'passphrase') k,
  ];
  h['envelope_version'] = 1;
  h.remove('mac');
  disk.raw.text = '${jsonEncode(h)}${text.substring(cut)}';
  return disk;
}

void main() {
  for (final lang in AppLang.values) {
    final s = S(lang);
    final locale = Locale(lang.name);

    testWidgets('${lang.name}: no passphrase slot: the passphrase unlock '
        'says the key list was changed and offers the recovery key, which '
        'asks before it rebuilds the list', (tester) async {
      final disk = await noPassphraseSlotVault(tester);
      final tampered = disk.raw.text;
      await launch(tester, disk, locale: locale);

      await type(tester, 'gate-passphrase', pass);
      await tapKey(tester, 'gate-unlock');
      expect(
        find.byKey(const ValueKey('vault-gate-unreadable')),
        findsOneWidget,
      );
      expect(textOf(tester, 'gate-unreadable-body'), s.keySlotsChangedBody);
      expect(disk.raw.text, tampered);

      await tapKey(tester, 'gate-use-recovery');
      await type(tester, 'gate-recovery-input', newRecoveryKeyForTest);
      await type(tester, 'gate-passphrase', newPass);
      await type(tester, 'gate-passphrase-confirm', newPass);
      await tapKey(tester, 'gate-recover');
      expect(disk.raw.text, tampered, reason: 'asked first, nothing written');
      expect(textOf(tester, 'gate-rebuild-explain'), s.keySlotsRebuildExplain);
      await tapKey(tester, 'gate-rebuild-keys');
      expect(find.byKey(const ValueKey('screen-today')), findsOneWidget);
      final h = (jsonDecode(disk.raw.text!.split('\n').first) as Map);
      expect(h['envelope_version'], 2);
      expect(
        [for (final k in h['keys'] as List) k['kind']],
        ['passphrase', 'recovery'],
      );
    });
  }
}
