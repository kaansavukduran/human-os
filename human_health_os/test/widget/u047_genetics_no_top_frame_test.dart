// U047 (Q010 review, finding 1a): when a DNA file is read while neither
// the line naming it nor the buttons above it are built (the person has
// scrolled far down the previous file's list), the page used to jump to its
// top, paint one frame there, then jump to the buttons. Now the list lays
// out its whole length for one frame at its old offset and then jumps once:
// no frame of the page's top is painted. EN and TR, 1× and 2× text,
// 320x640. The file is SYNTHETIC: invented ids, not a person's data.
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

/// Hands out the same synthetic file; a pick waits for [gate] while set
/// (the system dialog still open).
class GatedPicker extends FakePicker {
  GatedPicker(List<int> bytes) : _bytes = bytes, super(const []);

  final List<int> _bytes;
  Completer<void>? gate;

  @override
  Future<PickedGenomeFile?> pick({required String title}) async {
    picks++;
    final g = gate;
    if (g != null) await g.future;
    return PickedGenomeFile(
      name: 'u047-synthetic-$picks.txt',
      read: () async => Uint8List.fromList(_bytes),
    );
  }
}

Finder byKey(String k) => find.byKey(ValueKey(k));

/// Pumps (with real time for the parse isolate) until the file is read
/// and the page is still; at most [max] frames.
Future<void> frames(WidgetTester tester, {int max = 200}) async {
  var quiet = 0;
  for (var i = 0; i < max && quiet < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
    final busy = find.byType(CircularProgressIndicator).evaluate().isNotEmpty;
    quiet = !busy && !tester.binding.hasScheduledFrame ? quiet + 1 : 0;
  }
}

/// A line of text on screen: its words and where it is drawn.
typedef Seen = ({String text, double y});

/// The paragraphs fully inside the window below the 56 dp top bar.
List<Seen> onScreen(double bottom) => [
  for (final e in find.byType(RichText).evaluate())
    if (e.renderObject case final RenderParagraph p
        when p.attached && p.hasSize)
      if (p.localToGlobal(Offset.zero).dy case final y
          when y >= 56 && y + p.size.height <= bottom)
        (text: p.text.toPlainText(), y: y),
];

void main() {
  // One entry per painted frame while recording (read after the frame's
  // paint, before its post-frame callbacks): the list's offset, and
  // whether the [sentinel] line is still drawn where it was.
  final painted = <({double px, bool oldPlace})>[];
  ScrollableState? watched;
  Seen? sentinel;
  var callbackAdded = false;

  for (final locale in const [Locale('en'), Locale('tr')]) {
    for (final textScale in [1.0, 2.0]) {
      testWidgets('${locale.languageCode}, 320x640, ${textScale}x text: a '
          'file read far down the list never paints the page top first', (
        tester,
      ) async {
        if (!callbackAdded) {
          callbackAdded = true;
          SchedulerBinding.instance.addPersistentFrameCallback((_) {
            final w = watched;
            final s = sentinel;
            if (w == null || !w.mounted || s == null) return;
            painted.add((
              px: w.position.pixels,
              oldPlace: onScreen(640)
                  .any((l) => l.text == s.text && (l.y - s.y).abs() < 1),
            ));
          });
        }
        addTearDown(() {
          watched = null;
          sentinel = null;
          painted.clear();
        });
        final picker = GatedPicker(utf8.encode(variantsFile(40)));
        await open(
          tester,
          picker,
          size: const Size(320, 640),
          textScale: textScale,
          locale: locale,
          stayOnToday: true,
        );
        // The tool row in the middle of the small window, then the page
        // (as in the Q010 test).
        final tool = byKey('tool-genetics');
        await tester.runAsync(
          () => Scrollable.ensureVisible(tester.element(tool), alignment: 0.5),
        );
        await tester.pumpAndSettle();
        await tester.tap(tool);
        await settle(tester);
        final list = find
            .descendant(
              of: byKey('screen-genetics'),
              matching: find.byType(Scrollable),
            )
            .first;
        // A first file, read as usual.
        await tap(tester, 'genetics-choose');
        expect(byKey('genetics-loaded-from'), findsOneWidget);

        // Choose again; while the dialog is open, scroll far down.
        picker.gate = Completer<void>();
        await tester.drag(byKey('screen-genetics'), const Offset(0, 100000));
        await tester.pumpAndSettle();
        await tester.ensureVisible(byKey('genetics-choose'));
        await tester.pumpAndSettle();
        await tester.tap(byKey('genetics-choose'));
        await tester.pump();
        // The button's ink splash keeps it built while it runs; let it end.
        for (var i = 0; i < 3; i++) {
          await tester.pump(const Duration(seconds: 1));
        }
        // The reading line wraps at 2× text (it overflowed before U047).
        expect(tester.takeException(), isNull);
        final state = tester.state<ScrollableState>(list);
        // Far down, where the person was reading (no fling left running).
        for (var i = 0; i < 4; i++) {
          state.position.jumpTo(state.position.maxScrollExtent);
          await tester.pump();
        }
        final before = state.position.pixels;
        // The branch under test: neither the line nor the buttons built.
        expect(byKey('genetics-loaded-from'), findsNothing);
        expect(byKey('genetics-choose'), findsNothing);
        expect(before, greaterThan(640));

        // A line of the page far down marks the old place.
        final lines = onScreen(640);
        sentinel = lines.firstWhere(
          (l) => lines.where((m) => m.text == l.text).length == 1,
        );
        watched = state;
        picker.gate!.complete();
        await frames(tester);
        watched = null;

        // The line naming the file is in view, below the top bar.
        final line = byKey('genetics-loaded-from');
        expect(line, findsOneWidget);
        final r = tester.getRect(line);
        expect(r.top, greaterThanOrEqualTo(56), reason: 'top $r');
        expect(r.bottom, lessThanOrEqualTo(640), reason: 'bottom $r');
        // Every painted frame shows the old place unchanged (the list may
        // correct its offset there as it lays out) or the final target:
        // one jump, no frame of the page's top or of any place between.
        final target = state.position.pixels;
        expect(target, greaterThan(0));
        expect(painted, isNotEmpty);
        expect(painted.last.px, target);
        expect(
          painted.where((f) => !f.oldPlace && (f.px - target).abs() > 0.5),
          isEmpty,
          reason:
              'painted: $painted (target $target, before $before, '
              'sentinel $sentinel)',
        );
        expect(tester.takeException(), isNull);
      });
    }
  }
}
