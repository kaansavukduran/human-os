// S001 (G-33 first slice): Settings > Change passphrase, while the
// encrypted vault is open. Shown only where an encrypted vault is open
// (never for a development build's plaintext log or a memory-only session).
// Every error and the closing note in EN and TR, at 320x640 with 1× and 2×
// text: shown whole, no overflow. Synthetic data only; cheap Argon2id.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/app_services.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/app/bootstrap.dart';
import 'package:human_health_os/src/app/human_os_app.dart';
import 'package:human_health_os/src/config/app_config.dart';
import 'package:human_health_os/src/core/capabilities.dart';
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';
import 'package:human_health_os/src/domain/ports/storage_status.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';
import 'package:human_health_os/src/navigation/app_shell.dart'
    show openSettingsOn;

import 'f006_vault_gate_test.dart' show cheap, dev, pass, prod, settle;
import 'u051_word_floor_test.dart' show findWritten;

const next = 'Yeşil Bulut 4 Kapı Defter';
const recoveryKey = 'ABCD-EFGH-IJKL-MNOP-QRST-UVWX-YZ23-4567';
const staging = AppConfig(
  profile: BuildProfile.staging,
  version: '0.1.0+1',
  sourceRevision: 'test',
);

const _langs = [
  (LanguageChoice.en, AppLang.en),
  (LanguageChoice.tr, AppLang.tr),
];
const _scales = [1.0, 2.0];

/// An open encrypted vault on a memory sink and the app's services for it.
/// [gate], when given, holds the change until it completes (a key being
/// derived).
Future<(MemoryLogSink, EncryptedVault, AppServices)> encrypted({
  Future<void>? gate,
}) async {
  final raw = MemoryLogSink();
  final vault = EncryptedVault(raw: raw, location: 'test vault', newKdf: cheap);
  final o = await vault.create(passphrase: pass, recoveryKey: recoveryKey);
  final change = o.changePassphrase!;
  final services = await servicesFor(
    prod,
    HostPlatform.linux,
    o.repository,
    reason: StorageReason.saving,
    report: o.report,
    changePassphrase: gate == null
        ? change
        : ({required current, required next}) async {
            await gate;
            await change(current: current, next: next);
          },
  );
  return (raw, vault, services);
}

Finder scrollOf(String screen) => find
    .descendant(
      of: find.byKey(ValueKey(screen)),
      matching: find.byType(Scrollable),
    )
    .first;

