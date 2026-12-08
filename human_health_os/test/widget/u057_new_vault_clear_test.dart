// U057: "Start a new vault" leaves nothing of the old vault behind (U056
// left it NOT TESTED). The old vault is kept aside byte for byte, and the
// gate that starts the new one holds nothing from the attempts on the old
// one: no error line (and none read out again when the dialog closes, also
// after a cancel), no typed passphrase or recovery key in any field or in
// the semantics tree, the passphrase hidden again, and a new recovery key.
// Once the new vault is made, Today shows none of the old vault's records.
// EN and TR. What a screen reader is handed is modelled by `Ear`
// (`said_again.dart`); real screen readers were not run. Synthetic data
// only; cheap Argon2id.
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f006_vault_gate_test.dart'
    show Disk, createThroughGate, launch, saveWeight, tapKey, textOf;
import 'said_again.dart';

/// A recovery key of the right form that opens nothing (SYNTHETIC).
const _wrongKey = 'ABCD-EFGH-IJKL-MNOP-QRST-UVWX-YZ23-4567';

/// A wrong passphrase tried on the old vault (SYNTHETIC).
const _wrongPass = 'Yanlış parola denemesi 2026';

/// A new passphrase typed while trying to recover the old vault.
const _recoverPass = 'Kurtarma için yeni parola 99';

/// Every text in a field on screen.
List<String> fieldTexts(WidgetTester tester) => [
  for (final e in tester.widgetList<EditableText>(find.byType(EditableText)))
    e.controller.text,
];

/// Every label and value in the semantics tree.
List<String> semanticsTexts(WidgetTester tester) {
  final out = <String>[];
  bool visit(SemanticsNode n) {
    final d = n.getSemanticsData();
    out
      ..add(d.label)
      ..add(d.value)
      ..add(d.hint);
    n.visitChildren(visit);
    return true;
  }

  for (final view in tester.binding.renderViews) {
    final root = view.owner?.semanticsOwner?.rootSemanticsNode;
    if (root != null) visit(root);
  }
  return out;
}

/// Types [text] into the field [key] (scrolled into view first).
Future<void> typeIn(WidgetTester tester, String key, String text) async {
  final f = find.byKey(ValueKey(key));
  await tester.ensureVisible(f);
  await tester.enterText(f, text);
  await tester.pump();
}

/// 16 ms frames for [ms], the semantics checked after each.
Future<void> frames(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  for (final (locale, lang) in const [
    (Locale('en'), AppLang.en),
    (Locale('tr'), AppLang.tr),
  ]) {
    final s = S(lang);
    testWidgets('${lang.name}: "Start a new vault" keeps the old vault aside '
        'and leaves nothing of it on the gate or on Today; no old error is '
        'read again when its dialog closes', (tester) async {
      final semantics = tester.ensureSemantics();
      final disk = Disk();
      await launch(tester, disk, locale: locale);
      final oldKey = await createThroughGate(tester);
      await saveWeight(tester, '80');
      expect(find.byKey(const ValueKey('weight-latest')), findsOneWidget);
      final oldVault = disk.raw.text;
      expect(oldVault, isNotNull);

      // Back at the gate: a wrong passphrase, then a recovery key that
      // opens nothing, each answered on the error line.
      await launch(tester, disk, locale: locale);
      await typeIn(tester, 'gate-passphrase', _wrongPass);
      await tapKey(tester, 'gate-unlock');
      expect(textOf(tester, 'gate-error'), s.wrongPassphrase);
      await tapKey(tester, 'gate-use-recovery');
      await typeIn(tester, 'gate-recovery-input', _wrongKey);
      await typeIn(tester, 'gate-passphrase', _recoverPass);
      await typeIn(tester, 'gate-passphrase-confirm', _recoverPass);
      await tapKey(tester, 'gate-recover');
      expect(textOf(tester, 'gate-error'), s.wrongRecoveryKey);
      await tapKey(tester, 'gate-lost-both');

      // The disk refuses to set the vault aside once: an error on the line.
      disk.failSetAside = true;
      await tapKey(tester, 'gate-start-new');
      await tapKey(tester, 'confirm-start-new');
      final failed = textOf(tester, 'gate-error');
      expect(failed, startsWith(s.gateFailed('').split('\n').first));
      expect(disk.raw.text, oldVault, reason: 'nothing moved');
      disk.failSetAside = false;

      // Asked again and cancelled: the line went before the dialog, so
      // nothing stale is read when the dialog closes.
      final ear = Ear(tester);
      await tester.ensureVisible(find.byKey(const ValueKey('gate-start-new')));
      await tester.tap(find.byKey(const ValueKey('gate-start-new')));
      await frames(tester, 400);
      expect(find.byKey(const ValueKey('gate-error')), findsNothing);
      await tester.tap(find.text(s.cancel).last);
      await frames(tester, 600);
      expectNotSaid(ear.said(), failed, 'cancelled: the old error');
      expect(find.byKey(const ValueKey('gate-error')), findsNothing);

      // Confirmed: the old vault is kept aside byte for byte, and the
      // gate starts afresh.
      await tapKey(tester, 'gate-start-new');
      await tester.tap(find.byKey(const ValueKey('confirm-start-new')));
      await frames(tester, 600);
      await tester.pumpAndSettle();
      expect(disk.keptAside, oldVault, reason: 'kept byte for byte');
      expect(disk.raw.text, isNull, reason: 'no vault in its place yet');
      expect(find.byKey(const ValueKey('vault-gate-create')), findsOneWidget);
      expect(textOf(tester, 'gate-kept-at'), contains('test vault.locked'));
      expect(find.byKey(const ValueKey('gate-error')), findsNothing);
      for (final old in [failed, s.wrongPassphrase, s.wrongRecoveryKey]) {
        expectNotSaid(ear.said(), old, 'confirmed: an old error');
        expect(find.text(old), findsNothing, reason: 'on screen: $old');
      }
      expect(fieldTexts(tester), everyElement(isEmpty), reason: 'fields');
      final tree = semanticsTexts(tester).join('\n');
      for (final secret in [_wrongPass, _wrongKey, _recoverPass, oldKey]) {
        expect(tree, isNot(contains(secret)), reason: 'in the tree');
        expect(find.textContaining(secret), findsNothing, reason: secret);
      }
      // The passphrase is hidden again.
      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: find.byKey(const ValueKey('gate-passphrase')),
                matching: find.byType(EditableText),
              ),
            )
            .obscureText,
        isTrue,
      );

      // The new vault: a new recovery key, and nothing of the old one on
      // Today.
      final newKey = await createThroughGate(tester);
      expect(newKey, isNot(oldKey));
      expect(find.byKey(const ValueKey('screen-today')), findsOneWidget);
      expect(find.byKey(const ValueKey('weight-latest')), findsNothing);
      expect(find.textContaining('80'), findsNothing, reason: 'old weight');
      expect(disk.keptAside, oldVault, reason: 'still kept');
      await tester.pumpWidget(const SizedBox());
      semantics.dispose();
    });
  }
}
