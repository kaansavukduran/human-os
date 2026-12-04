// U050 independent review: icon buttons keep Material's 24 dp at any text
// size. In Material 3 an IconButton without a size of its own takes the
// ambient icon theme's size, so the grown default icon size (iconGrowth)
// made every icon button outside the top bar twice as big at 2× text:
// Settings' order arrows (said to stay fixed in DESIGN.md U050) and the
// measurement sheet's trend and "about" buttons. The real app, 320x640,
// EN and TR, 1× and 2× text.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/app/bootstrap.dart';
import 'package:human_health_os/src/app/human_os_app.dart';
import 'package:human_health_os/src/core/capabilities.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/presentation/theme/human_os_theme.dart';

import 'f007_measurements_test.dart' show dev, settle, tapKey;

Future<void> _launch(
  WidgetTester tester, {
  required Locale locale,
  required double textScale,
}) async {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  tester.platformDispatcher.localesTestValue = [locale];
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);
  final s = await tester.runAsync(() async {
    final repo = LogRepository(
      sink: MemoryLogSink(),
      durability: StorageDurability.localFile,
      location: 'test',
    );
    final report = await repo.open();
    return servicesFor(dev, HostPlatform.linux, repo, report: report);
  });
  final c = AppearanceController(
    MemoryAppearanceStore(),
    const AppearanceSettings(),
  );
  await tester.pumpWidget(
    HumanOsApp(services: s!, appearance: c, offerFirstRun: false),
  );
  await settle(tester);
}

void main() {
  testWidgets('theme: an icon button keeps 24 dp when icons grow ×2', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildHumanOsTheme(Brightness.light, iconGrowth: 2),
        home: Scaffold(
          body: Column(
            children: [
              IconButton(
                onPressed: () {},
                icon: const Icon(Icons.arrow_upward, key: ValueKey('ib')),
              ),
              // An icon beside text still grows.
              const ListTile(
                leading: Icon(Icons.tune, key: ValueKey('lt')),
                title: Text('x'),
              ),
            ],
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byKey(const ValueKey('ib'))).width, 24);
    expect(tester.getSize(find.byKey(const ValueKey('lt'))).width, 48);
  });

  for (final locale in const [Locale('en', 'US'), Locale('tr', 'TR')]) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets('${locale.languageCode}, 320x640, $scale×: Settings\' '
          'order arrows keep 24 dp', (tester) async {
        await _launch(tester, locale: locale, textScale: scale);
        await tapKey(tester, 'open-settings');
        final up = find.byWidgetPredicate(
          (w) =>
              w is IconButton &&
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('set-tile-up-'),
        );
        final scroller = find
            .descendant(
              of: find.byKey(const ValueKey('screen-settings')),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(up.first, 200, scrollable: scroller);
        await tester.pumpAndSettle();
        for (final icon in [Icons.arrow_upward, Icons.arrow_downward]) {
          final drawn = find.descendant(
            of: find.byType(IconButton),
            matching: find.byWidgetPredicate(
              (w) => w is Icon && w.icon == icon,
            ),
          );
          expect(drawn, findsWidgets);
          expect(tester.getSize(drawn.first).width, 24);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
