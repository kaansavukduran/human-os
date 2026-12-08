// U057: the Q018 semantics walk (see `u057_sheets_dialogs_walk_test.dart`)
// on the dialogs of the vault gate and the Your data card, at 2× text on a
// 320x640 phone, EN and TR: "Start a new vault?", "Restore this backup?",
// the backup's passphrase, the plain-copy export warning of an encrypted
// vault, and a chosen file's restore preview (the browser). The
// development import's preview was walked in Q019. Each is reached at
// 1280 dp, then the window is made a phone at 2× text and the dialog
// opened there. Synthetic data only; cheap Argon2id.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/data/local/log_repository.dart'
    show MemoryLogSink;

import 'f005_your_data_test.dart' show backupMadeElsewhere;
import 'f005s2_web_restore_test.dart' show FakePicker, browserLike, startDev;
import 'f006_vault_gate_test.dart'
    show Disk, createThroughGate, launch, settle, tapKey;
import 'i001_import_screen_test.dart' show small;
import 'u035_text_fit_test.dart' show en, mainScroll, tr;
import 'u057_sheets_dialogs_walk_test.dart'
    show close, lastDialog, printSeenWhenAsked, walkOverlay;

/// The window made a 320x640 phone at 2× text.
Future<void> phoneAt2x(WidgetTester tester) async {
  small(tester);
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await settle(tester);
}

/// Scrolls the page's vertical scrolling view (Today's, when it is up)
/// until [f] is built, then taps it.
Future<void> tapDown(WidgetTester tester, Finder f) async {
  final today = find.byKey(const ValueKey('screen-today'));
  final view = today.evaluate().isEmpty
      ? find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first
      : mainScroll('screen-today');
  final position = tester.state<ScrollableState>(view).position;
  position.jumpTo(0);
  await tester.pump();
  while (f.evaluate().isEmpty && position.pixels < position.maxScrollExtent) {
    position.jumpTo((position.pixels + 100).clamp(0, position.maxScrollExtent));
    await tester.pump();
  }
  expect(f, findsWidgets, reason: '$f');
  await tester.ensureVisible(f.first);
  await tester.pumpAndSettle();
  await tester.tap(f.first);
  await settle(tester);
}

Finder byKey(String key) => find.byKey(ValueKey(key));

/// The first restore button of a kept backup.
Finder restoreButton() => find.byWidgetPredicate(
  (w) =>
      w.key is ValueKey<String> &&
      RegExp(r'^restore-(?!from-file)')
          .hasMatch((w.key! as ValueKey<String>).value),
);

void main() {
  printSeenWhenAsked();

  for (final locale in [en, tr]) {
    final name = locale.languageCode;

    testWidgets('$name, 320x640, 2×: "Start a new vault?" keeps every '
        'tappable control in the semantics tree', (tester) async {
      final handle = tester.ensureSemantics();
      final disk = Disk();
      await launch(tester, disk, locale: locale);
      await createThroughGate(tester);
      await launch(tester, disk, locale: locale);
      await tapKey(tester, 'gate-use-recovery');
      await tapKey(tester, 'gate-lost-both');
      await phoneAt2x(tester);
      await tapDown(tester, byKey('gate-start-new'));
      final seen = await walkOverlay(tester, 'start new vault', lastDialog());
      await close(tester, lastDialog());
      expect(seen, isEmpty, reason: seen.join('\n'));
      handle.dispose();
    });

    testWidgets('$name, 320x640, 2×: an encrypted vault\'s restore, backup '
        'passphrase and export warning keep every tappable control in the '
        'semantics tree', (tester) async {
      final handle = tester.ensureSemantics();
      await launch(tester, Disk(), locale: locale);
      await createThroughGate(tester);
      await tapKey(tester, 'create-backup');
      await phoneAt2x(tester);
      final seen = <String>{};
      await tapDown(tester, restoreButton());
      seen.addAll(await walkOverlay(tester, 'restore backup', lastDialog()));
      await tester.tap(find.byKey(const ValueKey('confirm-restore')));
      await settle(tester);
      expect(find.byKey(const ValueKey('backup-secret')), findsOneWidget);
      seen.addAll(await walkOverlay(tester, 'backup key', lastDialog()));
      await close(tester, lastDialog());
      await tapDown(tester, byKey('export-unencrypted'));
      seen.addAll(await walkOverlay(tester, 'export warning', lastDialog()));
      await close(tester, lastDialog());
      expect(seen, isEmpty, reason: seen.join('\n'));
      handle.dispose();
    });

    testWidgets('$name, 320x640, 2×: a chosen file\'s restore preview (the '
        'browser) keeps every tappable control in the semantics tree', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      tester.platformDispatcher.localesTestValue = [locale];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      final bundle = await backupMadeElsewhere(tester);
      await startDev(
        tester,
        sink: MemoryLogSink(),
        files: browserLike(),
        picker: FakePicker(bundle),
      );
      await phoneAt2x(tester);
      await tapDown(tester, byKey('restore-from-file'));
      final seen = await walkOverlay(tester, 'restore preview', lastDialog());
      await close(tester, lastDialog());
      expect(seen, isEmpty, reason: seen.join('\n'));
      handle.dispose();
    });
  }
}
