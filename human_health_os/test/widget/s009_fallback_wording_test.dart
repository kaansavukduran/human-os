// S009 (U063 review wording note): every notice that says unsaved entries
// last for a while says it the same way, EN "until Human OS closes" and TR
// "Human OS kapanana kadar". True on desktop, phones and the web alike
// (closing the tab or window closes Human OS); the older "until the app
// closes" / "until the page closes" and "uygulama/sayfa kapanana kadar"
// are gone from every visible string.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/domain/ports/storage_status.dart';
import 'package:human_health_os/src/l10n/strings.dart';

const phrase = {
  AppLang.en: 'until Human OS closes',
  AppLang.tr: 'Human OS kapanana kadar',
};

void main() {
  for (final lang in AppLang.values) {
    final s = S(lang);
    final want = phrase[lang]!;

    test('${lang.name}: every memory-only notice uses the one phrasing', () {
      final notices = <String>[
        for (final (reason, detail) in <(StorageReason, String?)>[
          (StorageReason.profilePolicy, null),
          (StorageReason.sessionOnly, null),
          (StorageReason.sessionOnly, 'LOCKED_VAULT_KEPT'),
          (StorageReason.platformNotBuilt, null),
          (StorageReason.dataDirInvalid, 'HHOS_DATA_DIR'),
          (StorageReason.browserBlocked, null),
          (StorageReason.vaultUnreadable, 'VAULT_NEWER'),
          (StorageReason.vaultUnreadable, 'VAULT_READ_FAILED'),
        ])
          s.storageNotice(reason, detail: detail, profile: 'staging')!,
        s.settingsSessionOnly,
        s.settingsSaveFailed,
      ];
      for (final n in notices) {
        expect(n, contains(want), reason: n);
      }
    });
  }

  test('no visible string in lib/ keeps an older phrasing', () {
    final old = RegExp(
      r'until the (app|page) (closes|is closed)|(uygulama|sayfa) kapanana kadar',
    );
    final hits = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i].trimLeft();
        if (line.startsWith('//')) continue; // comments are not shown
        if (old.hasMatch(line)) hits.add('${f.path}:${i + 1}');
      }
    }
    expect(hits, isEmpty);
  });
}
