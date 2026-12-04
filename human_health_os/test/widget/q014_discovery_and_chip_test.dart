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
// 3. About Human OS, "What works on this device": the chip beside each
//    capability left a half-width column at 2× text on 320 dp, and the
//    name, the detail and the chip's label broke inside words ("Anahtar
//    koruma / sı", "Kullanı / labilir"). The chip moves under them when
//    both do not fit; beside them on a wide window.
// EN and TR at 320x640, 1× and 2× text, in every font the app offers
// (About also on a 1440x900 window).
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
import 'about_helper.dart' show openAbout, scrollAboutTo;
import 'u042_headings_titles_test.dart' show expectWholeWords;
import 'u048_genetics_clinvar_new_file_test.dart' show loadBundledFonts;
import 'u051_word_floor_test.dart' show asWritten;

Future<void> _launch(
  WidgetTester tester, {
  required Locale locale,
  required double textScale,
  required FontChoice font,
  Size size = const Size(320, 640),
}) async {
  // A fresh app for each font (none of the last one's pages kept).
  await tester.pumpWidget(const SizedBox());
  tester.view.physicalSize = size;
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

/// The texts under [of], icons' glyphs left out.
Iterable<RenderParagraph> _paragraphs(Finder of) => find
    .descendant(
      of: of,
      matching: find.byWidgetPredicate(
        (w) =>
            w is RichText &&
            !(w.text.toPlainText().runes.length == 1 &&
                w.text.toPlainText().runes.first >= 0xE000 &&
                w.text.toPlainText().runes.first <= 0xF8FF),
      ),
    )
    .evaluate()
    .map((e) => e.renderObject! as RenderParagraph);

/// A one-line [chip] is a pill; when its label wraps, every character
/// drawn lies inside its outline.
void _expectTextInsideOutline(WidgetTester tester, Finder chip) {
  final box = find.descendant(of: chip, matching: find.byType(Container)).first;
  final deco = tester.widget<Container>(box).decoration! as BoxDecoration;
  final rect = tester.getRect(box);
  final outline = deco.borderRadius!
      .resolve(TextDirection.ltr)
      .toRRect(rect)
      .scaleRadii();
  final ps = _paragraphs(chip).toList();
  expect(ps, hasLength(1));
  final label = ps.single;
  final lines = {
    for (final b in label.getBoxesForSelection(
      TextSelection(
        baseOffset: 0,
        extentOffset: label.text.toPlainText().length,
      ),
    ))
      b.top.round(),
  }.length;
  if (lines == 1) {
    // One line: still a pill.
    final radius = deco.borderRadius!.resolve(TextDirection.ltr).topLeft.x;
    expect(radius, greaterThanOrEqualTo(rect.height / 2 - 0.01));
    return;
  }
  for (final p in ps) {
    final text = p.text.toPlainText();
    // Each drawn character (a space at a line's end may hang past it).
    for (final b in [
      for (var i = 0; i < text.length; i++)
        if (text[i].trim().isNotEmpty)
          ...p.getBoxesForSelection(
            TextSelection(baseOffset: i, extentOffset: i + 1),
          ),
    ]) {
      // Inside the paragraph's own box: a font's line box may reach past
      // it (OpenDyslexic's tall ascent) where nothing is drawn.
      final r = b.toRect().intersect(Offset.zero & p.size).deflate(0.5);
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

/// [p] is drawn at the person's [chosen] size when its longest word (as
/// written) fits its line at that size; else smaller, but never below
/// 0.8 of it (U051).
void _expectPersonSize(RenderParagraph p, double chosen) {
  final width = p.constraints.maxWidth;
  double widest(double scale) {
    var most = 0.0;
    for (final w in asWritten(p.text.toPlainText()).split(RegExp(r'\s+'))) {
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
    expect(scale, greaterThanOrEqualTo(chosen * 0.8 - 0.001), reason: text);
  }
}

/// The widest word of [p]'s text (as written) at text size [scale].
double _widestWord(RenderParagraph p, double scale) {
  var most = 0.0;
  for (final w in asWritten(p.text.toPlainText()).split(RegExp(r'\s+'))) {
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

/// Independent review of Q014: a capability's name and detail are drawn at
/// the person's [chosen] size whenever their longest word fits the whole
/// row. Whole words alone would also pass if the chip stayed beside them
/// at 2× and the words were drawn smaller to fit the column it leaves.
void _expectCapabilityWordsAtPersonSize(
  WidgetTester tester,
  Finder section,
  double chosen,
) {
  final rows = find.descendant(
    of: section,
    matching: find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('about-cap-'),
    ),
  );
  for (final row in rows.evaluate()) {
    final rowWidth = (row.renderObject! as RenderBox).size.width;
    final chips = find.descendant(
      of: find.byWidget(row.widget),
      matching: find.byType(StatusChip),
    );
    final inChip = {
      for (final e
          in find
              .descendant(of: chips, matching: find.byType(RichText))
              .evaluate())
        e.renderObject,
    };
    for (final p in _paragraphs(find.byWidget(row.widget))) {
      if (inChip.contains(p)) continue;
      if (_widestWord(p, chosen) > rowWidth) continue;
      expect(
        p.textScaler.scale(10) / 10,
        closeTo(chosen, 0.001),
        reason:
            '"${p.text.toPlainText()}" drawn smaller than the '
            "person's size though its words fit the row ($rowWidth)",
      );
    }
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

  for (final (locale, name) in const [
    (Locale('en', 'US'), 'EN'),
    (Locale('tr', 'TR'), 'TR'),
  ]) {
    for (final (window, size, scale) in const [
      ('320 dp 1x', Size(320, 640), 1.0),
      ('320 dp 2x', Size(320, 640), 2.0),
      ('desktop', Size(1440, 900), 1.0),
    ]) {
      testWidgets('$name $window: About, capabilities whole, every font', (
        tester,
      ) async {
        await tester.runAsync(loadBundledFonts);
        for (final font in FontChoice.values) {
          await _launch(
            tester,
            locale: locale,
            textScale: scale,
            font: font,
            size: size,
          );
          await openAbout(tester);
          final section = find.byKey(const ValueKey('about-capabilities'));
          await scrollAboutTo(tester, section);
          final list = find
              .descendant(
                of: find.byKey(const ValueKey('screen-about')),
                matching: find.byType(Scrollable),
              )
              .first;
          final chipsSeen = <String>{};
          // Down the section in steps: every text and chip built on the way.
          for (var i = 0; i < 40; i++) {
            for (final p in _paragraphs(section)) {
              expectWholeWords(p);
            }
            _expectCapabilityWordsAtPersonSize(tester, section, scale);
            final chips = find.descendant(
              of: section,
              matching: find.byType(StatusChip),
            );
            for (var k = 0; k < chips.evaluate().length; k++) {
              final chip = chips.at(k);
              chipsSeen.add(tester.widget<StatusChip>(chip).label);
              _expectTextInsideOutline(tester, chip);
              if (size.width > 1000) {
                // Beside the capability's name on a wide window: in the
                // right part of the card.
                expect(
                  tester.getRect(chip).left,
                  greaterThan(tester.getRect(section).center.dx),
                );
              }
            }
            await tester.drag(list, const Offset(0, -150));
            await tester.pump();
          }
          expect(chipsSeen, isNotEmpty);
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
