// Q019: the Q018 semantics walk on the pages it did not reach: the
// Genetics page with a DNA file and its dbSNP, ClinVar, UniProt and pack
// cards, the import page (guide, preview, summary), every step of the
// vault gate and the passphrase page. 320x640, 2× text, EN and TR; each
// tappable control drawn whole in view has a semantics node in the tree
// covering it, at least 48 tall, and each page holds at least its floor
// (controls, labelled nodes, headings). Synthetic data only; cheap
// Argon2id.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/human_os_app.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f005s2_web_restore_test.dart' as backup show FakePicker;
import 'f006_vault_gate_test.dart' show Disk, gateOn, pass, settle;
import 'g001_genetics_test.dart' as g show FakePicker, open, settle;
import 'g002_dbsnp_test.dart' show genome;
import 'i001_import_screen_test.dart'
    as import_page
    show boot, choose, file, host, small, tap;
import 'q018_semantics_walk_test.dart' show Floor, reveal, walk;
import 's001_change_passphrase_test.dart'
    show encrypted, expectFieldError, openChange, openSettings;
import 's002_vault_in_use_test.dart'
    as in_use
    show FakeLock, existingVault, start;
import 'u035_text_fit_test.dart' show en, mainScroll, tr;

const _small = Size(320, 640);

/// A gene pack naming two variants of [genome] (SYNTHETIC words).
const _pack =
    '#name: Synthetic pack\n#licence: synthetic\n#build: 37\n#strand: plus\n'
    'rsid\tgene\tallele\tstatement\tsource\tsource_id\tsource_date\tevidence\n'
    'rs9000101\tSYN1\tT\tsynthetic statement one\tSrc\tID1\t2026\t\n'
    'rs20317\tSYN2\tA\tsynthetic statement two\tSrc\tID2\t2026\t\n';

/// The walk's faults on [screenKey] at [floor]; none expected.
Future<void> _walked(
  WidgetTester tester,
  String screenKey,
  Floor floor,
  Set<String> seen, {
  String? as,
}) async {
  final found = await walk(tester, screenKey, floor: floor);
  seen.addAll([for (final f in found) as == null ? f : '$as: $f']);
}

/// Scrolls [screenKey] from its top until the control [key] is built,
/// brings it into view and taps it; then lets the files be read.
Future<void> _tapOn(WidgetTester tester, String screenKey, String key) async {
  final f = find.byKey(ValueKey(key));
  final scroll = find
      .descendant(
        of: find.byKey(ValueKey(screenKey)),
        matching: find.byType(Scrollable),
      )
      .first;
  tester.state<ScrollableState>(scroll).position.jumpTo(0);
  await tester.pump();
  await reveal(tester, screenKey, f);
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await g.settle(tester);
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 200)),
  );
  await g.settle(tester);
}

/// [key] is on the page [screenKey]: scrolled down from its top until it
/// is built.
Future<void> _present(WidgetTester tester, String screenKey, String key) async {
  tester.state<ScrollableState>(mainScroll(screenKey)).position.jumpTo(0);
  await tester.pump();
  await reveal(tester, screenKey, find.byKey(ValueKey(key)));
}

/// Types [text] into the gate's field [key], scrolled into view.
Future<void> _typeOn(
  WidgetTester tester,
  String screenKey,
  String key,
  String text,
) async {
  final f = find.byKey(ValueKey(key));
  await reveal(tester, screenKey, f);
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.enterText(f, text);
  await tester.pump();
}

/// Types back the recovery key groups the gate asks for, each scrolled
/// into view (at 2× the lazy page builds only some of them at a time).
Future<void> _confirmGroups(WidgetTester tester, String key) async {
  final groups = key.split('-');
  final scroll = find
      .descendant(
        of: find.byKey(const ValueKey('vault-gate-confirmKey')),
        matching: find.byType(Scrollable),
      )
      .first;
  final position = tester.state<ScrollableState>(scroll).position;
  var typed = 0;
  for (var n = 1; n <= groups.length; n++) {
    final f = find.byKey(ValueKey('gate-confirm-group-$n'));
    position.jumpTo(0);
    await tester.pump();
    while (f.evaluate().isEmpty && position.pixels < position.maxScrollExtent) {
      position.jumpTo(
        (position.pixels + 100).clamp(0, position.maxScrollExtent),
      );
      await tester.pump();
    }
    if (f.evaluate().isEmpty) continue;
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.enterText(f, groups[n - 1]);
    await tester.pump();
    typed++;
  }
  expect(typed, greaterThan(0), reason: 'the gate asks for some groups');
}

/// The vault gate at 320x640, 2× text, in [locale], on [disk].
Future<void> _gate(WidgetTester tester, Disk disk, Locale locale) async {
  tester.view.physicalSize = _small;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = 2.0;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  tester.platformDispatcher.localesTestValue = [locale];
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);
  final gate = await tester.runAsync(() => gateOn(disk));
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(HumanOsApp(gate: gate));
  await settle(tester);
}

