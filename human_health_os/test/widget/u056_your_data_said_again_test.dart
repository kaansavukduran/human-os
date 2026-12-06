// U056: the Your data card (backup, restore, import of a development
// backup) and the passphrase change, when the answer arrives before the
// next frame (a failure at once: a full disk, a damaged file, a session
// that stopped writing). Before, the busy line never showed and the
// message line kept its place with the same words: the same refusal again
// was silent and was not brought back into view (the card scrolled only on
// new words; the passphrase line not at all). Now each answer is counted
// (`InViewWhenShown.attempt`): the first refusal is read out by its live
// region, the same refusal again is said once more (an announcement where
// the platform takes them, else a fresh live region), in view each time;
// a refusal that comes as one of the card's dialogs closes (a restore's
// "Restore this backup?") is a new node when the page comes back and is
// read out by its live region alone, once. A change that lands says no
// refusal. EN and TR at 320x640, both platform paths.
//
// What a screen reader is handed is modelled by `Ear` (`said_again.dart`).
// Real screen readers were not run. Synthetic data only; cheap Argon2id.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/app/bootstrap.dart';
import 'package:human_health_os/src/app/human_os_app.dart';
import 'package:human_health_os/src/core/capabilities.dart';
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';
import 'package:human_health_os/src/domain/ports/storage_status.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';
import 'package:human_health_os/src/navigation/app_shell.dart'
    show openSettingsOn;

import 'f005s2_web_restore_test.dart' show FakePicker;
import 'f005s3_dev_import_test.dart' as imp;
import 'f006_vault_gate_test.dart'
    show Disk, cheap, createThroughGate, pass, prod, settle;
import 'i001_import_screen_test.dart' show small;
import 'q016_full_store_test.dart' show expectInView;
import 'said_again.dart';
import 'u052_screen_save_states_test.dart' show byKey;
import 'u054_refusal_said_again_test.dart' show answered, startRig;

/// The first vertical scrolling view around [of].
Finder downOf(Finder of) => find
    .descendant(
      of: of,
      matching: find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      ),
    )
    .first;

/// Scrolls [view] until [button] is built, then by the difference only, so
/// that [button] is the first thing in view ([atTop]) or the last: the
/// message line above or below it is out of view.
Future<void> toEdge(
  WidgetTester tester,
  Finder view,
  String button, {
  required bool atTop,
}) async {
  await tester.scrollUntilVisible(byKey(button), 100, scrollable: view);
  await tester.pump();
  final position = tester.state<ScrollableState>(view).position;
  final v = tester.getRect(view);
  final b = tester.getRect(byKey(button));
  final by = atTop ? b.top - v.top : b.bottom - v.bottom;
  position.jumpTo(
    (position.pixels + by).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    ),
  );
  await tester.pump();
}

/// The line [key] is out of the view around it (before a press).
void expectOutOfView(WidgetTester tester, String key, String why) {
  final line = byKey(key);
  if (line.evaluate().isEmpty) return;
  final v = tester.getRect(
    find.ancestor(of: line, matching: find.byType(Scrollable)).first,
  );
  final r = tester.getRect(line);
  expect(
    r.top < v.top - 1 || r.bottom > v.bottom + 1,
    isTrue,
    reason: '$why: the line $r is not wholly in the view $v before the press',
  );
}

String textOf(WidgetTester tester, String key) =>
    tester.widget<Text>(byKey(key)).data!;

/// One place where an answer is shown: how to press, and where its line is.
class Flow {
  const Flow(
    this.name, {
    required this.line,
    required this.press,
    this.newNode = false,
  });

  final String name;

  /// The key of the line's text.
  final String line;

  /// Brings the button to the edge of the view (so the line is out of it),
  /// presses it (and confirms a dialog), and lets the answer's frames run.
  final Future<void> Function(WidgetTester tester) press;

  /// The repeat reaches a screen reader as a new node, read by its live
  /// region alone, never announced as well: it comes as a dialog of the
  /// card closes (the dialog hid the page), or the line was so far out of
  /// the view that the lazy list had left it out of the semantics tree.
  final bool newNode;
}

/// Refused twice at once with the same words, then [allow]ed and pressed
/// once more: the first refusal in view and said once, the second in view
/// and said once more, nothing said after the change lands.
Future<void> refusedTwiceThenLanded(
  WidgetTester tester,
  Flow flow, {
  required bool viaAnnounce,
  required void Function() allow,
  required Future<void> Function(String refusal) landed,
}) async {
  final ear = Ear(tester);
  final line = byKey(flow.line);

  await flow.press(tester);
  final refusal = textOf(tester, flow.line);
  expectInView(tester, line, '${flow.name}: the first refusal');
  expectInSemantics(tester, refusal, '${flow.name}: first');
  expectSaidOnce(
    ear.said(),
    refusal,
    viaAnnounce: false,
    why: '${flow.name}: first refusal, by its live region',
  );

  await flow.press(tester);
  expect(textOf(tester, flow.line), refusal, reason: 'the same words');
  expectInView(tester, line, '${flow.name}: the same refusal again');
  expectInSemantics(tester, refusal, '${flow.name}: again');
  expectSaidOnce(
    ear.said(),
    refusal,
    viaAnnounce: viaAnnounce && !flow.newNode,
    why: '${flow.name}: the same refusal again',
  );
  await tester.pump(const Duration(seconds: 2));
  expectNotSaid(ear.said(), refusal, '${flow.name}: said only once');

  allow();
  await flow.press(tester);
  await settle(tester);
  await landed(refusal);
  await tester.pump(const Duration(seconds: 2));
  expectNotSaid(ear.said(), refusal, '${flow.name}: after it landed');
}

