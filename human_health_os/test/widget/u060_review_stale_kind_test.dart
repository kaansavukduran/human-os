// U060 review: a backup's kind is kept per file (id, time, size) for the
// label only. A file replaced in place by one of the same size and time
// keeps its old label until it changes, but an encrypted build still reads
// the real file before copying it out: a plain one is refused whatever the
// row said. Guard, not a fix. Synthetic data only.
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f005_your_data_test.dart' show backupMadeElsewhere, message, tapKey;
import 'm002_save_copy_test.dart' show FakeSaveCopy;
import 'u059_backup_copy_test.dart' show settingsAndBack;
import 'u059_review_backup_kind_test.dart' show startEncrypted;
import 'u060_your_data_after_restore_test.dart' show encryptedBackup, kind, put;

void main() {
  testWidgets('encrypted build: a file swapped for a plain one of the same '
      'size and time is still refused, not copied on its old label', (
    tester,
  ) async {
    final s = S(AppLang.en);
    final copy = FakeSaveCopy();
    final files = await startEncrypted(tester, copy, LanguageChoice.en);
    final enc = await encryptedBackup(tester);
    final plain = await backupMadeElsewhere(tester);
    final width = enc.length > plain.length ? enc.length : plain.length;
    const name = 'swap.hhosbackup.json';
    put(files(), name, enc.padRight(width), 9);
    await tapKey(tester, 'create-backup');
    await settingsAndBack(tester);
    expect(kind(tester, name), s.backupKindEncrypted);

    // Same id, time and size: the list keeps its label.
    put(files(), name, plain.padRight(width), 9);
    await tapKey(tester, 'create-backup');
    await settingsAndBack(tester);

    await tapKey(tester, 'copy-$name');
    expect(copy.saved, isEmpty, reason: 'the copy reads the real file');
    expect(message(tester), s.copyRefusedNotEncrypted);
  });
}