void main() {
  for (final locale in [en, tr]) {
    final name = locale.languageCode;

    testWidgets('$name, 320x640, 2×: Genetics with a DNA file and its '
        'dbSNP, ClinVar, UniProt and pack cards keeps every tappable row in '
        'the semantics tree', (tester) async {
      final handle = tester.ensureSemantics();
      final dbsnp = File('test/fixtures/dbsnp/gabrb3_summary_synthetic.txt')
          .readAsBytesSync();
      final clinvar = File(
        'test/fixtures/clinvar/variant_summary_synthetic.txt',
      ).readAsBytesSync();
      final uniprot = File('test/fixtures/uniprot/uniprot_synthetic.tsv')
          .readAsBytesSync();
      await g.open(
        tester,
        g.FakePicker([
          ('q019-synthetic-dna.txt', utf8.encode(genome)),
          ('snp_result.txt', dbsnp),
          ('variant_summary.txt', clinvar),
          ('uniprot.tsv', uniprot),
          ('pack.tsv', utf8.encode(_pack)),
        ]),
        size: _small,
        textScale: 2.0,
        locale: locale,
        stayOnToday: true,
      );
      final tool = find.byKey(const ValueKey('tool-genetics'));
      await tester.runAsync(
        () => Scrollable.ensureVisible(tester.element(tool), alignment: 0.5),
      );
      await tester.pumpAndSettle();
      await tester.tap(tool);
      await g.settle(tester);
      for (final key in [
        'genetics-choose',
        'dbsnp-load',
        'clinvar-load',
        'uniprot-load',
        'genetics-pack-load',
      ]) {
        await _tapOn(tester, 'screen-genetics', key);
      }
      // Every kind of card is there to be walked.
      for (final key in [
        'genetics-loaded-from',
        'dbsnp-counts',
        'clinvar-counts',
        'uniprot-counts',
      ]) {
        await _present(tester, 'screen-genetics', key);
      }
      final seen = <String>{};
      await _walked(tester, 'screen-genetics', _floors['genetics']!, seen);
      expect(seen, isEmpty, reason: seen.join('\n'));
      handle.dispose();
    });

    testWidgets('$name, 320x640, 2×: the import page (guide, preview, '
        'summary) keeps every tappable row in the semantics tree', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      import_page.small(tester);
      final services = await import_page.boot(
        tester,
        backup.FakePicker(import_page.file, 'q019-synthetic.csv'),
      );
      await tester.pumpWidget(
        // As Your data opens it: with the way on to the Timeline.
        import_page.host(
          services,
          locale: locale,
          text: 2.0,
          onTimeline: () {},
        ),
      );
      await import_page.tap(tester, 'open-import');
      final seen = <String>{};
      await _walked(
        tester,
        'screen-import',
        _floors['import-guide']!,
        seen,
        as: 'guide',
      );
      await import_page.choose(tester);
      await _present(tester, 'screen-import', 'import-counts');
      await _walked(
        tester,
        'screen-import',
        _floors['import-preview']!,
        seen,
        as: 'preview',
      );
      await import_page.tap(tester, 'import-confirm');
      await _present(tester, 'screen-import', 'import-summary');
      await _present(tester, 'screen-import', 'import-open-timeline');
      await _walked(
        tester,
        'screen-import',
        _floors['import-summary']!,
        seen,
        as: 'summary',
      );
      expect(seen, isEmpty, reason: seen.join('\n'));
      handle.dispose();
    });

    testWidgets('$name, 320x640, 2×: every step of the vault gate keeps '
        'every tappable row in the semantics tree', (tester) async {
      final handle = tester.ensureSemantics();
      final seen = <String>{};
      final disk = Disk();
      await _gate(tester, disk, locale);
      await _walked(tester, 'vault-gate-create', _floors['gate-create']!, seen);
      await _typeOn(tester, 'vault-gate-create', 'gate-passphrase', pass);
      await _typeOn(
        tester,
        'vault-gate-create',
        'gate-passphrase-confirm',
        pass,
      );
      await _tapOn(tester, 'vault-gate-create', 'gate-continue');
      await reveal(
        tester,
        'vault-gate-recoveryKey',
        find.byKey(const ValueKey('gate-recovery-key')),
      );
      final key = tester
          .widget<SelectableText>(
            find.byKey(const ValueKey('gate-recovery-key')),
          )
          .data!;
      await _walked(
        tester,
        'vault-gate-recoveryKey',
        _floors['gate-recoveryKey']!,
        seen,
      );
      await _tapOn(tester, 'vault-gate-recoveryKey', 'gate-key-written');
      await _walked(
        tester,
        'vault-gate-confirmKey',
        _floors['gate-confirmKey']!,
        seen,
      );
      await _confirmGroups(tester, key);
      await _tapOn(tester, 'vault-gate-confirmKey', 'gate-create-vault');
      expect(find.byKey(const ValueKey('screen-today')), findsOneWidget);

      // The vault now exists: the gate asks for the passphrase.
      await _gate(tester, disk, locale);
      await _walked(tester, 'vault-gate-unlock', _floors['gate-unlock']!, seen);
      await _typeOn(tester, 'vault-gate-unlock', 'gate-passphrase', '${pass}x');
      await _tapOn(tester, 'vault-gate-unlock', 'gate-unlock');
      expect(find.byKey(const ValueKey('gate-error')), findsOneWidget);
      await _walked(
        tester,
        'vault-gate-unlock',
        _floors['gate-unlock']!,
        seen,
        as: 'wrong passphrase',
      );
      await _tapOn(tester, 'vault-gate-unlock', 'gate-use-recovery');
      await _walked(
        tester,
        'vault-gate-recover',
        _floors['gate-recover']!,
        seen,
      );
      await _tapOn(tester, 'vault-gate-recover', 'gate-lost-both');
      await _walked(
        tester,
        'vault-gate-keyLost',
        _floors['gate-keyLost']!,
        seen,
      );

      // A vault from a newer app.
      await _gate(
        tester,
        Disk()
          ..raw.text =
              '{"format":"hhos-vault-enc","envelope_version":9,'
              '"vault_id":"x"}\n',
        locale,
      );
      await _walked(
        tester,
        'vault-gate-unreadable',
        _floors['gate-unreadable']!,
        seen,
      );
      expect(seen, isEmpty, reason: seen.join('\n'));
      handle.dispose();
    });

    testWidgets('$name, 320x640, 2×: the gate while another window has the '
        'vault open keeps its button in the semantics tree', (tester) async {
      final handle = tester.ensureSemantics();
      final raw = (await tester.runAsync(in_use.existingVault))!;
      await in_use.start(
        tester,
        raw,
        in_use.FakeLock()..other = true,
        language: name == 'tr' ? LanguageChoice.tr : LanguageChoice.en,
        size: _small,
        textScale: 2.0,
      );
      final seen = <String>{};
      await _walked(tester, 'vault-gate-inUse', _floors['gate-inUse']!, seen);
      expect(seen, isEmpty, reason: seen.join('\n'));
      handle.dispose();
    });

    testWidgets('$name, 320x640, 2×: the passphrase page, empty and with a '
        'field error, keeps every tappable row in the semantics tree', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final (_, _, services) = (await tester.runAsync(encrypted))!;
      await openSettings(
        tester,
        services,
        language: name == 'tr' ? LanguageChoice.tr : LanguageChoice.en,
        textScale: 2.0,
      );
      await openChange(tester);
      final seen = <String>{};
      await _walked(
        tester,
        'screen-change-passphrase',
        _floors['passphrase']!,
        seen,
      );
      // Change with nothing typed: the first field says it is empty (the
      // page shows one field error at a time).
      await _tapOn(tester, 'screen-change-passphrase', 'cp-submit');
      // Q019 review: the walk below is of the page with the error on it.
      await expectFieldError(
        tester,
        'cp-current',
        S(name == 'tr' ? AppLang.tr : AppLang.en).changePassCurrentEmpty,
      );
      await _walked(
        tester,
        'screen-change-passphrase',
        _floors['passphrase']!,
        seen,
        as: 'with errors',
      );
      expect(seen, isEmpty, reason: seen.join('\n'));
      handle.dispose();
    });
  }
}

