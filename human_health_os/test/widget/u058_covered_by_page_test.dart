// U058: a line left on a page, then a page pushed over it and closed with
// Back (U057 did sheets and dialogs). While a page covers Today, Today is
// out of the semantics tree; when it comes back, every line on it is a new
// node, and a live region still there was read out again, after nothing
// but Back. Found with the `Ear` model (`said_again.dart`) and fixed:
//
// 1. The Your data card: its last answer ("Saved to …" or a refusal of a
//    backup) under the summary, Genetics, Settings or the measurement
//    import, and under a measurement sheet opened and cancelled. Under the
//    summary, the import and the sheet it is heard again only where the
//    card is still in the list's semantics when the cover opens (a tall
//    window, as on a desktop); under Genetics and Settings also at 320x640.
// 2. A measurement sheet: its refusal, or an error on its value field,
//    under "See over time" or "About" opened from the sheet.
// 3. The "Saved: …" snack bar of a measurement: it goes with a pushed page
//    (the app's one ScaffoldMessenger shows it on every page), so it was
//    read out on the summary, where nothing had been saved, and again when
//    Today came back; and again after another measurement sheet was
//    cancelled.
//
// Each case fails on the code before U058 (lib put back, tests kept). Not
// changed, because nothing can be pushed over them: the summary's own line,
// Genetics, the phyto page, the measurement import and the passphrase
// change. EN and TR, the platform path without announcements (a fresh live
// region; `expectNotSaid` also checks no announcement). Real screen readers
// were not run. Synthetic data only.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/domain/records/health_record.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'said_again.dart';
import 'u052_screen_save_states_test.dart' show byKey, pressSave, type;
import 'u054_refusal_said_again_test.dart' show answered, startRig;
import 'u056_your_data_said_again_test.dart' show textOf, toEdge, todayView;
import 'u057_covered_line_test.dart' show frames, scrollTo;

const _langs = [
  (LanguageChoice.en, AppLang.en),
  (LanguageChoice.tr, AppLang.tr),
];

/// A window tall enough that Today's lines and tools are all in the list's
/// semantics at once (a desktop window).
Future<void> tall(WidgetTester tester) async {
  tester.view.physicalSize = const Size(420, 4000);
  await tester.pumpAndSettle();
}

/// Brings [key] on Today into view: in a tall window it is built already;
/// on a phone the list is scrolled on from where it is, so a line above
/// stays near the view (within what the lazy list keeps in its semantics).
Future<void> reach(WidgetTester tester, String key) async {
  if (byKey(key).evaluate().isNotEmpty) {
    await tester.ensureVisible(byKey(key));
  } else {
    await tester.scrollUntilVisible(byKey(key), 100, scrollable: todayView);
  }
  await tester.pump();
}

/// Opens the page with [open] over Today, then closes it with Back: nothing
/// of [words] is said while it is open or after, and [line] is gone.
Future<void> pageOverAndBack(
  WidgetTester tester,
  Ear ear, {
  required String open,
  required String page,
  required String words,
  required String line,
  required String why,
}) async {
  await tester.tap(byKey(open));
  await frames(tester);
  expect(byKey(page), findsOneWidget, reason: '$why: the page opened');
  expectNotSaid(ear.said(), words, '$why: while the page is open');
  Navigator.of(tester.element(byKey(page))).pop();
  await frames(tester, 60);
  expectNotSaid(ear.said(), words, '$why: read again after Back');
  expect(byKey(line), findsNothing, reason: '$why: the old line is gone');
}

/// The Your data card's backup, refused ([refuse]) or saved; its words,
/// said once.
Future<String> backup(
  WidgetTester tester,
  Ear ear, {
  required bool refuse,
  required void Function(bool) setRefuse,
}) async {
  setRefuse(refuse);
  await toEdge(tester, todayView, 'create-backup', atTop: false);
  await tester.tap(byKey('create-backup'));
  await answered(tester);
  final words = textOf(tester, 'data-message');
  expectSaidOnce(ear.said(), words, viaAnnounce: false, why: 'the answer');
  return words;
}

