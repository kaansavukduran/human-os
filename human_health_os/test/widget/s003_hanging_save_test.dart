// S003 (S002 review R-6) through the app: a save whose disk write never
// returns. After two seconds every page says, in plain EN/TR words, that
// it is still saving; after twenty, that saving stopped, that the last
// entry may or may not be saved and how to see what was kept; the card
// never says "saved" nor "nothing was written". The app lock still closes
// the vault (state and key dropped) and shows the gate; Unlock then says
// the disk is still finishing the last save, and opens once it has, with
// the late entry whole. 320x640 at 1× and 2× text. The hang is a
// never-completing future in a memory store; cheap Argon2id; synthetic
// data only.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/app/bootstrap.dart';
import 'package:human_health_os/src/app/human_os_app.dart';
import 'package:human_health_os/src/core/capabilities.dart';
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/domain/ports/storage_status.dart';
import 'package:human_health_os/src/domain/records/health_record.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/features/vault/vault_gate_screen.dart'
    show pendingCloseWait;
import 'package:human_health_os/src/l10n/strings.dart';

import '../data/s003_hanging_write_test.dart' show HangingSink;
import 'f006_vault_gate_test.dart' show cheap, pass, prod, settle, tapKey, type;
import 's002_vault_in_use_test.dart' show FakeLock, byKey;
import 'u047_gate_waits_for_close_test.dart' show lockApp, unlock;

/// An existing, locked vault in a store that can hang.
Future<HangingSink> hangingVault() async {
  final raw = HangingSink();
  final o =
      await EncryptedVault(
        raw: raw,
        location: 'test vault',
        newKdf: cheap,
      ).create(
        passphrase: pass,
        recoveryKey: 'ABCD-EFGH-IJKL-MNOP-QRST-UVWX-YZ23-4567',
      );
  await o.repository.close();
  o.sink.close();
  return raw;
}

