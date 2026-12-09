// U062@v0.32: AIONIA and YKSmania UI pass on the everyday screens (Today,
// Settings, Your data, the vault gate). Each test pins one defect found in
// the audit (reports/ui/U062_AUDIT.md).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/domain/records/health_record.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f007_measurements_test.dart' show settle, tapKey;
import 'u005_settings_test.dart' show launchWith;

Finder _settingsScroll() => find
    .descendant(
      of: find.byKey(const ValueKey('screen-settings')),
      matching: find.byType(Scrollable),
    )
    .first;

Future<void> _scrollTo(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(f, 300, scrollable: _settingsScroll());
  await settle(tester);
}

void main() {
  // D1: on a desktop platform (and a desktop browser) Flutter shrink-wraps
  // icon buttons and checkboxes to 40 × 40; every target is 48 × 48 now.
  testWidgets(
    'desktop: the top bar buttons and the Today screen order rows in '
    'Settings are at least 48 × 48',
    (tester) async {
      await launchWith(tester);
      final open = find.byKey(const ValueKey('open-settings'));
      expect(tester.getSize(open).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(open).width, greaterThanOrEqualTo(48));
      await tapKey(tester, 'open-settings');
      // The whole button, not the tooltip inside its padding.
      final back = find
          .ancestor(
            of: find.byTooltip('Back').first,
            matching: find.byType(IconButton),
          )
          .first;
      expect(tester.getSize(back).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(back).width, greaterThanOrEqualTo(48));
      final row = find.byKey(
        ValueKey('set-tile-show-${RecordKind.bloodPressure.code}'),
      );
      await _scrollTo(tester, row);
      expect(tester.getSize(row).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(row).width, greaterThanOrEqualTo(48));
      final hr = RecordKind.restingHeartRate.code;
      for (final key in ['set-tile-up-$hr', 'set-tile-down-$hr']) {
        final b = find.byKey(ValueKey(key));
        expect(tester.getSize(b).height, greaterThanOrEqualTo(48), reason: key);
        expect(tester.getSize(b).width, greaterThanOrEqualTo(48), reason: key);
      }
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.linux,
      TargetPlatform.windows,
      TargetPlatform.macOS,
    }),
  );

  // D2: "Less motion" and "Show Aion" sat under the "Font" heading.
  for (final (lang, choice, heading, font) in [
    ('EN', LanguageChoice.en, 'Motion and Aion', 'Font'),
    ('TR', LanguageChoice.tr, 'Hareket ve Aion', 'Yazı tipi'),
  ]) {
    testWidgets('$lang: Less motion and Show Aion have their own section, '
        'after the font section', (tester) async {
      await launchWith(tester, initial: AppearanceSettings(language: choice));
      await tapKey(tester, 'open-settings');
      final motion = find.byKey(const ValueKey('set-reduce-motion'));
      await _scrollTo(tester, motion);
      final h = find.text(heading);
      expect(h, findsOneWidget);
      final semantics = tester.ensureSemantics();
      expect(
        tester.getSemantics(h),
        matchesSemantics(label: heading, isHeader: true),
      );
      semantics.dispose();
      final fontY = tester.getTopLeft(find.text(font)).dy;
      final headingY = tester.getTopLeft(h).dy;
      final spacing = find.byKey(const ValueKey('set-wide-spacing'));
      // Wide spacing stays with the font; motion and Aion follow the new
      // heading, in that order.
      expect(tester.getTopLeft(spacing).dy, greaterThan(fontY));
      expect(tester.getTopLeft(spacing).dy, lessThan(headingY));
      expect(tester.getTopLeft(motion).dy, greaterThan(headingY));
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('set-show-aion'))).dy,
        greaterThan(tester.getTopLeft(motion).dy),
      );
    });
  }

  // D3: the switch in Settings said "Turn off here or in Settings".
  testWidgets('Settings: the discovery switch does not send the reader to '
      'Settings', (tester) async {
    await launchWith(tester);
    await tapKey(tester, 'open-settings');
    final sw = find.byKey(const ValueKey('set-discovery'));
    await _scrollTo(tester, sw);
    const en = S(AppLang.en);
    expect(
      find.descendant(of: sw, matching: find.text(en.discoveryNoteInSettings)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sw, matching: find.textContaining('Settings')),
      findsNothing,
    );
  });

  test('the Settings note on discovery names neither "here" nor Settings', () {
    const en = S(AppLang.en);
    const tr = S(AppLang.tr);
    expect(en.discoveryNoteInSettings, isNot(contains('Settings')));
    expect(tr.discoveryNoteInSettings, isNot(contains('Ayarlar')));
    expect(tr.discoveryNoteInSettings, isNot(contains('Buradan')));
  });

  // D4–D7: words a first-time reader stumbled on.
  test('plain words: restore help, gate, version line, Turkish tool texts', () {
    const en = S(AppLang.en);
    const tr = S(AppLang.tr);
    expect(en.browserRestoreExplain, isNot(contains('checksum')));
    expect(tr.browserRestoreExplain, isNot(contains('sağlama toplamı')));
    expect(en.gateMemoryOnly, isNot(contains('memory')));
    expect(tr.gateMemoryOnly, isNot(contains('bellek')));
    expect(en.gateMemoryOnly, 'Not now: use it without saving anything');
    expect(tr.gateMemoryOnly, 'Şimdi değil: hiçbir şey kaydetmeden kullan');
    // The same name for the revision as in About Human OS.
    expect(
      en.settingsInstalledVersion('1', 'r'),
      contains(en.sourceRevision.toLowerCase()),
    );
    expect(
      tr.settingsInstalledVersion('1', 'r'),
      contains(tr.sourceRevision.toLowerCase()),
    );
    expect(tr.toolsGroupApp, 'Muayene ve hesaplamalar için');
    // The hint names what the title names (Bitki kimyasalları).
    expect(tr.phytoTileHint, contains('bitki kimyasalları'));
  });
}
