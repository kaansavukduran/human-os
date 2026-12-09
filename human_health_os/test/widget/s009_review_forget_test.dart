// S009 review: what the gate learnt about line 1's key slots (no recovery
// slot, the passphrase refused for the key list) only chooses its words,
// and it is forgotten when the file is inspected afresh ("Try again"). A
// file put back whole in the meantime gets the ordinary texts again and
// opens as usual. Synthetic data only; cheap Argon2id; a lock in memory.
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f006_vault_gate_test.dart' show pass, tapKey, textOf, type;
import 's002_vault_in_use_test.dart' show FakeLock, byKey, existingVault, start;
import 's009_no_recovery_slot_gate_test.dart' show withoutRecoverySlot;

const recoveryKey = 'ABCD-EFGH-IJKL-MNOP-QRST-UVWX-YZ23-4567';
const newPass = 'yeni uzun parola 2026';

void main() {
  testWidgets('the slot findings are forgotten at "Try again": a file put '
      'back whole gets the ordinary wrong-passphrase text and opens', (
    tester,
  ) async {
    final s = S(AppLang.en);
    final raw = (await tester.runAsync(existingVault))!;
    final whole = raw.text!;
    final tampered = withoutRecoverySlot(whole);
    raw.text = tampered;
    final lock = FakeLock();
    await start(tester, raw, lock);

    // Recovery: no recovery slot; then the passphrase: refused for the
    // key list, so "this copy cannot be opened".
    await tapKey(tester, 'gate-use-recovery');
    await type(tester, 'gate-recovery-input', recoveryKey);
    await type(tester, 'gate-passphrase', newPass);
    await type(tester, 'gate-passphrase-confirm', newPass);
    await tapKey(tester, 'gate-recover');
    expect(textOf(tester, 'gate-no-recovery-body'), s.noRecoveryKeyBody);
    await tapKey(tester, 'gate-unlock-instead');
    await type(tester, 'gate-passphrase', pass);
    await tapKey(tester, 'gate-unlock');
    expect(textOf(tester, 'gate-no-recovery-body'), s.noKeyOpensBody);
    expect(raw.text, tampered);

    // Another window takes the vault and puts the whole file back.
    lock.other = true;
    await tapKey(tester, 'gate-back');
    await type(tester, 'gate-passphrase', pass);
    await tapKey(tester, 'gate-unlock');
    expect(byKey('vault-gate-inUse'), findsOneWidget);
    raw.text = whole;
    lock.other = false;
    await tapKey(tester, 'gate-try-again');
    expect(byKey('vault-gate-unlock'), findsOneWidget);

    // Forgotten: a wrong passphrase points to the recovery key again.
    await type(tester, 'gate-passphrase', 'not the passphrase at all');
    await tapKey(tester, 'gate-unlock');
    expect(textOf(tester, 'gate-error'), s.wrongPassphrase);
    await type(tester, 'gate-passphrase', pass);
    await tapKey(tester, 'gate-unlock');
    expect(byKey('screen-today'), findsOneWidget);
  });
}