/// Starts the app on [services] in [language] at 320x640 and [textScale],
/// and opens Settings the way the top bar does.
Future<void> openSettings(
  WidgetTester tester,
  AppServices services, {
  LanguageChoice language = LanguageChoice.en,
  Size size = const Size(320, 640),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final c = AppearanceController(
    MemoryAppearanceStore(),
    AppearanceSettings(language: language),
  );
  await tester.pumpWidget(HumanOsApp(services: services, appearance: c));
  await settle(tester);
  openSettingsOn(
    tester.state<NavigatorState>(find.byType(Navigator).first),
    null,
    services,
  );
  await settle(tester);
}

/// Scrolls [screen] from its top until [key] is in view.
Future<Finder> reveal(WidgetTester tester, String screen, String key) async {
  final f = find.byKey(ValueKey(key));
  final scroll = scrollOf(screen);
  tester.state<ScrollableState>(scroll).position.jumpTo(0);
  await tester.pump();
  await tester.scrollUntilVisible(f, 80, scrollable: scroll, maxScrolls: 400);
  for (var i = 0; i < 2; i++) {
    await tester.ensureVisible(f);
    await tester.pump();
  }
  return f;
}

Future<void> openChange(WidgetTester tester) async {
  await tester.tap(
    await reveal(tester, 'screen-settings', 'settings-change-passphrase'),
  );
  await settle(tester);
  expect(
    find.byKey(const ValueKey('screen-change-passphrase')),
    findsOneWidget,
  );
}

Future<void> fill(WidgetTester tester, String key, String text) async {
  await tester.enterText(
    await reveal(tester, 'screen-change-passphrase', key),
    text,
  );
  await tester.pump();
}

Future<void> submit(WidgetTester tester) async {
  await tester.tap(
    await reveal(tester, 'screen-change-passphrase', 'cp-submit'),
  );
  await settle(tester);
}

/// [message] is drawn under the field [fieldKey], whole (never cut).
Future<void> expectFieldError(
  WidgetTester tester,
  String fieldKey,
  String message,
) async {
  await reveal(tester, 'screen-change-passphrase', fieldKey);
  final shown = find.descendant(
    of: find.byKey(ValueKey(fieldKey)),
    matching: find.text(message),
  );
  expect(shown, findsOneWidget, reason: message);
  expectWhole(tester, shown);
}

void expectWhole(WidgetTester tester, Finder text) {
  final p = tester.renderObject<RenderParagraph>(
    find.descendant(of: text, matching: find.byType(RichText)).first,
  );
  expect(p.didExceedMaxLines, isFalse, reason: 'cut: ${p.text.toPlainText()}');
  expect(tester.takeException(), isNull);
}

void main() {
  group('S001 where the entry is shown', () {
    testWidgets('an open encrypted vault: shown, with plain words', (
      tester,
    ) async {
      final (_, _, services) = (await tester.runAsync(encrypted))!;
      expect(services.changePassphrase, isNotNull);
      await openSettings(tester, services);
      final f = await reveal(
        tester,
        'screen-settings',
        'settings-change-passphrase',
      );
      expect(
        find.descendant(of: f, matching: find.text('Change passphrase')),
        findsOneWidget,
      );
      expect(tester.getSize(f).height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
    });

    testWidgets('development build (a plaintext log): not shown, even if a '
        'change were handed in', (tester) async {
      final (_, _, enc) = (await tester.runAsync(encrypted))!;
      final services = await tester.runAsync(() async {
        final repo = LogRepository(
          sink: MemoryLogSink(),
          durability: StorageDurability.localFile,
          location: 'dev log',
        );
        await repo.open();
        return servicesFor(
          dev,
          HostPlatform.linux,
          repo,
          changePassphrase: enc.changePassphrase,
        );
      });
      expect(services!.changePassphrase, isNull);
      await openSettings(tester, services);
      await reveal(tester, 'screen-settings', 'set-lock-hidden');
      expect(
        find.byKey(const ValueKey('settings-change-passphrase')),
        findsNothing,
      );
    });

    testWidgets('memory-only session (also non-development web): not shown', (
      tester,
    ) async {
      final services = await tester.runAsync(() async {
        final repo = inMemoryRepository();
        await repo.open();
        return servicesFor(prod, HostPlatform.web, repo);
      });
      expect(services!.changePassphrase, isNull);
      await openSettings(tester, services);
      await reveal(tester, 'screen-settings', 'set-lock-hidden');
      expect(
        find.byKey(const ValueKey('settings-change-passphrase')),
        findsNothing,
      );
    });

    test('the app start: offered after the vault gate opens the vault, not '
        'in a memory-only session or a development build', () async {
      final dir = await Directory.systemTemp.createTemp('hhos-s001-');
      addTearDown(() => dir.delete(recursive: true));
      final env = {'HHOS_DATA_DIR': dir.path, 'HOME': dir.path};
      final startup = await startApp(staging, HostPlatform.linux, env: env);
      final gate = startup.gate!;
      final opened = await gate.vault.create(
        passphrase: pass,
        recoveryKey: recoveryKey,
      );
      final services = await gate.open(opened);
      expect(services.changePassphrase, isNotNull);
      await services.changePassphrase!(current: pass, next: next);
      // One opening at a time (S002): close this session, as the app lock
      // does, before the vault is unlocked again.
      await services.closeVault!();
      final again = await gate.vault.unlock(next);
      expect(await again.repository.profiles(), isNotEmpty);
      again.sink.close();
      await again.sink.lockReleased;
      final memory = await gate.memoryOnly(StorageReason.sessionOnly);
      expect(memory.changePassphrase, isNull);

      final devStart = await startApp(dev, HostPlatform.linux, env: env);
      expect(devStart.services!.changePassphrase, isNull);
    });
  });

  for (final (language, lang) in _langs) {
    final s = S(lang);
    for (final scale in _scales) {
      testWidgets('${lang.name} 320x640 ${scale}x: every error shown whole '
          'under its field, then the change and the closing note', (
        tester,
      ) async {
        final (raw, vault, services) = (await tester.runAsync(encrypted))!;
        await openSettings(
          tester,
          services,
          language: language,
          textScale: scale,
        );
        await openChange(tester);
        expect(tester.takeException(), isNull);
        final title = find.text(s.changePassTitle);
        expect(title, findsWidgets);

        // The current passphrase is empty.
        await submit(tester);
        await expectFieldError(tester, 'cp-current', s.changePassCurrentEmpty);

        // The new one is too short (the rule of first setup and recovery).
        await fill(tester, 'cp-current', pass);
        await fill(tester, 'cp-new', 'kısa parola');
        await fill(tester, 'cp-repeat', 'kısa parola');
        await submit(tester);
        await expectFieldError(
          tester,
          'cp-new',
          s.passphraseTooShort(minPassphraseLength),
        );

        // The two new entries differ.
        await fill(tester, 'cp-new', next);
        await fill(tester, 'cp-repeat', '$next.');
        await submit(tester);
        await expectFieldError(tester, 'cp-repeat', s.changePassNewDiffer);

        // The new one is the current one.
        await fill(tester, 'cp-new', pass);
        await fill(tester, 'cp-repeat', pass);
        await submit(tester);
        await expectFieldError(tester, 'cp-new', s.changePassSame);

        // The current one is wrong: checked against the vault, nothing
        // written, the field emptied for the next try.
        final before = raw.text;
        await fill(tester, 'cp-current', 'Bu doğru parola değil');
        await fill(tester, 'cp-new', next);
        await fill(tester, 'cp-repeat', next);
        await submit(tester);
        await expectFieldError(tester, 'cp-current', s.changePassWrongCurrent);
        expect(raw.text, before);
        expect(
          tester
              .widget<TextField>(find.byKey(const ValueKey('cp-current')))
              .controller!
              .text,
          isEmpty,
        );

        // The right one: changed; the closing note in plain words.
        await fill(tester, 'cp-current', pass);
        await submit(tester);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await settle(tester);
        for (final (key, text) in [
          ('cp-done-title', s.changePassDoneTitle),
          ('cp-done-body', s.changePassDoneBody),
          ('cp-older-copies', s.changePassOlderCopies),
        ]) {
          final f = await reveal(tester, 'screen-change-passphrase', key);
          expect(
            find.descendant(of: f, matching: findWritten(text)),
            findsOneWidget,
          );
          expectWhole(tester, f);
        }
        // Neutral: the note is drawn in the page's own text colour.
        final note = tester.widget<RichText>(
          find
              .descendant(
                of: find.byKey(const ValueKey('cp-older-copies')),
                matching: find.byType(RichText),
              )
              .first,
        );
        final scheme = Theme.of(
          tester.element(find.byKey(const ValueKey('cp-older-copies'))),
        ).colorScheme;
        expect(note.text.style?.color, isNot(scheme.error));
        expect(find.byKey(const ValueKey('cp-current')), findsNothing);

        await tester.runAsync(() async {
          await expectLater(vault.unlock(pass), throwsA(anything));
          expect((await vault.unlock(next)).report.warnings, isEmpty);
        });

        final done = await reveal(
          tester,
          'screen-change-passphrase',
          'cp-done',
        );
        expect(tester.getSize(done).height, greaterThanOrEqualTo(48));
        await tester.tap(done);
        await settle(tester);
        expect(find.byKey(const ValueKey('screen-settings')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('TR: the page, its fields and its button read in Turkish; the '
      'show-passphrase button has a name; no English left', (tester) async {
    final semantics = tester.ensureSemantics();
    final (_, _, services) = (await tester.runAsync(encrypted))!;
    await openSettings(tester, services, language: LanguageChoice.tr);
    await openChange(tester);
    const tr = S(AppLang.tr);
    for (final t in [
      tr.changePassIntro,
      tr.currentPassphrase,
      tr.newPassphrase,
      tr.newPassphraseRepeat,
      tr.passphraseHint(minPassphraseLength),
      tr.changePassButton,
    ]) {
      expect(find.text(t), findsWidgets, reason: t);
    }
    expect(find.byTooltip(tr.showPassphrase), findsOneWidget);
    for (final en in ['Change passphrase', 'Current passphrase', 'Done']) {
      expect(find.text(en), findsNothing, reason: en);
    }
    semantics.dispose();
  });

  // S001 independent review (regression guard): the page can be closed
  // while the key is derived. The outcome still stands and is logged as it
  // is (never a success logged as a failure), and nothing is thrown.
  for (final right in [true, false]) {
    testWidgets('closing the page while the key is derived '
        '(${right ? 'right' : 'wrong'} current passphrase): no error, the '
        'outcome is logged as it is', (tester) async {
      final gate = Completer<void>();
      final (_, vault, services) = (await tester.runAsync(
        () => encrypted(gate: gate.future),
      ))!;
      final lines = <String>[];
      final saved = debugPrint;
      debugPrint = (String? m, {int? wrapWidth}) => lines.add(m ?? '');
      try {
        await openSettings(tester, services);
        await openChange(tester);
        await fill(
          tester,
          'cp-current',
          right ? pass : 'Bu doğru parola değil',
        );
        await fill(tester, 'cp-new', next);
        await fill(tester, 'cp-repeat', next);
        await tester.tap(
          await reveal(tester, 'screen-change-passphrase', 'cp-submit'),
        );
        await tester.pump();
        // Busy: the button waits for the key.
        expect(
          tester
              .widget<FilledButton>(find.byKey(const ValueKey('cp-submit')))
              .onPressed,
          isNull,
        );
        await tester.pageBack();
        await settle(tester);
        expect(
          find.byKey(const ValueKey('screen-change-passphrase')),
          findsNothing,
        );
        gate.complete();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await settle(tester);
      } finally {
        // Restored inside the test: the binding checks it at the end.
        debugPrint = saved;
      }
      expect(tester.takeException(), isNull);
      expect(lines.where((l) => l.contains('passphrase_change')), [
        right
            ? '[hhos] vault_passphrase_changed'
            : '[hhos] vault_passphrase_change_failed '
                  'error=CryptoFailure(NOT_AUTHENTIC)',
      ]);
      await tester.runAsync(() async {
        final opened = await vault.unlock(right ? next : pass);
        expect(opened.report.warnings, isEmpty);
      });
    });
  }
}
