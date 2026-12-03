// U047 independent review: the Genetics jump on a LONG page. With a ClinVar
// file beside the DNA file the page holds hundreds of cards (about 85,000
// dp at 320 dp wide). A new DNA file read while the person is far down
// must bring the line naming it into view without painting the page top
// first (Q010 review 1a), without laying out the whole page (the first
// U047 version raised the cache extent to the whole length: about 2,000
// paragraphs in one frame and "RenderViewport exceeded its maximum number
// of layout cycles"), and in view at the end. All files are SYNTHETIC:
// invented ids and labels, not a person's data.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/features/genetics/genome_file_picker.dart';

import 'g001_genetics_test.dart'
    show FakePicker, open, settle, tap, variantsFile;
import 'u047_genetics_no_top_frame_test.dart'
    show Seen, byKey, frames, onScreen;

/// Hands out [sequence] in turn; a pick waits for [gate] while set.
class SequencePicker extends FakePicker {
  SequencePicker(this.sequence) : super(const []);

  final List<(String, List<int>)> sequence;
  Completer<void>? gate;

  @override
  Future<PickedGenomeFile?> pick({required String title}) async {
    final f = sequence[picks++ % sequence.length];
    final g = gate;
    if (g != null) await g.future;
    return PickedGenomeFile(
      name: f.$1,
      read: () async => Uint8List.fromList(f.$2),
    );
  }
}

/// A synthetic ClinVar summary naming the first [n] ids of [variantsFile].
String syntheticClinVar(int n) {
  const cols = [
    '#AlleleID', 'Type', 'Name', 'GeneID', 'GeneSymbol', 'HGNC_ID', //
    'ClinicalSignificance', 'ClinSigSimple', 'LastEvaluated', //
    'RS# (dbSNP)', 'nsv/esv (dbVar)', 'RCVaccession', 'PhenotypeIDS', //
    'PhenotypeList', 'Origin', 'OriginSimple', 'Assembly', //
    'ChromosomeAccession', 'Chromosome', 'Start', 'Stop', //
    'ReferenceAllele', 'AlternateAllele', 'Cytogenetic', 'ReviewStatus', //
    'NumberSubmitters', 'Guidelines', 'TestedInGTR', 'OtherIDs', //
    'SubmitterCategories', 'VariationID', 'PositionVCF', //
    'ReferenceAlleleVCF', 'AlternateAlleleVCF',
  ];
  final b = StringBuffer('${cols.join('\t')}\n');
  for (var i = 0; i < n; i++) {
    final row = {
      'Type': 'single nucleotide variant',
      'Name': 'SYNTH$i',
      'GeneSymbol': 'SYNGENE${i % 50}',
      'ClinicalSignificance': i.isEven ? 'Pathogenic' : 'Benign',
      'RS# (dbSNP)': '${100000 + i}',
      'PhenotypeList': 'Synthetic condition $i',
      'Assembly': 'GRCh37',
      'Chromosome': '${(i % 22) + 1}',
      'ReviewStatus': 'criteria provided, single submitter',
      'VariationID': '${900000 + i}',
      'PositionVCF': '${i + 1}',
      'ReferenceAlleleVCF': 'A',
      'AlternateAlleleVCF': 'G',
    };
    b.writeln(['$i', for (final c in cols.skip(1)) row[c] ?? '-'].join('\t'));
  }
  return b.toString();
}