/// Each new page's floor, set as the Q018 walk's `floors` are: what the
/// page holds today (the lower of EN and TR), 85 % rounded down, at least 1
/// where it has any.
const _floors = <String, Floor>{
  // Seen: 15 controls, 92 labels, 4 headings (DNA file, dbSNP, ClinVar,
  // UniProt and pack cards).
  'genetics': (controls: 12, labels: 78, headings: 3),
  // Seen: 1 control, 28 labels, 3 headings.
  'import-guide': (controls: 1, labels: 23, headings: 2),
  // Seen: 5 controls, 13 labels, 0 headings.
  'import-preview': (controls: 4, labels: 11, headings: 0),
  // Seen: 2 controls, 5 labels, 0 headings.
  'import-summary': (controls: 1, labels: 4, headings: 0),
  // Seen: 5 controls, 7 labels, 1 heading.
  'gate-create': (controls: 4, labels: 5, headings: 1),
  // Seen: 3 controls, 4 labels, 1 heading.
  'gate-recoveryKey': (controls: 2, labels: 3, headings: 1),
  // Seen: 5 controls, 8 labels, 1 heading.
  'gate-confirmKey': (controls: 4, labels: 6, headings: 1),
  // Seen: 5 controls, 6 labels (7 with the wrong passphrase), 1 heading.
  'gate-unlock': (controls: 4, labels: 5, headings: 1),
  // Seen: 7 controls, 8 labels, 1 heading.
  'gate-recover': (controls: 5, labels: 6, headings: 1),
  // Seen: 3 controls, 5 labels, 1 heading.
  'gate-keyLost': (controls: 2, labels: 4, headings: 1),
  // Seen: 1 control, 3 labels, 1 heading.
  'gate-unreadable': (controls: 1, labels: 2, headings: 1),
  // Seen: 1 control, 3 labels, 1 heading.
  'gate-inUse': (controls: 1, labels: 2, headings: 1),
  // Seen: 5 controls, 6 labels (7 with the field error), 0 headings.
  'passphrase': (controls: 4, labels: 5, headings: 0),
};
