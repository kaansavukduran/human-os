// U052 (S003 review L-4) through the app: Settings > Change passphrase on
// a device whose processor needs a long time for Argon2id while the disk
// is fine. While the key is derived the page says, in plain EN/TR words,
// "Preparing the new passphrase…"; nothing above the pages says the disk
// is slow, and saving never stops: after 43 s the change still completes.
// 320x640 at 1× and 2× text. The slow derivation is a future released by
// the test; cheap Argon2id; synthetic data only.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/app_services.dart';
import 'package:human_health_os/src/app/bootstrap.dart';
import 'package:human_health_os/src/core/capabilities.dart';
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/domain/ports/storage_status.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import '../data/s003_review_test.dart' show SlowDerive;
import 'f006_vault_gate_test.dart' show cheap, pass, prod;
import 's001_change_passphrase_test.dart'
    show fill, next, openChange, openSettings, recoveryKey, reveal;
import 's003_hanging_save_test.dart' show expectWhole;

Finder byKey(String key) => find.byKey(ValueKey(key));

void main() {
  const langs = [
    (LanguageChoice.en, AppLang.en),
    (LanguageChoice.tr, AppLang.tr),
  ];
  for (final (choice, lang) in langs) {
    final s = S(lang);
    for (final scale in [1.0, 2.0]) {
      testWidgets('${lang.name} 320x640 $scale×: a slow key derivation says '
          '"Preparing the new passphrase…", never that the disk is slow, '
          'and the change completes', (tester) async {
        final derive = SlowDerive();
        final opened = await tester.runAsync(() async {
          final vault = EncryptedVault(
            raw: MemoryLogSink(),
            location: 'test vault',
            newKdf: cheap,
            derive: derive.call,
          );
          return vault.create(passphrase: pass, recoveryKey: recoveryKey);
        });
        final AppServices services = (await tester.runAsync(
          () => servicesFor(
            prod,
            HostPlatform.linux,
            opened!.repository,
            reason: StorageReason.saving,
            report: opened.report,
            changePassphrase: opened.changePassphrase,
          ),
        ))!;
        await openSettings(
          tester,
          services,
          language: choice,
          textScale: scale,
        );
        await openChange(tester);
        await fill(tester, 'cp-current', pass);
        await fill(tester, 'cp-new', next);
        await fill(tester, 'cp-repeat', next);
        // The new wrapping key (the second derivation) takes long.
        derive.holdAt(2);
        final submit = await reveal(
          tester,
          'screen-change-passphrase',
          'cp-submit',
        );
        tester.widget<FilledButton>(submit).onPressed!();
        await tester.pump();
        await tester.pump();

        for (final wait in [2, 20, 40]) {
          await tester.pump(Duration(seconds: wait == 2 ? 3 : 20));
          expect(byKey('save-status-slow'), findsNothing, reason: '$wait s');
          expect(byKey('save-status-stopped'), findsNothing);
          expect(byKey('cp-error'), findsNothing);
          final working = await reveal(
            tester,
            'screen-change-passphrase',
            'cp-working',
          );
          expect(tester.widget<Text>(working).data, s.changePassPreparing);
          expectWhole(tester, working);
        }
        expect(find.textContaining(s.saveSlow), findsNothing);

        derive.gate.complete();
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await reveal(tester, 'screen-change-passphrase', 'cp-done-title');
        expect(byKey('cp-done-title'), findsOneWidget, reason: 'changed');
        expect(byKey('save-status-slow'), findsNothing);
        expect(byKey('save-status-stopped'), findsNothing);
        expect(opened!.repository.stalled, isFalse);
        expect(opened.repository.writable, isTrue);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