final todayView = downOf(byKey('screen-today'));

/// Create backup (above the line), on a disk that refuses the file.
final backup = Flow(
  'backup',
  line: 'data-message',
  press: (t) async {
    await toEdge(t, todayView, 'create-backup', atTop: false);
    expectOutOfView(t, 'data-message', 'backup');
    await t.tap(byKey('create-backup'));
    await answered(t);
  },
);

/// Restore (below the line) of a damaged backup: refused right after the
/// confirmation dialog closes.
Flow restore(String name) => Flow(
  'restore',
  line: 'data-message',
  newNode: true,
  press: (t) async {
    await toEdge(t, todayView, 'restore-$name', atTop: true);
    expectOutOfView(t, 'data-message', 'restore');
    await t.tap(byKey('restore-$name'));
    await settle(t);
    await t.tap(byKey('confirm-restore'));
    await answered(t);
  },
);

/// Bring in records from the development build, a damaged file: refused
/// at once, before any dialog. With the button at the top of the view the
/// line above it is more than the list's cache extent (250 dp) away, so it
/// has no semantics node until the answer brings it back into view.
final import = Flow(
  'import',
  line: 'data-message',
  newNode: true,
  press: (t) async {
    await toEdge(t, todayView, 'import-development', atTop: true);
    expectOutOfView(t, 'data-message', 'import');
    final line = byKey('data-message');
    if (line.evaluate().isNotEmpty) {
      expect(
        t.getRect(line).bottom,
        lessThan(t.getRect(todayView).top - 250),
        reason: 'import: the line is outside the cache extent',
      );
    }
    await t.tap(byKey('import-development'));
    await answered(t);
  },
);

final changeView = downOf(byKey('screen-change-passphrase'));

/// Change passphrase, refused at once: pressed with the last field at the
/// bottom of the view, so the line under it is below the view (the page is
/// too short to scroll Change past it).
final change = Flow(
  'passphrase change',
  line: 'cp-error',
  press: (t) async {
    await toEdge(t, changeView, 'cp-repeat', atTop: false);
    expectOutOfView(t, 'cp-error', 'passphrase change');
    // "Done" on the keyboard of the last field submits the change.
    await t.showKeyboard(byKey('cp-repeat'));
    await t.testTextInput.receiveAction(TextInputAction.done);
    await answered(t);
  },
);

