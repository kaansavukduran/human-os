// P001 (U047 review R-2): the Genetics page builds its rsID lookups once
// per loaded file, never per rebuild. A page turn, a parent frame or a
// search keystroke reads the same index; only a changed query walks the
// variants again, once. Counted through VariantIndex's counters, never by
// time. SYNTHETIC genome with invented rsIDs, generated here.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/domain/genetics/raw_genome.dart';
import 'package:human_health_os/src/features/genetics/variant_index.dart';

import 'g001_genetics_test.dart' show FakePicker, reveal;
import 'p001_genetics_rebuild_cost_test.dart'
    show pumpGenetics, servicesWith, syntheticGenome;

Future<void> load(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('genetics-choose')));
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

Future<void> toTop(WidgetTester tester) async {
  await tester.drag(
    find.byKey(const ValueKey('screen-genetics')),
    const Offset(0, 100000),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final locale in const [Locale('en'), Locale('tr')]) {
    testWidgets('${locale.languageCode}: one index per loaded file; '
        'rebuilds, page turns and a repeated query build none', (tester) async {
      final file = parseRawGenome(syntheticGenome(3000));
      final picker = FakePicker([
        ('p001-a.txt', Uint8List(0)),
        ('p001-b.txt', Uint8List(0)),
      ]);
      final services = await servicesWith(tester, picker);
      final rebuild = await pumpGenetics(
        tester,
        services,
        (_) => file,
        locale: locale,
      );
      final built = VariantIndex.builds;
      final searched = VariantIndex.searches;

      await load(tester);
      expect(
        find.byKey(const ValueKey('genetics-loaded-from')),
        findsOneWidget,
      );
      expect(VariantIndex.builds, built + 1, reason: 'one index for the file');

      // Ten unrelated frames: the page's build runs each time.
      for (var i = 0; i < 10; i++) {
        rebuild();
        await tester.pump();
      }
      expect(VariantIndex.builds, built + 1, reason: 'no index per rebuild');

      // A page turn.
      final next = find.byKey(const ValueKey('genetics-next'));
      await reveal(tester, next);
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(find.textContaining('51–100'), findsOne);
      expect(VariantIndex.builds, built + 1);

      // A query walks the variants once; frames after it reuse its rows.
      final search = find.byKey(const ValueKey('genetics-search'));
      await toTop(tester);
      await reveal(tester, search);
      await tester.enterText(search, 'rs90000012');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('variant-rs900000120-121')), findsOne);
      expect(VariantIndex.searches, searched + 1);
      for (var i = 0; i < 10; i++) {
        rebuild();
        await tester.pump();
      }
      expect(VariantIndex.searches, searched + 1, reason: 'rows are kept');
      // A new query is new work, once.
      await tester.enterText(search, 'rs900000123');
      await tester.pumpAndSettle();
      expect(VariantIndex.searches, searched + 2);
      expect(VariantIndex.builds, built + 1, reason: 'a keystroke builds none');

      // Another file: one more index.
      await toTop(tester);
      await load(tester);
      expect(VariantIndex.builds, built + 2);
      for (var i = 0; i < 5; i++) {
        rebuild();
        await tester.pump();
      }
      expect(VariantIndex.builds, built + 2);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
