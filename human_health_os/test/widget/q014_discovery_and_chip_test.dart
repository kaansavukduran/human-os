// Q014: findings of the full screen matrix after U050.
// 1. Today, "Explore Human OS": since U050 the circle before each step and
//    the arrow after it grow with the text, so at 2× text on a 320 dp
//    phone the step's line is narrow and a plain Text broke words inside
//    ("Bir sözlük maddes / ini aç", "Kullanı / m rehbe / rini aç"). The
//    steps' words stay whole (U042), at the person's size whenever the
//    longest word fits.
// 2. Status chips (Today's storage chip): the outline was a pill (radius
//    999) at any height, so a label wrapped onto several lines got a
//    near-circle whose arcs cut across its first and last lines. The ends
//    keep the radius of a one-line chip; one line is still a pill.
// EN and TR at 320x640, 1× and 2× text, in every font the app offers.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/app/bootstrap.dart';
import 'package:human_health_os/src/app/human_os_app.dart';
import 'package:human_health_os/src/core/capabilities.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/presentation/theme/human_os_theme.dart';
import 'package:human_health_os/src/presentation/widgets/status_chip.dart';
import 'package:human_health_os/src/presentation/widgets/text_icon.dart';

import 'f007_measurements_test.dart' show dev, settle;
import 'u042_headings_titles_test.dart' show expectWholeWords;
import 'u048_genetics_clinvar_new_file_test.dart' show loadBundledFonts;

Future<void> _launch(
  WidgetTester tester, {
  required Locale locale,
  required double textScale,
  required FontChoice font,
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
    AppearanceSettings(font: font),
  );
  await tester.pumpWidget(HumanOsApp(services: s!, appearance: c));
  await settle(tester);
}

Future<void> _reveal(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    200,
    scrollable: find
        .descendant(
          of: find.byKey(const ValueKey('screen-today')),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

Iterable<RenderParagraph> _paragraphs(Finder of) => find
    .descendant(of: of, matching: find.byType(RichText))
    .evaluate()
    .map((e) => e.renderObject! as RenderParagraph);

/// Every character drawn under [chip] lies inside its outline.
void _expectTextInsideOutline(WidgetTester tester, Finder chip) {
  final box = find.descendant(of: chip, matching: find.byType(Container)).first;
  final deco = tester.widget<Container>(box).decoration! as BoxDecoration;
  final rect = tester.getRect(box);
  final outline = deco.borderRadius!
      .resolve(TextDirection.ltr)
      .toRRect(rect)
      .scaleRadii();
  for (final p in _paragraphs(chip)) {
    final text = p.text.toPlainText();
    // Each drawn character (a space at a line's end may hang past it).
    for (final b in [
      for (var i = 0; i < text.length; i++)
        if (text[i].trim().isNotEmpty)
          ...p.getBoxesForSelection(
            TextSelection(baseOffset: i, extentOffset: i + 1),
          ),
    ]) {
      final r = b.toRect().deflate(0.5);
      for (final corner in [
        r.topLeft,
        r.topRight,
        r.bottomLeft,
        r.bottomRight,
      ]) {
        final at = p.localToGlobal(corner);
        expect(
          outline.contains(at),
          isTrue,
          reason:
              '"$text": the line box corner $at is outside the outline '
              '$outline',
        );
      }
    }
  }
}

/// [p] is drawn at the person's [chosen] size when its longest word fits
/// its line at that size; else smaller.
void _expectPersonSize(RenderParagraph p, double chosen) {
  final width = p.constraints.maxWidth;
  double widest(double scale) {
    var most = 0.0;
    for (final w in p.text.toPlainText().split(RegExp(r'\s+'))) {
      final painter = TextPainter(
        text: TextSpan(text: w, style: p.text.style),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.linear(scale),
      )..layout();
      if (painter.width > most) most = painter.width;
      painter.dispose();
    }
    return most;
  }

  final scale = p.textScaler.scale(10) / 10;
  final text = p.text.toPlainText();
  if (widest(chosen) <= width) {
    expect(scale, closeTo(chosen, 0.001), reason: text);
  } else {
    // Smaller only because a word is wider than the line; that it is
    // then drawn whole is expectWholeWords' part.
    expect(scale, lessThan(chosen), reason: text);
  }
}

void main() {
  for (final (locale, name) in const [
    (Locale('en', 'US'), 'EN'),
    (Locale('tr', 'TR'), 'TR'),
  ]) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets('$name ${scale}x: discovery steps whole, storage chip '
          'outline along its text, every font', (tester) async {
        await tester.runAsync(loadBundledFonts);
        for (final font in FontChoice.values) {
          await _launch(tester, locale: locale, textScale: scale, font: font);
          final chip = find.byKey(const ValueKey('storage-chip'));
          await _reveal(tester, chip);
          _expectTextInsideOutline(tester, chip);
          await _reveal(tester, find.byKey(const ValueKey('discovery-card')));
          for (final step in const ['settings', 'glossary', 'howTo']) {
            final tile = find.byKey(ValueKey('discovery-$step'));
            await _reveal(tester, tile);
            final ps = _paragraphs(tile).toList();
            expect(ps, isNotEmpty);
            for (final p in ps) {
              expectWholeWords(p);
              _expectPersonSize(p, scale);
            }
          }
          expect(tester.takeException(), isNull, reason: font.name);
        }
      });
    }
  }

  for (final scale in const [1.0, 2.0]) {
    testWidgets('${scale}x: a one-line status chip is still a pill', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          supportedLocales: const [Locale('en'), Locale('tr')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: buildHumanOsTheme(
            Brightness.dark,
            iconGrowth: iconGrowth(TextScaler.linear(scale)),
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: const Scaffold(
            body: Center(
              child: StatusChip(
                key: ValueKey('chip'),
                label: 'OK',
                tone: StatusTone.ok,
              ),
            ),
          ),
        ),
      );
      final chip = find.byKey(const ValueKey('chip'));
      final box = find.descendant(of: chip, matching: find.byType(Container));
      final deco = tester.widget<Container>(box).decoration! as BoxDecoration;
      final rect = tester.getRect(box);
      final radius = deco.borderRadius!.resolve(TextDirection.ltr).topLeft.x;
      expect(radius, greaterThanOrEqualTo(rect.height / 2 - 0.01));
      _expectTextInsideOutline(tester, chip);
    });
  }
}