void main() {
  const langs = [
    (LanguageChoice.en, AppLang.en, null),
    (LanguageChoice.tr, AppLang.tr, Locale('tr')),
  ];
  // Android takes no announcements (a fresh live region); iOS and web do.
  const modes = [(false, 'fresh live region'), (true, 'announcement')];

  for (final (choice, lang, locale) in langs) {
    for (final (viaAnnounce, how) in modes) {
      testWidgets('your data: backup ${lang.name} ($how), the disk refuses '
          'at once: each refusal in view and said once; a backup that lands '
          'says no refusal', (tester) async {
        final semantics = tester.ensureSemantics();
        announcing(tester, viaAnnounce);
        final rig = await startRig(tester, choice);
        rig.files.refuse = true;
        await refusedTwiceThenLanded(
          tester,
          backup,
          viaAnnounce: viaAnnounce,
          allow: () => rig.files.refuse = false,
          landed: (refusal) async {
            final saved = rig.files.files.keys.where(
              (k) => k.startsWith('backup/'),
            );
            expect(saved, hasLength(1), reason: 'the backup was written');
            expect(
              textOf(tester, 'data-message'),
              S(lang).savedTo('memory:${saved.single}'),
            );
          },
        );
        await tester.pumpWidget(const SizedBox());
        semantics.dispose();
      });

      testWidgets('your data: restore ${lang.name} ($how), a damaged backup '
          'refused as the dialog closes: each refusal in view and said once '
          'by its live region; a restore that lands says no refusal', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        announcing(tester, viaAnnounce);
        final rig = await startRig(tester, choice);
        // A good backup, made through the card, then damaged in place.
        await toEdge(tester, todayView, 'create-backup', atTop: false);
        await tester.tap(byKey('create-backup'));
        await settle(tester);
        final id = rig.files.files.keys.singleWhere(
          (k) => k.startsWith('backup/'),
        );
        final good = rig.files.files[id]!;
        rig.files.files[id] = good.replaceFirst('72.4', '79.4');
        // The card's own "Saved to …" is not part of what is measured.
        await refusedTwiceThenLanded(
          tester,
          restore(id.substring('backup/'.length)),
          viaAnnounce: viaAnnounce,
          allow: () => rig.files.files[id] = good,
          landed: (refusal) async {
            expect(textOf(tester, 'data-message'), isNot(refusal));
            expect(
              rig.files.files[id],
              good,
              reason: 'the good backup was restored',
            );
          },
        );
        await tester.pumpWidget(const SizedBox());
        semantics.dispose();
      });

      testWidgets('your data: import ${lang.name} ($how), a damaged file '
          'refused at once: each refusal in view and said once; an import '
          'that lands says no refusal', (tester) async {
        final semantics = tester.ensureSemantics();
        announcing(tester, viaAnnounce);
        final bundle = (await tester.runAsync(imp.devBackup))!;
        final picker = FakePicker(bundle.replaceFirst('81,5', '91,5'));
        final disk = Disk();
        await imp.launch(tester, disk, picker, locale: locale);
        await createThroughGate(tester);
        small(tester);
        await settle(tester);
        final before = disk.raw.text;
        await refusedTwiceThenLanded(
          tester,
          import,
          viaAnnounce: viaAnnounce,
          allow: () => picker.text = bundle,
          landed: (refusal) async {
            expect(byKey('import-preview'), findsOneWidget);
          },
        );
        for (final key in ['import-understand', 'confirm-import']) {
          await tester.ensureVisible(byKey(key));
          await tester.pump();
          await tester.tap(byKey(key));
          await settle(tester);
        }
        expect(disk.raw.text, isNot(before), reason: 'brought in');
        await tester.pumpWidget(const SizedBox());
        semantics.dispose();
      });

      testWidgets('passphrase change ${lang.name} ($how), refused at once '
          '(the session stopped writing): each refusal in view and said '
          'once; a change that lands says no refusal', (tester) async {
        final semantics = tester.ensureSemantics();
        announcing(tester, viaAnnounce);
        var refuse = true;
        final services = (await tester.runAsync(() async {
          final raw = MemoryLogSink();
          final vault = EncryptedVault(
            raw: raw,
            location: 'test vault',
            newKdf: cheap,
          );
          final o = await vault.create(
            passphrase: pass,
            recoveryKey: 'ABCD-EFGH-IJKL-MNOP-QRST-UVWX-YZ23-4567',
          );
          final real = o.changePassphrase!;
          return servicesFor(
            prod,
            HostPlatform.linux,
            o.repository,
            reason: StorageReason.saving,
            report: o.report,
            changePassphrase: ({required current, required next}) async {
              if (refuse) throw const StorageWriteRefused('VAULT_READ_ONLY');
              await real(current: current, next: next);
            },
          );
        }))!;
        small(tester);
        // At 1× the whole page fits on 320x640, so the line never leaves
        // the view; at 2× it does.
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final c = AppearanceController(
          MemoryAppearanceStore(),
          AppearanceSettings(language: choice),
        );
        await tester.pumpWidget(HumanOsApp(services: services, appearance: c));
        await settle(tester);
        openSettingsOn(
          tester.state<NavigatorState>(find.byType(Navigator).first),
          null,
          services,
        );
        await settle(tester);
        final settings = downOf(byKey('screen-settings'));
        await tester.scrollUntilVisible(
          byKey('settings-change-passphrase'),
          80,
          scrollable: settings,
          maxScrolls: 400,
        );
        await tester.pump();
        await tester.tap(byKey('settings-change-passphrase'));
        await settle(tester);
        for (final (key, text) in [
          ('cp-current', pass),
          ('cp-new', 'Yeşil Bulut 4 Kapı Defter'),
          ('cp-repeat', 'Yeşil Bulut 4 Kapı Defter'),
        ]) {
          await tester.scrollUntilVisible(
            byKey(key),
            80,
            scrollable: changeView,
          );
          await tester.enterText(byKey(key), text);
          await tester.pump();
        }
        await refusedTwiceThenLanded(
          tester,
          change,
          viaAnnounce: viaAnnounce,
          allow: () => refuse = false,
          landed: (refusal) async {
            // The new passphrase's key is derived in real time.
            for (
              var i = 0;
              i < 50 && byKey('cp-repeat').evaluate().isNotEmpty;
              i++
            ) {
              await settle(tester);
            }
            // The page keeps its scroll offset: its start holds the title.
            tester.state<ScrollableState>(changeView).position.jumpTo(0);
            await tester.pump();
            expect(byKey('cp-done-title'), findsOneWidget, reason: 'changed');
            expect(byKey('cp-error'), findsNothing);
          },
        );
        await tester.pumpWidget(const SizedBox());
        semantics.dispose();
      });
    }
  }
}
