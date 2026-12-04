// U051: words stay whole and readable at 2× text on a 320 dp phone, in
// every font the app offers, EN and TR.
// 1. The More sheet's tiles: the icon before each title and the check
//    after the open one grow with the text since U050, so the title's
//    line is narrow; a plain Text broke words inside ("Conditio / ns",
//    "Preventi / ve", "Documen / ts", "Beslenm / e" in OpenDyslexic). They
//    use the discovery steps' rule (Q014): whole words, at the person's
//    size whenever the longest word fits, never below 0.8 of it.
// 2. Other rows with a grown icon (or Aion) beside text, found the same
//    way at 2× in OpenDyslexic and Lexend: Today's tool rows, a
//    measurement tile's name, the buttons with an icon (Add, Go to Today,
//    Record how you feel, More measurements, Import measurements), the
//    first step of an empty area, the Timeline's switch and every area's
//    introduction. Each area is swept top to bottom; no text breaks inside
//    a word except at a hyphen the layout added below the floor.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/app/bootstrap.dart';
import 'package:human_health_os/src/app/human_os_app.dart';
import 'package:human_health_os/src/core/capabilities.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';
import 'package:human_health_os/src/navigation/destinations.dart';

import 'f007_measurements_test.dart' show dev, settle;
import 'u048_genetics_clinvar_new_file_test.dart' show loadBundledFonts;
import 'u051_word_floor_test.dart' show asWritten;

/// 0.8: the floor below which a word breaks instead of shrinking (U051).
const _floor = 0.8;

Future<void> _launch(
  WidgetTester tester, {
  required Locale locale,
  required double textScale,
  required FontChoice font,
}) async {
  // A fresh app for each font (none of the last one's pages kept).
  await tester.pumpWidget(const SizedBox());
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

/// The places where [p] breaks a line inside a word, as "left|right": a
/// character drawn left of the one before it, with no space or break point
/// between them and no hyphen the layout added ("-" then a line break).
List<String> _innerBreaks(RenderParagraph p) {
  final text = p.text.toPlainText();
  double? left(int i) => p
      .getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1))
      .map((b) => b.left)
      .firstOrNull;
  final out = <String>[];
  for (var i = 0; i + 1 < text.length; i++) {
    final a = text[i], b = text[i + 1];
    if (a.trim().isEmpty || b.trim().isEmpty) continue;
    // A break point (U+200B) or joiner, where a code may break (U050),
    // and a word's own hyphen or slash.
    const marks = '\u200B\u2060';
    if (marks.contains(a) || marks.contains(b) || '-/'.contains(a)) {
      continue;
    }
    final la = left(i), lb = left(i + 1);
    if (la == null || lb == null) continue;
    if (lb < la - 0.5) {
      out.add(
        '${text.substring((i - 10).clamp(0, i), i + 1)}|'
        '${text.substring(i + 1, (i + 11).clamp(0, text.length))}',
      );
    }
  }
  return out;
}

double _scaleOf(RenderParagraph p) => p.textScaler.scale(10) / 10;

