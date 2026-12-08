// U058 review: the Your data card drops its last answer when anything
// covers Today (U058), so it is not read out again when Today comes back.
// After a restore that answer is the only place that says where the
// previous data file was kept ("… was kept at …"), or that a failed
// restore put the previous file back; and nothing more can be done on the
// card until a restart. Opening Settings and going Back lost it. It now
// stays, drawn and readable, but is no longer a live region: not said
// again (the `Ear` model). Synthetic data only; real screen readers were
// not run.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/data/backup/data_files.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';

import 'f005_your_data_test.dart'
    show SwitchFails, backupMadeElsewhere, message, settle, start, tapKey;
import 'said_again.dart';

Future<void> _settingsAndBack(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('open-settings')));
  await settle(tester);
  expect(find.byKey(const ValueKey('screen-settings')), findsOneWidget);
  Navigator.of(tester.element(find.byKey(const ValueKey('screen-settings'))))
      .pop();
  await settle(tester);
}

void main() {
  for (final fails in [false, true]) {
    final what = fails ? 'a restore whose last move fails' : 'a restore';
    testWidgets('$what, then Settings and Back: the answer stays, and is '
        'not read out again', (tester) async {
      final semantics = tester.ensureSemantics();
      announcing(tester, false);
      final bundle = await backupMadeElsewhere(tester);
      final sink = MemoryLogSink();
      final MemoryDataFiles files = fails ? SwitchFails() : MemoryDataFiles();
      files.files['backup/b.hhosbackup.json'] = bundle;
      files.times['backup/b.hhosbackup.json'] = DateTime.utc(2026, 10, 7);
      await start(tester, sink: sink, files: files);
      files.vaultText = sink.text;
      final ear = Ear(tester);
      await tapKey(tester, 'restore-b.hhosbackup.json');
      await tapKey(tester, 'confirm-restore');
      final words = message(tester);
      expect(
        words,
        fails
            ? contains('The previous data file is back where it was.')
            : contains('The previous data file was kept at'),
      );
      ear.said();

      await _settingsAndBack(tester);
      expect(
        find.byKey(const ValueKey('data-message')),
        findsOneWidget,
        reason: 'the restore\'s answer is still shown after Back',
      );
      expect(message(tester), words);
      expectNotSaid(ear.said(), words, 'read again after Back');
      await tester.pumpWidget(const SizedBox());
      semantics.dispose();
    });
  }
}
