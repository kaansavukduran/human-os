// U063 (U062 audit, open item): the vault gate's unlock step, rendered by
// the real Linux engine on a SYNTHETIC production vault, saved as PNG
// screenshots (EN and TR, 360 × 800 and 1440 × 900, dark and light). The
// web audit could not reach this step: a web build keeps no vault.
// Run: xvfb-run -a flutter test integration_test/u063_gate_unlock_screenshot.dart -d linux
// The name has no `_test.dart` on purpose (U063 review): the closing gate
// runs `flutter test integration_test -d linux`, which only collects
// `*_test.dart`; a second file there made heartbeat_test fail to start
// ("Error waiting for a debug connection"), so this harness runs only
// when named.
// Screenshots go to $HHOS_SCREENSHOT_DIR, or a temporary folder that the
// test prints; they are never committed.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/app/bootstrap.dart';
import 'package:human_health_os/src/app/human_os_app.dart';
import 'package:human_health_os/src/core/capabilities.dart';
import 'package:human_health_os/src/data/local/storage_io.dart';
import 'package:human_health_os/src/data/local/vault_lock_io.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:integration_test/integration_test.dart';

import 'heartbeat_test.dart' show exitApp, newRecoveryKeyForIt, prod, waitFor;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('vault gate unlock step: rendered on a synthetic vault and '
      'saved as screenshots', (tester) async {
    if (!Platform.isLinux) return;
    final data = Directory.systemTemp.createTempSync('hhos-it-u063-');
    // The synthetic vault never outlives the test, even when it fails.
    addTearDown(() {
      if (data.existsSync()) data.deleteSync(recursive: true);
    });
    final env = {'HHOS_DATA_DIR': data.path, 'HOME': data.path};
    // SYNTHETIC: a made-up passphrase for a vault that holds no records.
    const pass = 'SYNTHETIC gate screenshot passphrase';
    final out = Directory(
      Platform.environment['HHOS_SCREENSHOT_DIR'] ??
          Directory.systemTemp.createTempSync('hhos-u063-shots-').path,
    )..createSync(recursive: true);

    final choice = await createPlatformRepository(prod, env: env);
    final opened = await choice.vault!.create(
      passphrase: pass,
      recoveryKey: newRecoveryKeyForIt(),
    );
    final services = await servicesFor(
      prod,
      HostPlatform.linux,
      opened.repository,
      report: opened.report,
      files: opened.files,
    );
    // The session ends as a real exit does: the vault is closed and its
    // single-instance lock given up (S002), so the next launch shows the
    // unlock step.
    await services.closeVault!();
    final vault = File('${data.path}/vault.hhosvault');
    expect(FileVaultLock.heldHere(openLockFileOf(vault)), isFalse);
    expect(vault.existsSync(), isTrue);
    final before = vault.readAsBytesSync();

    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1.0;
    final saved = <String>[];
    for (final (lang, language) in [
      ('en', LanguageChoice.en),
      ('tr', LanguageChoice.tr),
    ]) {
      for (final (theme, choiceTheme) in [
        ('dark', ThemeChoice.dark),
        ('light', ThemeChoice.light),
      ]) {
        for (final size in const [Size(360, 800), Size(1440, 900)]) {
          tester.view.physicalSize = size;
          final startup = await startApp(prod, HostPlatform.linux, env: env);
          expect(startup.gate, isNotNull, reason: 'never the shell first');
          final shot = GlobalKey();
          await tester.pumpWidget(
            RepaintBoundary(
              key: shot,
              child: HumanOsApp.start(
                startup,
                appearance: AppearanceController(
                  MemoryAppearanceStore(),
                  AppearanceSettings(language: language, theme: choiceTheme),
                ),
              ),
            ),
          );
          await waitFor(
            tester,
            find.byKey(const ValueKey('vault-gate-unlock')),
          );
          expect(find.byKey(const ValueKey('gate-passphrase')), findsOneWidget);
          expect(find.byKey(const ValueKey('gate-unlock')), findsOneWidget);
          expect(tester.takeException(), isNull);

          final boundary =
              shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage();
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          final name =
              'u063-gate-unlock-$lang-$theme-'
              '${size.width.toInt()}x${size.height.toInt()}.png';
          File('${out.path}/$name')
              .writeAsBytesSync(png!.buffer.asUint8List(), flush: true);
          expect(File('${out.path}/$name').lengthSync(), greaterThan(1000));
          saved.add(name);
          await exitApp(tester, vault);
        }
      }
    }
    // Showing the gate never writes to the vault.
    expect(vault.readAsBytesSync(), before);
    // ignore: avoid_print
    print('[u063] ${saved.length} gate unlock screenshots in ${out.path}');
  });
}