/// The width of the widest word of [p]'s text (as a screen reader reads
/// it: without the layout's hyphens) at text size [scale].
double _widestWord(RenderParagraph p, double scale) {
  var most = 0.0;
  final written = asWritten(p.text.toPlainText());
  for (final w in written.split(RegExp(r'\s+'))) {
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

/// [p] is whole, and readable: at the person's [chosen] size when its
/// longest word fits its line; else smaller, but never below the floor.
void _expectWholeAndReadable(RenderParagraph p, double chosen) {
  final text = p.text.toPlainText();
  expect(
    _innerBreaks(p),
    isEmpty,
    reason:
        '"$text" breaks inside a word (${p.text.style?.fontFamily}, '
        '${p.constraints.maxWidth} wide, ×${_scaleOf(p)})',
  );
  expect(p.didExceedMaxLines, isFalse, reason: text);
  final scale = _scaleOf(p);
  expect(
    scale,
    greaterThanOrEqualTo(chosen * _floor - 0.001),
    reason: '"$text" is drawn below 0.8 of the person\'s size ($scale)',
  );
  if (_widestWord(p, chosen) <= p.constraints.maxWidth) {
    expect(scale, closeTo(chosen, 0.001), reason: text);
  }
}

Finder get _bar => find.byKey(const ValueKey('nav-bar'));

Future<void> _openMore(WidgetTester tester) async {
  await tester.tap(
    find.descendant(of: _bar, matching: find.byIcon(Icons.more_horiz)),
  );
  await tester.pumpAndSettle();
}

/// Opens [d] from the bar or the More sheet.
Future<void> _open(WidgetTester tester, Destination d, AppLang lang) async {
  if (d.isPrimary) {
    await tester.tap(
      find.descendant(of: _bar, matching: find.text(d.label(lang))).first,
    );
  } else {
    await _openMore(tester);
    final sheet = find.byKey(const ValueKey('more-sheet'));
    final tile = find.descendant(of: sheet, matching: find.byIcon(d.icon));
    await tester.scrollUntilVisible(
      tile,
      100,
      scrollable: find
          .descendant(of: sheet, matching: find.byType(Scrollable))
          .first,
    );
    await tester.tap(tile);
  }
  await settle(tester);
}

/// The area's main list: the longest vertical scrollable on screen.
ScrollableState? _mainList(WidgetTester tester) {
  ScrollableState? best;
  for (final e in find.byType(Scrollable).evaluate()) {
    final st = (e as StatefulElement).state as ScrollableState;
    if (st.position.axis != Axis.vertical) continue;
    if (best == null ||
        st.position.maxScrollExtent > best.position.maxScrollExtent) {
      best = st;
    }
  }
  return best;
}

/// The rows U051 changed, by the widget that draws them.
const _checkedRows = {
  'TermLink',
  'ToolRow',
  'FirstStep',
  'AreaIntro',
  'SwitchListTile',
  'FilledButton',
  'OutlinedButton',
  'TextButton',
  'ListTile',
};

bool _inCheckedRow(Element e) {
  var found = false;
  e.visitAncestorElements((a) {
    final type = a.widget.runtimeType.toString();
    final k = a.widget.key;
    // A measurement tile's name, beside its "+".
    final name = k is ValueKey<String> && k.value.startsWith('measure-name-');
    if (name || _checkedRows.any(type.startsWith)) {
      found = true;
      return false;
    }
    return true;
  });
  return found;
}

void main() {
  for (final (locale, lang, name) in const [
    (Locale('en', 'US'), AppLang.en, 'EN'),
    (Locale('tr', 'TR'), AppLang.tr, 'TR'),
  ]) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets('$name 320 dp ${scale}x: the More sheet\'s tiles keep '
          'words whole and readable, every font', (tester) async {
        await tester.runAsync(loadBundledFonts);
        for (final font in FontChoice.values) {
          await _launch(tester, locale: locale, textScale: scale, font: font);
          await _openMore(tester);
          final sheet = find.byKey(const ValueKey('more-sheet'));
          final list = find
              .descendant(of: sheet, matching: find.byType(Scrollable))
              .first;
          final seen = <String>{};
          for (var i = 0; i < 20; i++) {
            for (final tile
                in find
                    .descendant(of: sheet, matching: find.byType(ListTile))
                    .evaluate()) {
              for (final p in _paragraphs(find.byWidget(tile.widget))) {
                seen.add(asWritten(p.text.toPlainText()));
                _expectWholeAndReadable(p, scale);
              }
            }
            final pos = tester.state<ScrollableState>(list).position;
            if (pos.pixels >= pos.maxScrollExtent) break;
            pos.jumpTo((pos.pixels + 120).clamp(0, pos.maxScrollExtent));
            await tester.pumpAndSettle();
          }
          // Every area of the sheet, and Settings, was checked.
          for (final d in plannedDestinations) {
            expect(seen, contains(d.label(lang)), reason: font.name);
          }
          expect(seen, contains(S(lang).settingsTitle));
          expect(tester.takeException(), isNull, reason: font.name);
        }
      });

      testWidgets('$name 320 dp ${scale}x: rows with a grown icon beside '
          'text keep words whole and readable in every area, every font', (
        tester,
      ) async {
        await tester.runAsync(loadBundledFonts);
        for (final font in FontChoice.values) {
          for (final d in destinations) {
            await _launch(tester, locale: locale, textScale: scale, font: font);
            await _open(tester, d, lang);
            final checked = <String>{};
            void look() {
              for (final e in find.byType(RichText).evaluate()) {
                if (!_inCheckedRow(e)) continue;
                final p = e.renderObject! as RenderParagraph;
                final t = p.text.toPlainText();
                if (t.runes.length == 1 && t.runes.first >= 0xE000) continue;
                checked.add(t);
                _expectWholeAndReadable(p, scale);
              }
            }

            look();
            final list = _mainList(tester);
            if (list != null) {
              for (var i = 0; i < 80; i++) {
                final pos = list.position;
                if (pos.pixels >= pos.maxScrollExtent) break;
                pos.jumpTo((pos.pixels + 300).clamp(0, pos.maxScrollExtent));
                await tester.pumpAndSettle();
                look();
              }
            }
            expect(checked, isNotEmpty, reason: '${font.name} ${d.id}');
            expect(tester.takeException(), isNull, reason: font.name);
          }
        }
      });
    }
  }
}
