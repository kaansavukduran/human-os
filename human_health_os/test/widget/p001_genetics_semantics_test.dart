// P001 (U047 review, screen-reader note): since U047 the Genetics page is
// a CustomScrollView, which, unlike the ListView before it, told a screen
// reader no list size. The page's variant rows are now the list's items:
// the scroll view reports how many rows this page shows, each row its
// place among them, and no other box (a heading, a button, a card) is
// counted. EN and TR. SYNTHETIC genome with invented rsIDs.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/domain/genetics/raw_genome.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'g001_genetics_test.dart' show FakePicker, reveal;
import 'p001_genetics_index_once_test.dart' show load, toTop;
import 'p001_genetics_rebuild_cost_test.dart'
    show pumpGenetics, servicesWith, syntheticGenome;

List<SemanticsNode> allNodes(WidgetTester tester) {
  final out = <SemanticsNode>[];
  void walk(SemanticsNode n) {
    out.add(n);
    n.visitChildren((c) {
      walk(c);
      return true;
    });
  }

  final owner = tester.binding.renderViews.first.owner!.semanticsOwner!;
  walk(owner.rootSemanticsNode!);
  return out;
}

/// The Genetics list's node: the one that reports a child count.
SemanticsData listNode(WidgetTester tester) {
  final withCount = [
    for (final n in allNodes(tester))
      if (n.getSemanticsData().scrollChildCount != null) n.getSemanticsData(),
  ];
  expect(withCount, hasLength(1), reason: 'the Genetics list has a size');
  return withCount.single;
}

/// The index each spoken label has in its list, for every indexed node.
Map<String, int> indexed(WidgetTester tester) => {
  for (final n in allNodes(tester))
    if (n.indexInParent != null) n.label: n.indexInParent!,
};

void main() {
  for (final (locale, lang) in const [
    (Locale('en'), AppLang.en),
    (Locale('tr'), AppLang.tr),
  ]) {
    testWidgets('${lang.name}: the variant list tells a screen reader its '
        'size and each row its place', (tester) async {
      final handle = tester.ensureSemantics();
      final s = S(lang);
      final file = parseRawGenome(syntheticGenome(3000));
      final picker = FakePicker([('p001-sem.txt', Uint8List(0))]);
      final services = await servicesWith(tester, picker);
      await pumpGenetics(
        tester,
        services,
        (_) => file,
        locale: locale,
        size: const Size(800, 3000),
      );
      // No file: no list to count.
      expect(
        allNodes(tester)
            .where((n) => n.getSemanticsData().scrollChildCount != null),
        isEmpty,
      );

      await load(tester);
      expect(listNode(tester).scrollChildCount, 50);
      String spoken(Variant v) =>
          s.geneticsRowSpoken(v.rsid, v.chromosome, v.position, v.call);
      final rows = file.variants;
      var places = indexed(tester);
      expect(places[spoken(rows[0])], 0);
      expect(places[spoken(rows[1])], 1);
      expect(places[spoken(rows[2])], 2);
      // Only rows are counted: every indexed node is a variant row.
      final rowLabels = {for (final v in rows.take(50)) spoken(v)};
      expect(places.keys.every(rowLabels.contains), isTrue);
      expect(places, isNotEmpty);

      // The second page counts from its own first row.
      await reveal(tester, find.byKey(const ValueKey('genetics-next')));
      await tester.tap(find.byKey(const ValueKey('genetics-next')));
      await tester.pumpAndSettle();
      await toTop(tester);
      await reveal(tester, find.byKey(const ValueKey('genetics-search')));
      expect(listNode(tester).scrollChildCount, 50);
      places = indexed(tester);
      expect(places[spoken(rows[50])], 0);

      // A search of ten rows: a list of ten.
      await tester.enterText(
        find.byKey(const ValueKey('genetics-search')),
        'rs90000012',
      );
      await tester.pumpAndSettle();
      expect(listNode(tester).scrollChildCount, 10);
      places = indexed(tester);
      expect(places[spoken(rows[120])], 0);
      expect(places[spoken(rows[129])], 9);

      await tester.pumpWidget(const SizedBox());
      handle.dispose();
    });
  }
}
