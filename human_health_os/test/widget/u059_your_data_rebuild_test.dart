// U059: a cover clears the Your data card's answer and builds that answer
// alone. Since U058 the card dropped its last answer when anything covered
// Today, with `ClearsWhenCovered` on the card's state: every cover and
// uncover built the whole card again (its buttons, its backup rows). Now
// the answer's lines listen on their own (`ClearOnCover` around the card,
// as the Medications page and the weight card since U058). Each case
// counts builds while a page or a sheet covers Today and goes (as
// `u058_cover_rebuild_test`) and fails on the code before U059; the line
// still goes, and a restore's answer still stays drawn and is not said
// again (U058 review). EN and TR. Synthetic data only; real screen readers
// were not run.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/data/backup/data_files.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/domain/records/health_record.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';

import 'f005_your_data_test.dart'
    show backupMadeElsewhere, message, start, tapKey;
import 'said_again.dart';
import 'u031_fluency_test.dart' show countBuilds;
import 'u052_screen_save_states_test.dart' show byKey;
import 'u054_refusal_said_again_test.dart' show answered, startRig;
import 'u057_covered_line_test.dart' show frames;
import 'u058_covered_by_page_test.dart' show reach, tall;

/// The card and its status chip (the weight card's chip is not built on a
/// cover either, since U058).
const _card = {'YourDataCard', 'StatusChip'};

void main() {
  for (final choice in [LanguageChoice.en, LanguageChoice.tr]) {
    final lang = choice.name;

    for (final refuse in [true, false]) {
      final what = refuse ? 'a refused backup' : '"Saved to …"';

      testWidgets('$lang: $what, then Settings over Today and Back: the line '
          'goes, the card is not built again', (tester) async {
        final rig = await startRig(tester, choice);
        await tall(tester);
        rig.files.refuse = refuse;
        await reach(tester, 'create-backup');
        await tester.tap(byKey('create-backup'));
        await answered(tester);
        expect(byKey('data-message'), findsOneWidget);
        final builds = countBuilds(_card);
        await tester.tap(byKey('open-settings'));
        await frames(tester);
        expect(byKey('screen-settings'), findsOneWidget);
        Navigator.of(tester.element(byKey('screen-settings'))).pop();
        await frames(tester, 60);
        expect(byKey('data-message'), findsNothing, reason: 'the line went');
        expect(builds, isEmpty, reason: 'built again on cover: $builds');
      });

      testWidgets('$lang: $what, then a measurement sheet opened and '
          'cancelled: the line goes, the card is not built again', (
        tester,
      ) async {
        final rig = await startRig(tester, choice);
        await tall(tester);
        rig.files.refuse = refuse;
        await reach(tester, 'create-backup');
        await tester.tap(byKey('create-backup'));
        await answered(tester);
        expect(byKey('data-message'), findsOneWidget);
        final tile = 'measure-tile-${RecordKind.bodyTemperature.code}';
        await reach(tester, tile);
        final builds = countBuilds(_card);
        await tester.tap(byKey(tile));
        await frames(tester);
        await tester.ensureVisible(byKey('measure-cancel'));
        await tester.pump();
        await tester.tap(byKey('measure-cancel'));
        await frames(tester, 60);
        expect(byKey('data-message'), findsNothing, reason: 'the line went');
        expect(builds, isEmpty, reason: 'built again on cover: $builds');
      });
    }
  }

  testWidgets('a restore, then Settings and Back: its answer stays drawn, is '
      'not said again, and the card is not built again', (tester) async {
    final semantics = tester.ensureSemantics();
    announcing(tester, false);
    final bundle = await backupMadeElsewhere(tester);
    final sink = MemoryLogSink();
    final files = MemoryDataFiles();
    files.files['backup/b.hhosbackup.json'] = bundle;
    files.times['backup/b.hhosbackup.json'] = DateTime.utc(2026, 10, 7);
    await start(tester, sink: sink, files: files);
    files.vaultText = sink.text;
    final ear = Ear(tester);
    await tapKey(tester, 'restore-b.hhosbackup.json');
    await tapKey(tester, 'confirm-restore');
    final words = message(tester);
    expect(words, contains('The previous data file was kept at'));
    ear.said();

    final builds = countBuilds(_card);
    await tester.tap(byKey('open-settings'));
    await frames(tester);
    Navigator.of(tester.element(byKey('screen-settings'))).pop();
    await frames(tester, 60);
    expect(message(tester), words, reason: 'the answer stays');
    expectNotSaid(ear.said(), words, 'read again after Back');
    expect(builds, isEmpty, reason: 'built again on cover: $builds');
    await tester.pumpWidget(const SizedBox());
    semantics.dispose();
  });
}