void main() {
  for (final (choice, lang) in _langs) {
    final s = S(lang);
    final name = lang.name;

    for (final (open, page, refuse, isTall) in const [
      ('tool-genetics', 'screen-genetics', true, false),
      ('open-settings', 'screen-settings', false, false),
      ('tool-summary', 'screen-summary', true, true),
      ('import-measurements', 'screen-import', false, true),
    ]) {
      final what = refuse ? 'a refused backup' : '"Saved to …"';
      testWidgets('your data $name: $what, then $page over Today and Back: '
          'not read again${isTall ? ' (tall window)' : ''}', (tester) async {
        final semantics = tester.ensureSemantics();
        announcing(tester, false);
        final rig = await startRig(tester, choice);
        if (isTall) await tall(tester);
        final ear = Ear(tester);
        final words = await backup(
          tester,
          ear,
          refuse: refuse,
          setRefuse: (r) => rig.files.refuse = r,
        );
        if (open != 'open-settings') await reach(tester, open);
        expectNotSaid(ear.said(), words, 'scrolling says nothing');
        await pageOverAndBack(
          tester,
          ear,
          open: open,
          page: page,
          words: words,
          line: 'data-message',
          why: 'your data under $page',
        );
        if (refuse) {
          // The next answer is a new line, read once.
          final again = await backup(
            tester,
            ear,
            refuse: true,
            setRefuse: (r) => rig.files.refuse = r,
          );
          expect(again, words);
        }
        await tester.pumpWidget(const SizedBox());
        semantics.dispose();
      });
    }

    testWidgets('your data $name: a refused backup, then a measurement sheet '
        'opened and cancelled: not read again (tall window)', (tester) async {
      final semantics = tester.ensureSemantics();
      announcing(tester, false);
      final rig = await startRig(tester, choice);
      await tall(tester);
      final ear = Ear(tester);
      final words = await backup(
        tester,
        ear,
        refuse: true,
        setRefuse: (r) => rig.files.refuse = r,
      );
      final tile = 'measure-tile-${RecordKind.bodyTemperature.code}';
      await reach(tester, tile);
      await tester.tap(byKey(tile));
      await frames(tester);
      expectNotSaid(ear.said(), words, 'while the sheet is open');
      await tester.ensureVisible(byKey('measure-cancel'));
      await tester.pump();
      await tester.tap(byKey('measure-cancel'));
      await frames(tester, 60);
      expectNotSaid(ear.said(), words, 'read again after Cancel');
      expect(byKey('data-message'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      semantics.dispose();
    });

    for (final (what, input, refuse) in [
      ('a refused save', '37.1', true),
      ('an error on the value', 'abc', false),
    ]) {
      for (final (open, label) in const [
        ('measure-trend', '"See over time"'),
        ('measure-about', '"About"'),
      ]) {
        testWidgets('measurement sheet $name: $what, then $label over the '
            'sheet and Back: not read again', (tester) async {
          final semantics = tester.ensureSemantics();
          announcing(tester, false);
          final rig = await startRig(tester, choice);
          final tile = 'measure-tile-${RecordKind.bodyTemperature.code}';
          await scrollTo(tester, 'screen-today', tile);
          await tester.tap(byKey(tile));
          await frames(tester);
          await type(tester, 'measure-value', input);
          if (refuse) rig.slots.fill();
          final ear = Ear(tester);
          await pressSave(tester, 'measure-save');
          await answered(tester);
          final words = refuse
              ? s.inputError('VAULT_WRITE_FAILED')
              : s.inputError('NOT_A_NUMBER');
          final (live, _) = ear.said();
          expect(
            live.where((l) => l.contains(words)),
            isNotEmpty,
            reason: 'the answer is said: $live',
          );
          final before = find.textContaining(words).evaluate().length;
          expect(before, greaterThan(0));
          await tester.ensureVisible(byKey(open));
          await tester.pump();
          await tester.tap(byKey(open));
          await frames(tester);
          expectNotSaid(ear.said(), words, '$label: while open');
          Navigator.of(tester.element(find.byType(Scaffold).last)).pop();
          await frames(tester, 60);
          expectNotSaid(ear.said(), words, '$label: read again after Back');
          expect(
            find.textContaining(words),
            findsNothing,
            reason: 'the old answer is gone',
          );
          await tester.pumpWidget(const SizedBox());
          semantics.dispose();
        });
      }
    }

    /// A temperature saved from its sheet: the snack bar's words, said once.
    Future<String> savedSnack(WidgetTester tester, Ear ear) async {
      final tile = 'measure-tile-${RecordKind.bodyTemperature.code}';
      await reach(tester, tile);
      await tester.tap(byKey(tile));
      await frames(tester);
      await type(tester, 'measure-value', '37.1');
      await pressSave(tester, 'measure-save');
      await answered(tester);
      await frames(tester, 30);
      final (live, _) = ear.said();
      final said = live.where((l) => l.startsWith(s.savedValue(''))).toList();
      expect(said, hasLength(1), reason: 'said once: $live');
      return said.single;
    }

    testWidgets('measurements $name: "Saved: …", then the summary over Today '
        'and Back: not read on the summary, nor again on Today (tall '
        'window)', (tester) async {
      final semantics = tester.ensureSemantics();
      announcing(tester, false);
      await startRig(tester, choice);
      await tall(tester);
      final ear = Ear(tester);
      final words = await savedSnack(tester, ear);
      await reach(tester, 'tool-summary');
      await tester.tap(byKey('tool-summary'));
      await frames(tester);
      expectNotSaid(ear.said(), words, 'read on the summary');
      Navigator.of(tester.element(byKey('screen-summary'))).pop();
      await frames(tester, 60);
      expectNotSaid(ear.said(), words, 'read again after Back');
      await tester.pumpWidget(const SizedBox());
      semantics.dispose();
    });

    testWidgets('measurements $name: "Saved: …", then another measurement '
        'sheet opened and cancelled: not read again (tall window)', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      announcing(tester, false);
      await startRig(tester, choice);
      await tall(tester);
      final ear = Ear(tester);
      final words = await savedSnack(tester, ear);
      final tile = 'measure-tile-${RecordKind.oxygenSaturation.code}';
      await reach(tester, tile);
      await tester.tap(byKey(tile));
      await frames(tester);
      await tester.ensureVisible(byKey('measure-cancel'));
      await tester.pump();
      await tester.tap(byKey('measure-cancel'));
      await frames(tester, 60);
      expectNotSaid(ear.said(), words, 'read again after Cancel');
      await tester.pumpWidget(const SizedBox());
      semantics.dispose();
    });
  }
}