/// The app on a gate over [raw]; [opened] receives each opened vault.
Future<AppearanceController> startOn(
  WidgetTester tester,
  HangingSink raw,
  FakeLock lock,
  List<OpenedVault> opened, {
  required LanguageChoice language,
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final c = AppearanceController(
    MemoryAppearanceStore(),
    AppearanceSettings(language: language),
  );
  final vault = EncryptedVault(
    raw: raw,
    location: 'test vault',
    newKdf: cheap,
    lock: lock,
  );
  final inspection = (await tester.runAsync(vault.inspect))!;
  final gate = VaultGate(
    vault: vault,
    inspection: inspection,
    open: (o) {
      opened.add(o);
      return servicesFor(
        prod,
        HostPlatform.linux,
        o.repository,
        reason: StorageReason.saving,
        report: o.report,
      );
    },
    memoryOnly: (reason, {detail}) async {
      final r = inMemoryRepository();
      await r.open();
      return servicesFor(prod, HostPlatform.linux, r, reason: reason);
    },
  );
  await tester.pumpWidget(HumanOsApp(gate: gate, appearance: c));
  await settle(tester);
  return c;
}

/// Types a weight on Today and presses Save.
Future<void> saveWeight(WidgetTester tester, String value) async {
  await tester.ensureVisible(byKey('weight-input'));
  await tester.pump();
  await tester.enterText(byKey('weight-input'), value);
  await tester.ensureVisible(byKey('weight-save'));
  await tester.pump();
  // Pressed as a tap or a key would press it (where it lands on 320 dp
  // depends on the text size).
  tester.widget<FilledButton>(byKey('weight-save')).onPressed!();
  await tester.pump();
}

/// The banner's [text] is drawn whole (no line cut, full width), and the
/// banner takes at most 40 % of the screen; what does not fit scrolls.
void expectBannerWhole(WidgetTester tester, Finder text) {
  final p = tester.renderObject<RenderParagraph>(
    find.descendant(of: text, matching: find.byType(RichText)).first,
  );
  expect(p.didExceedMaxLines, isFalse, reason: p.text.toPlainText());
  final r = tester.getRect(text);
  expect(r.left, greaterThanOrEqualTo(0));
  expect(r.right, lessThanOrEqualTo(320));
  final box = tester.getRect(byKey('save-status-scroll'));
  expect(box.top, greaterThanOrEqualTo(0));
  expect(box.height, lessThanOrEqualTo(640 * 0.4 + 0.5));
}

/// [text] is drawn whole: no line cut, inside the screen.
void expectWhole(WidgetTester tester, Finder text) {
  final p = tester.renderObject<RenderParagraph>(
    find.descendant(of: text, matching: find.byType(RichText)).first,
  );
  expect(p.didExceedMaxLines, isFalse, reason: p.text.toPlainText());
  final r = tester.getRect(text);
  expect(r.left, greaterThanOrEqualTo(0));
  expect(r.right, lessThanOrEqualTo(320));
  expect(r.top, greaterThanOrEqualTo(0));
  expect(r.bottom, lessThanOrEqualTo(640));
}

String textOf(WidgetTester tester, String key) =>
    tester.widget<Text>(byKey(key)).data!;

void main() {
  const langs = [
    (LanguageChoice.en, AppLang.en),
    (LanguageChoice.tr, AppLang.tr),
  ];

  for (final (choice, lang) in langs) {
    final s = S(lang);
    for (final scale in [1.0, 2.0]) {
      testWidgets('${lang.name} 320x640 $scale×: still saving, then saving '
          'stopped; never "saved", never "nothing was written"', (
        tester,
      ) async {
        final raw = (await tester.runAsync(hangingVault))!;
        final opened = <OpenedVault>[];
        await startOn(tester, raw, FakeLock(), opened, language: choice);
        await unlock(tester);
        // The text size the person chose, once the app is open.
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await tester.pump();
        final hang = raw.gate = Completer<void>();
        await saveWeight(tester, '72,4');

        await tester.pump(const Duration(milliseconds: 1500));
        expect(byKey('save-status-slow'), findsNothing);
        await tester.pump(const Duration(milliseconds: 600));
        expect(byKey('save-status-slow'), findsOneWidget);
        expect(textOf(tester, 'save-status-text'), s.saveSlow);
        expectBannerWhole(tester, byKey('save-status-text'));

        await tester.pump(storageGiveUpAfter);
        expect(byKey('save-status-slow'), findsNothing);
        expect(byKey('save-status-stopped'), findsOneWidget);
        expect(
          textOf(tester, 'save-status-text'),
          s.saveStopped(storageGiveUpAfter.inSeconds),
        );
        expectBannerWhole(tester, byKey('save-status-text'));
        expect(
          find.text(s.inputError('STORAGE_NOT_RESPONDING')),
          findsOneWidget,
        );
        expect(byKey('weight-saved'), findsNothing);
        expect(find.text(s.saveFailed), findsNothing);
        final repo = opened.single.repository;
        final me = (await repo.profiles()).single.id;
        expect(await repo.records(me), isEmpty, reason: 'not shown as saved');

        // A second try is refused at once, and says nothing reached the
        // disk; the banner stays.
        await saveWeight(tester, '72,5');
        expect(find.text(s.inputError('STORAGE_STOPPED')), findsOneWidget);
        expect(byKey('save-status-stopped'), findsOneWidget);

        raw.gate = null;
        hang.complete();
        await tester.pump();
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
      });
    }

    testWidgets('${lang.name}: the app lock while a save hangs closes the '
        'vault and shows the gate; Unlock says the disk is still finishing, '
        'then opens with the late entry', (tester) async {
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      final raw = (await tester.runAsync(hangingVault))!;
      final lock = FakeLock();
      final opened = <OpenedVault>[];
      final c = await startOn(tester, raw, lock, opened, language: choice);
      await unlock(tester);
      final hang = raw.gate = Completer<void>();
      await saveWeight(tester, '72,4');
      await tester.pump(const Duration(milliseconds: 500));

      await lockApp(tester, c);
      expect(byKey('vault-gate-unlock'), findsOneWidget);
      await tester.pump(storageCloseWait + const Duration(milliseconds: 100));
      final first = opened.single;
      expect(first.repository.isClosed, isTrue);
      expect(first.sink.isClosed, isTrue, reason: 'the key is dropped');
      expect(lock.heldHere, isTrue, reason: 'kept until the write ends');

      await type(tester, 'gate-passphrase', pass);
      await tester.tap(byKey('gate-unlock'));
      await tester.pump();
      await tester.pump(pendingCloseWait + const Duration(milliseconds: 100));
      await tester.pump();
      expect(byKey('vault-gate-inUse'), findsOneWidget);
      expect(find.text(s.savePendingTitle), findsOneWidget);
      expect(find.text(s.inUseTitle), findsNothing);
      expect(textOf(tester, 'gate-in-use-body'), s.savePendingBody);
      expectWhole(tester, byKey('gate-in-use-body'));
      expect(lock.acquired, 1, reason: 'nothing opened twice');

      await tester.tap(byKey('gate-try-again'));
      await tester.pump();
      await tester.pump(pendingCloseWait + const Duration(milliseconds: 100));
      await tester.pump();
      expect(textOf(tester, 'gate-in-use-still'), s.savePendingStill);

      // The disk answers: the lock is given up, Unlock opens, and the
      // entry that landed late is there, whole.
      raw.gate = null;
      hang.complete();
      await tester.pump();
      await tester.pump();
      expect(lock.heldHere, isFalse);
      await tapKey(tester, 'gate-try-again');
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await settle(tester);
      expect(byKey('vault-gate-unlock'), findsOneWidget);
      await unlock(tester);
      final again = opened.last;
      expect(again.report.warnings, isEmpty);
      final me = (await again.repository.profiles()).single.id;
      final weights = await again.repository.records(
        me,
        kind: RecordKind.bodyWeight,
      );
      expect(weights, hasLength(1));
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
    });
  }
}
