// What a screen reader is handed, modelled for widget tests (U053, shared
// since U054): the label of each live-region node that is new or whose
// label changed, checked after every frame, plus the announcements sent on
// the accessibility channel, taken as they arrive. Real screen readers are
// not run. Synthetic data only.
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/data/local/slot_log_sink.dart';

import 'q016_full_store_test.dart' show QuotaSlots, key;

/// What a screen reader is handed between two calls of [said]: the label
/// of each live region that appeared or whose label changed, checked after
/// every frame (a line that goes and comes back between two calls is
/// heard each time it comes back), and each announcement as it arrives.
class Ear {
  Ear(this.tester) {
    _last = _liveRegions();
    tester.takeAnnouncements();
    // After the frame's semantics are sent (the rendering's own frame
    // callback runs first). A frame callback cannot be removed: it stops
    // listening when the test ends.
    tester.binding.addPersistentFrameCallback((_) {
      if (_on) _record();
    });
    addTearDown(() => _on = false);
  }

  final WidgetTester tester;
  bool _on = true;
  late Map<int, String> _last;
  final _live = <String>[];
  final _told = <CapturedAccessibilityAnnouncement>[];

  Map<int, String> _liveRegions() {
    final out = <int, String>{};
    bool visit(SemanticsNode n) {
      final d = n.getSemanticsData();
      if (d.flagsCollection.isLiveRegion) out[n.id] = d.label;
      n.visitChildren(visit);
      return true;
    }

    for (final view in tester.binding.renderViews) {
      final root = view.owner?.semanticsOwner?.rootSemanticsNode;
      if (root != null) visit(root);
    }
    return out;
  }

  void _record() {
    final now = _liveRegions();
    for (final MapEntry(:key, :value) in now.entries) {
      if (value.isNotEmpty && _last[key] != value) _live.add(value);
    }
    _last = now;
    _told.addAll(tester.takeAnnouncements());
  }

  /// (live-region labels read out, announcements) since the last call, in
  /// the order they came.
  (List<String>, List<CapturedAccessibilityAnnouncement>) said() {
    _record();
    final out = (List.of(_live), List.of(_told));
    _live.clear();
    _told.clear();
    return out;
  }
}

/// [words] were said exactly once: by a live region, or (only where the
/// platform takes announcements) by one announcement, never both.
void expectSaidOnce(
  (List<String>, List<CapturedAccessibilityAnnouncement>) heard,
  String words, {
  required bool viaAnnounce,
  required String why,
}) {
  final (live, told) = heard;
  final byLive = live.where((l) => l.contains(words)).length;
  final byTold = told.where((a) => a.message == words).toList();
  if (viaAnnounce) {
    expect(byLive, 0, reason: '$why: live region too: $live');
    expect(byTold, hasLength(1), reason: '$why: announcements $told');
    expect(byTold.single.textDirection, TextDirection.ltr, reason: why);
    expect(byTold.single.assertiveness, Assertiveness.polite, reason: why);
  } else {
    expect(byLive, 1, reason: '$why: live regions read out $live');
    expect(byTold, isEmpty, reason: '$why: announced too');
  }
  expect(told.where((a) => a.message != words), isEmpty, reason: why);
}

void expectNotSaid(
  (List<String>, List<CapturedAccessibilityAnnouncement>) heard,
  String words,
  String why,
) {
  final (live, told) = heard;
  expect(live.where((l) => l.contains(words)), isEmpty, reason: why);
  expect(told.where((a) => a.message.contains(words)), isEmpty, reason: why);
}

/// A live region with [words] is in the semantics tree, not hidden (inside
/// the view as the semantics see it): what a screen reader can reach.
/// U056: after the "Saving stopped" banner shrank the page, a line on
/// screen was left out of the tree with an old clip.
void expectInSemantics(WidgetTester tester, String words, String why) {
  final found = <SemanticsData>[];
  bool visit(SemanticsNode n) {
    final d = n.getSemanticsData();
    if (d.flagsCollection.isLiveRegion &&
        d.label.contains(words) &&
        !n.isInvisible) {
      found.add(d);
    }
    n.visitChildren(visit);
    return true;
  }

  for (final view in tester.binding.renderViews) {
    final root = view.owner?.semanticsOwner?.rootSemanticsNode;
    if (root != null) visit(root);
  }
  expect(found, hasLength(1), reason: '$why: in the semantics tree');
  expect(found.single.flagsCollection.isHidden, isFalse, reason: why);
}

/// Whether the platform takes announcements (set either way: the test
/// host's own default is that it does).
void announcing(WidgetTester tester, bool on) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(supportsAnnounce: on);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

/// The browser store, answering each write [delay] later: a save that
/// takes frames, as a vault's does, so the import shows "Saving…" (and
/// no notice) between two refusals.
class SlowSink implements LogSink, BatchLogSink {
  SlowSink(QuotaSlots slots) : _inner = SlotLogSink(slots, key);

  static const delay = Duration(milliseconds: 50);
  final SlotLogSink _inner;

  @override
  Future<String?> read() => _inner.read();

  @override
  Future<void> create(String text) => _inner.create(text);

  @override
  Future<void> appendLine(String line) => appendLines([line]);

  @override
  Future<void> appendLines(List<String> lines) async {
    await Future<void>.delayed(delay);
    await _inner.appendLines(lines);
  }
}
