// S007 (G-39, D-064): what the person sees when line 1's key slots are not
// proven as a set. The passphrase does not open the vault; the gate says
// why and offers the recovery key; the recovery key opens the question,
// never the vault by itself: only "Rebuild the key list and open" writes,
// and afterwards the new passphrase opens it. EN and TR; the explanation is
// a live region in the page's ordinary colours. Synthetic data only.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f006_vault_gate_test.dart';

const newPass = 'yeni uzun parola 2026';

/// A vault whose two key slots were swapped on line 1: a changed list the
/// recovery key still opens.
Future<Disk> changedListVault(WidgetTester tester) async {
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
  h['keys'] = (h['keys']! as List).reversed.toList();
  disk.raw.text = '${jsonEncode(h)}${text.substring(cut)}';
  return disk;
}

void main() {
  for (final lang in AppLang.values) {
    final s = S(lang);
    final locale = Locale(lang.name);

    testWidgets('${lang.name}: the passphrase is refused with the reason and '
        'the way on; the recovery key asks before it rebuilds the list; '
        'nothing is written until then', (tester) async {
      final disk = await changedListVault(tester);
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
      expect(find.byKey(const ValueKey('vault-gate-recover')), findsOneWidget);
      await type(tester, 'gate-recovery-input', newRecoveryKeyForTest);
      await type(tester, 'gate-passphrase', newPass);
      await type(tester, 'gate-passphrase-confirm', newPass);
      await tapKey(tester, 'gate-recover');
      expect(disk.raw.text, tampered, reason: 'asked first, nothing written');
      expect(textOf(tester, 'gate-rebuild-explain'), s.keySlotsRebuildExplain);
      expect(find.byKey(const ValueKey('gate-recover')), findsNothing);
      expect(find.byKey(const ValueKey('gate-error')), findsNothing);
      // A live region in the ordinary text colour: nothing is wrong with
      // the records.
      expect(_liveAbove(tester, 'gate-rebuild-explain'), isTrue);
      final style = tester
          .widget<Text>(find.byKey(const ValueKey('gate-rebuild-explain')))
          .style;
      final ctx = tester.element(
        find.byKey(const ValueKey('gate-rebuild-explain')),
      );
      expect(style?.color, isNot(Theme.of(ctx).colorScheme.error));

      await tapKey(tester, 'gate-rebuild-keys');
      expect(find.byKey(const ValueKey('screen-today')), findsOneWidget);
      final h = (jsonDecode(disk.raw.text!.split('\n').first) as Map);
      expect(
        [for (final k in h['keys'] as List) k['kind']],
        ['passphrase', 'recovery'],
      );

      // Afterwards the new passphrase opens it at once.
      await launch(tester, disk, locale: locale);
      await type(tester, 'gate-passphrase', newPass);
      await tapKey(tester, 'gate-unlock');
      expect(find.byKey(const ValueKey('screen-today')), findsOneWidget);
    });

    testWidgets('${lang.name}: going back from the question forgets it', (
      tester,
    ) async {
      final disk = await changedListVault(tester);
      await launch(tester, disk, locale: locale);
      await tapKey(tester, 'gate-use-recovery');
      await type(tester, 'gate-recovery-input', newRecoveryKeyForTest);
      await type(tester, 'gate-passphrase', newPass);
      await type(tester, 'gate-passphrase-confirm', newPass);
      await tapKey(tester, 'gate-recover');
      expect(find.byKey(const ValueKey('gate-rebuild-keys')), findsOneWidget);
      await tapKey(tester, 'gate-back');
      await tapKey(tester, 'gate-use-recovery');
      expect(find.byKey(const ValueKey('gate-rebuild-keys')), findsNothing);
      expect(find.byKey(const ValueKey('gate-recover')), findsOneWidget);
    });
  }
}

/// True when a [Semantics] widget above [key] is a live region.
bool _liveAbove(WidgetTester tester, String key) => find
    .ancestor(
      of: find.byKey(ValueKey(key)),
      matching: find.byWidgetPredicate(
        (w) => w is Semantics && (w.properties.liveRegion ?? false),
      ),
    )
    .evaluate()
    .isNotEmpty;