void main() {
  final painted = <({double px, bool oldPlace, int laidOut})>[];
  ScrollableState? watched;
  Seen? sentinel;
  var callbackAdded = false;

  for (final textScale in [1.0, 2.0]) {
    testWidgets('320x640, ${textScale}x text, ClinVar cards loaded: a file '
        'read far down a long page jumps once, laying out only what shows', (
      tester,
    ) async {
      if (!callbackAdded) {
        callbackAdded = true;
        SchedulerBinding.instance.addPersistentFrameCallback((_) {
          final w = watched;
          final s = sentinel;
          if (w == null || !w.mounted || s == null) return;
          var laidOut = 0;
          for (final e in find.byType(RichText).evaluate()) {
            if (e.renderObject case final RenderParagraph p
                when p.attached && p.hasSize) {
              laidOut++;
            }
          }
          painted.add((
            px: w.position.pixels,
            oldPlace: onScreen(640)
                .any((l) => l.text == s.text && (l.y - s.y).abs() < 1),
            laidOut: laidOut,
          ));
        });
      }
      addTearDown(() {
        watched = null;
        sentinel = null;
        painted.clear();
      });
      final genome = utf8.encode(variantsFile(3000));
      final picker = SequencePicker([
        ('u047-review-a.txt', genome),
        ('variant_summary.txt', utf8.encode(syntheticClinVar(400))),
        ('u047-review-b.txt', genome),
      ]);
      await open(
        tester,
        picker,
        size: const Size(320, 640),
        textScale: textScale,
        stayOnToday: true,
      );
      final tool = byKey('tool-genetics');
      await tester.runAsync(
        () => Scrollable.ensureVisible(tester.element(tool), alignment: 0.5),
      );
      await tester.pumpAndSettle();
      await tester.tap(tool);
      await settle(tester);
      await tap(tester, 'genetics-choose');
      await settle(tester);
      final list = find
          .descendant(
            of: byKey('screen-genetics'),
            matching: find.byType(Scrollable),
          )
          .first;
      final state = tester.state<ScrollableState>(list);
      // Down the lazy page until the ClinVar button is built.
      final load = byKey('clinvar-load');
      while (load.evaluate().isEmpty &&
          state.position.pixels < state.position.maxScrollExtent) {
        state.position.jumpTo(state.position.pixels + 300);
        await tester.pump();
      }
      await tester.ensureVisible(load);
      await tester.pumpAndSettle();
      await tester.tap(load);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await settle(tester);
      // Choose again from the top; while the dialog is open, go far down.
      state.position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(byKey('genetics-loaded-from'), findsOneWidget);
      expect(picker.picks, 2, reason: 'the DNA file and the ClinVar file');
      await tester.ensureVisible(byKey('genetics-choose'));
      await tester.pumpAndSettle();
      picker.gate = Completer<void>();
      await tester.tap(byKey('genetics-choose'));
      await tester.pump();
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      for (var i = 0; i < 4; i++) {
        state.position.jumpTo(state.position.maxScrollExtent);
        await tester.pump();
      }
      final before = state.position.pixels;
      expect(before, greaterThan(20000), reason: 'a long page');
      final lines = onScreen(640);
      sentinel = lines.firstWhere(
        (l) => lines.where((m) => m.text == l.text).length == 1,
      );
      watched = state;
      picker.gate!.complete();
      // Until the second file is named on screen (it may not be built
      // before the jump), then until the page is still.
      final second = find.textContaining('u047-review-b.txt');
      for (var i = 0; i < 300 && second.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await frames(tester);
      watched = null;

      expect(tester.takeException(), isNull);
      final line = byKey('genetics-loaded-from');
      expect(line, findsOneWidget);
      final r = tester.getRect(line);
      expect(r.top, greaterThanOrEqualTo(56), reason: 'top $r');
      expect(r.bottom, lessThanOrEqualTo(640), reason: 'bottom $r');
      final target = state.position.pixels;
      expect(painted, isNotEmpty);
      expect(painted.last.px, target);
      expect(
        painted.where((f) => !f.oldPlace && (f.px - target).abs() > 0.5),
        isEmpty,
        reason: 'painted: $painted (target $target, before $before)',
      );
      // Only what is near the window is laid out, never the whole page.
      final most = painted
          .map((f) => f.laidOut)
          .reduce((a, b) => a > b ? a : b);
      expect(most, lessThan(400), reason: 'painted: $painted');
    });
  }
}
