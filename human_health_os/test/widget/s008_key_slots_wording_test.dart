// S008 (S007 review F-2): wherever KEY_SLOTS_CHANGED is shown, the words
// say what helps there. At a passphrase change refused for a version-1 key
// list without its recovery slot, reopening helps nothing (it opens the
// same way again): the words name "Rotate the key", in the page's own text
// colour, as a live region, EN and TR, shown whole at 320x640 with 1× and
// 2× text. A save, a rotation and a backup refused in an open session send
// the person back through the gate, which offers the recovery key.
// Synthetic data only; cheap Argon2id.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/bootstrap.dart';
import 'package:human_health_os/src/core/capabilities.dart';
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/domain/ports/storage_status.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import '../data/s007_key_slot_set_test.dart'
    show edited, keysOf, legacyOf, storedVault;
import 'f006_vault_gate_test.dart' show cheap, pass, prod;
import 's001_change_passphrase_test.dart'
    show expectWhole, fill, next, openChange, openSettings, reveal, submit;

const _langs = [
  (LanguageChoice.en, AppLang.en),
  (LanguageChoice.tr, AppLang.tr),
];

void main() {
  for (final (language, lang) in _langs) {
    final s = S(lang);
    for (final scale in [1.0, 2.0]) {
      testWidgets('${lang.name} 320x640 ${scale}x: a passphrase change '
          'refused for a key list without its recovery slot names "Rotate '
          'the key", in plain colours; nothing written', (tester) async {
        final (raw, services) = (await tester.runAsync(() async {
          final noRecovery = edited(legacyOf(await storedVault()), (h) {
            h['keys'] = [
              for (final k in keysOf(h))
                if (k['kind'] != 'recovery') k,
            ];
          });
          final raw = MemoryLogSink()..text = noRecovery;
          final vault = EncryptedVault(raw: raw, location: 't', newKdf: cheap);
          final o = await vault.unlock(pass);
          final services = await servicesFor(
            prod,
            HostPlatform.linux,
            o.repository,
            reason: StorageReason.saving,
            report: o.report,
            changePassphrase: o.changePassphrase,
          );
          return (raw, services);
        }))!;
        final before = raw.text;
        await openSettings(
          tester,
          services,
          language: language,
          textScale: scale,
        );
        await openChange(tester);
        await fill(tester, 'cp-current', pass);
        await fill(tester, 'cp-new', next);
        await fill(tester, 'cp-repeat', next);
        await submit(tester);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();
        final shown = await reveal(
          tester,
          'screen-change-passphrase',
          'cp-error',
        );
        final text = tester.widget<Text>(shown);
        expect(text.data, s.changePassRefused('KEY_SLOTS_CHANGED'));
        expect(text.data, contains('"${s.rotateKeyTitle}"'));
        expect(text.data, contains('"${s.keySlotsUseRecovery}"'));
        final scheme = Theme.of(tester.element(shown)).colorScheme;
        expect(text.style?.color, isNot(scheme.error));
        final live = find.ancestor(
          of: shown,
          matching: find.byWidgetPredicate(
            (w) => w is Semantics && (w.properties.liveRegion ?? false),
          ),
        );
        expect(live, findsWidgets);
        expectWhole(tester, shown);
        expect(raw.text, before, reason: 'nothing written');
      });
    }

    test('${lang.name}: every in-session refusal says the way on; none ends '
        'at "close and open again" alone', () {
      final wayOn = s.keySlotsChangedWayOn;
      expect(wayOn, contains('"${s.keySlotsUseRecovery}"'));
      for (final shown in [
        s.inputError('KEY_SLOTS_CHANGED'),
        s.rotateKeyRefused('KEY_SLOTS_CHANGED'),
        s.dataFileFailed('KEY_SLOTS_CHANGED'),
      ]) {
        expect(shown, contains(wayOn));
      }
      // The passphrase change names what works first: rotating the key.
      final change = s.changePassRefused('KEY_SLOTS_CHANGED');
      expect(
        change.indexOf(s.rotateKeyTitle),
        lessThan(change.indexOf(s.keySlotsUseRecovery)),
      );
      expect(
        s.backupError('BACKUP_KEY_SLOTS_CHANGED'),
        contains(lang == AppLang.en ? 'Another backup' : 'başka bir yedeği'),
      );
      // The gate: why, and the recovery key as the way in.
      expect(s.unreadableBody('KEY_SLOTS_CHANGED'), s.keySlotsChangedBody);
      // Other codes keep their own words.
      expect(s.dataFileFailed('X'), isNot(contains(wayOn)));
      expect(s.changePassRefused('X'), isNot(contains(s.rotateKeyTitle)));
    });
  }
}
