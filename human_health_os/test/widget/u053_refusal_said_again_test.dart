// U053 (Q016 review F-5): a refused save that repeats the same words was
// not read out again. The line is a live region, and a screen reader is
// given a live region only when it is new or its words change, so the
// second identical refusal was silent (TalkBack, VoiceOver, NVDA). Each
// refusal is now said exactly once per press: the first by the live
// region, a repeat by an announcement where the platform takes them (on
// iOS a second later, so the double tap and the scroll do not cut it
// off), else by a fresh live region; success says no refusal. A line that
// only repeats an error on a field is not said again (the field takes
// focus).
//
// What a screen reader is given is modelled from the semantics tree the
// way the engines decide it (a live-region node that is new, or whose
// label changed, is read out), checked after every frame, plus the
// announcements sent on the accessibility channel, taken as they arrive.
// Real screen readers were not run. Seven sheets and the import page, EN
// and TR, with and without platform announcements, at 320x640 1×.
// Synthetic data only.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/bootstrap.dart' show servicesFor;
import 'package:human_health_os/src/core/capabilities.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/data/local/slot_log_sink.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart'
    show StorageDurability;
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';
import 'package:human_health_os/src/presentation/widgets/sheet_parts.dart'
    show InViewWhenShown, iosAnnounceDelay;

import 'f005s2_web_restore_test.dart' show FakePicker;
import 'f007_measurements_test.dart' show dev;
import 'i001_import_screen_test.dart' show choose, host, small, tap;
import 'q016_full_store_test.dart'
    show QuotaSlots, browserRepo, key, plain, recordCount, startApp;
import 'u052_review_medications_test.dart' show doseSheet, planSheet, seed;
import 'u052_screen_save_states_test.dart' show byKey, pressSave, sheets;

/// What a screen reader is handed between two calls of [said]: the label
/// of each live region that appeared or whose label changed, checked after
/// every frame (a line that goes and comes back between two calls is
/// heard each time it comes back), and each announcement as it arrives.
class Listener {
  Listener(this.tester) {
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

void main() {
  const langs = [
    (LanguageChoice.en, AppLang.en, Locale('en')),
    (LanguageChoice.tr, AppLang.tr, Locale('tr')),
  ];
  // Android takes no announcements (a fresh live region); iOS and web do.
  const modes = [(false, 'fresh live region'), (true, 'announcement')];
  // The Medications plan and dose sheets need an item first.
  final all = [
    for (final sheet in sheets) (sheet, false),
    (planSheet, true),
    (doseSheet, true),
  ];

  for (final (choice, lang, _) in langs) {
    final s = S(lang);
    final refusal = s.inputError('VAULT_WRITE_FAILED');
    for (final (viaAnnounce, how) in modes) {
      for (final (sheet, seeded) in all) {
        testWidgets('${sheet.name} ${lang.name} ($how): the same refusal '
            'twice is said twice, once each; saving says no refusal', (
          tester,
        ) async {
          final semantics = tester.ensureSemantics();
          announcing(tester, viaAnnounce);
          final slots = QuotaSlots();
          final repo = await startApp(
            tester,
            slots,
            language: choice,
            textScale: 1,
          );
          if (seeded) await seed(tester);
          final before = await recordCount(repo);
          await sheet.open(tester);
          await sheet.fill(tester);
          slots.fill();
          final ear = Listener(tester);

          await pressSave(tester, sheet.save);
          await tester.pump();
          expect(tester.widget<Text>(byKey(sheet.error)).data, refusal);
          expectSaidOnce(
            ear.said(),
            refusal,
            viaAnnounce: false,
            why: '${sheet.name}: first refusal, by its live region',
          );

          await pressSave(tester, sheet.save);
          await tester.pump();
          expect(tester.widget<Text>(byKey(sheet.error)).data, refusal);
          expectSaidOnce(
            ear.said(),
            refusal,
            viaAnnounce: viaAnnounce,
            why: '${sheet.name}: the same refusal again',
          );
          await tester.pump();
          expectNotSaid(ear.said(), refusal, '${sheet.name}: said only once');

          slots.quota = null;
          await pressSave(tester, sheet.save);
          await tester.pumpAndSettle();
          expect(byKey(sheet.error), findsNothing, reason: 'saved, closed');
          expect(await recordCount(repo), before + 1);
          expectNotSaid(ear.said(), refusal, '${sheet.name}: after saving');
          await tester.pumpWidget(const SizedBox());
          semantics.dispose();
        });
      }
    }
  }

  final en = S(AppLang.en);
  final refusalA = en.inputError('VAULT_WRITE_FAILED');
  final refusalB = en.inputError('VAULT_LOCKED');
  final activity = sheets.firstWhere((s) => s.name == 'activity');
  final nutrition = sheets.firstWhere((s) => s.name == 'nutrition');
  for (final (viaAnnounce, how) in modes) {
    testWidgets('activity en ($how): refusal A, then a different refusal B, '
        'is heard once each, by the live region', (tester) async {
      final semantics = tester.ensureSemantics();
      announcing(tester, viaAnnounce);
      final slots = QuotaSlots();
      final repo = await startApp(
        tester,
        slots,
        language: LanguageChoice.en,
        textScale: 1,
      );
      await activity.open(tester);
      await activity.fill(tester);
      slots.fill();
      final ear = Listener(tester);

      await pressSave(tester, activity.save);
      await tester.pump();
      expectSaidOnce(ear.said(), refusalA, viaAnnounce: false, why: 'A');

      repo.lock('VAULT_LOCKED');
      await pressSave(tester, activity.save);
      await tester.pump();
      expect(tester.widget<Text>(byKey(activity.error)).data, refusalB);
      final heard = ear.said();
      expectSaidOnce(heard, refusalB, viaAnnounce: false, why: 'B');
      expectNotSaid(heard, refusalA, 'A is not said again with B');
      await tester.pump(const Duration(seconds: 2));
      expectNotSaid(ear.said(), refusalB, 'B said only once');
      await tester.pumpWidget(const SizedBox());
      semantics.dispose();
    });

    testWidgets('nutrition en ($how): an error on a field (the line not '
        'active) pressed twice is not said again by the line', (tester) async {
      final semantics = tester.ensureSemantics();
      announcing(tester, viaAnnounce);
      await startApp(
        tester,
        QuotaSlots(),
        language: LanguageChoice.en,
        textScale: 1,
      );
      await nutrition.open(tester);
      // "What" left empty: the error names that field, which takes focus.
      final words = en.inputError('EMPTY');
      await pressSave(tester, nutrition.save);
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(byKey(nutrition.error)).data, words);
      final line = find.ancestor(
        of: byKey(nutrition.error),
        matching: find.byType(InViewWhenShown),
      );
      expect(tester.widget<InViewWhenShown>(line).active, isFalse);
      final ear = Listener(tester);

      await pressSave(tester, nutrition.save);
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(byKey(nutrition.error)).data, words);
      expect(tester.widget<InViewWhenShown>(line).active, isFalse);
      final heard = ear.said();
      expectNotSaid(heard, words, 'a field error: not said again');
      expect(heard.$2, isEmpty, reason: 'nothing announced');
      await tester.pumpWidget(const SizedBox());
      semantics.dispose();
    });
  }

  testWidgets('activity en (announcement, iOS): a repeat is announced '
      '${iosAnnounceDelay.inMilliseconds} ms later, once, for the newest '
      'press only; never after new words or once the line is gone', (
    tester,
  ) async {
    expect(defaultTargetPlatform, TargetPlatform.iOS);
    final semantics = tester.ensureSemantics();
    announcing(tester, true);
    final slots = QuotaSlots();
    final repo = await startApp(
      tester,
      slots,
      language: LanguageChoice.en,
      textScale: 1,
    );
    await activity.open(tester);
    await activity.fill(tester);
    slots.fill();
    final ear = Listener(tester);
    const part = Duration(milliseconds: 600);

    await pressSave(tester, activity.save);
    await tester.pump();
    expectSaidOnce(ear.said(), refusalA, viaAnnounce: false, why: 'first');

    // The repeat waits: nothing in the frame of the press.
    await pressSave(tester, activity.save);
    await tester.pump();
    expectNotSaid(ear.said(), refusalA, 'not in the frame of the press');
    await tester.pump(part);
    expectNotSaid(ear.said(), refusalA, 'not before the delay');

    // A newer press restarts the wait: the earlier one is cancelled.
    await pressSave(tester, activity.save);
    await tester.pump(part);
    expectNotSaid(ear.said(), refusalA, 'the earlier wait was cancelled');
    await tester.pump(iosAnnounceDelay - part);
    expectSaidOnce(
      ear.said(),
      refusalA,
      viaAnnounce: true,
      why: 'the newest press, a second after it',
    );
    await tester.pump(const Duration(seconds: 2));
    expectNotSaid(ear.said(), refusalA, 'said only once');

    // New words before the second is up: the repeat is not sent.
    await pressSave(tester, activity.save);
    await tester.pump();
    repo.lock('VAULT_LOCKED');
    await pressSave(tester, activity.save);
    await tester.pump();
    expectSaidOnce(ear.said(), refusalB, viaAnnounce: false, why: 'B');
    await tester.pump(const Duration(seconds: 2));
    final later = ear.said();
    expectNotSaid(later, refusalA, 'A not sent once the words changed');
    expect(later.$2, isEmpty, reason: 'nothing announced');

    // The line goes before the second is up: nothing is sent, and no
    // timer is left (the test fails on a pending timer).
    await pressSave(tester, activity.save);
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
    expect(ear.said().$2, isEmpty, reason: 'gone: nothing announced');
    semantics.dispose();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  const file =
      'date,kind,value,unit\n'
      '2025-11-30 07:45,Body weight,72.4,kg\n'
      '2025-11-30 07:50,Blood pressure,128/82,mmHg\n';

  /// The import page on [repo], at its preview.
  Future<void> openImport(
    WidgetTester tester,
    LogRepository repo,
    Locale locale,
  ) async {
    final services = (await tester.runAsync(() async {
      await repo.open();
      return servicesFor(
        dev,
        HostPlatform.linux,
        repo,
        backupPicker: FakePicker(file, 'u053-synthetic.csv'),
      );
    }))!;
    await tester.pumpWidget(host(services, locale: locale));
    await tap(tester, 'open-import');
    await choose(tester);
  }

  String shown(WidgetTester tester) {
    final t = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('import-notice'), skipOffstage: false),
        matching: find.byType(Text, skipOffstage: false),
        skipOffstage: false,
      ),
    );
    return plain(t.data ?? t.textSpan!.toPlainText());
  }

  for (final (_, lang, locale) in langs) {
    final s = S(lang);
    final refusal = s.fileImportNothingSaved(2, 'VAULT_WRITE_FAILED');
    final saving = s.fileImportSaving;

    // A save that takes frames (a vault's): "Saving…" takes the notice's
    // place, so each refusal is a new node, read out by its live region.
    // So it was before U053 too; U053 adds nothing here.
    for (final (viaAnnounce, how) in modes) {
      testWidgets('import ${lang.name} ($how, a save that takes frames): '
          '"Nothing was saved", "Saving…", "Nothing was saved" is heard once '
          'each; adding says no refusal', (tester) async {
        final semantics = tester.ensureSemantics();
        announcing(tester, viaAnnounce);
        small(tester);
        final slots = QuotaSlots();
        final repo = LogRepository(
          sink: SlowSink(slots),
          durability: StorageDurability.browserStorage,
          location: 'browser storage ($key)',
        );
        await openImport(tester, repo, locale);
        slots.fill();
        final ear = Listener(tester);

        Future<void> add() async {
          final confirm = byKey('import-confirm');
          await tester.ensureVisible(confirm);
          await tester.pump();
          await tester.tap(confirm);
          await tester.pump();
          expect(
            tester.widget<Text>(byKey('import-working')).data,
            saving,
            reason: 'saving, no notice',
          );
          expect(byKey('import-notice'), findsNothing);
          await tester.pump(SlowSink.delay);
          await tester.pumpAndSettle();
        }

        for (final press in ['first', 'second']) {
          await add();
          expect(shown(tester), refusal);
          final heard = ear.said();
          expectSaidOnce(
            heard,
            refusal,
            viaAnnounce: false,
            why: 'import: $press refusal, by a new live region',
          );
          final (live, _) = heard;
          final at = live.indexWhere((l) => l.contains(saving));
          expect(at, isNonNegative, reason: '$press: "Saving…" heard: $live');
          expect(
            live.indexWhere((l) => l.contains(refusal)),
            greaterThan(at),
            reason: '$press: the refusal after "Saving…"',
          );
        }

        slots.quota = null;
        await add();
        expect(find.text(s.fileImportSummary(2, 0)), findsOneWidget);
        expect(await recordCount(repo), 2);
        expectNotSaid(ear.said(), refusal, 'import: after adding');
        await tester.pumpWidget(const SizedBox());
        semantics.dispose();
      });
    }

    // Development browser storage refuses before the next frame
    // (`localStorage.setItem` throws at once), so the notice stays and its
    // words do not change: the repeat is announced. The browser takes
    // announcements, so only that path is real here.
    testWidgets('import ${lang.name} (announcement, a store that refuses '
        'before the next frame): "Nothing was saved" after Add twice is said '
        'twice, once each; adding says no refusal', (tester) async {
      final semantics = tester.ensureSemantics();
      announcing(tester, true);
      small(tester);
      final slots = QuotaSlots();
      final repo = browserRepo(slots);
      await openImport(tester, repo, locale);
      slots.fill();
      final ear = Listener(tester);

      await tap(tester, 'import-confirm');
      expect(shown(tester), refusal);
      expectSaidOnce(
        ear.said(),
        refusal,
        viaAnnounce: false,
        why: 'import: first refusal, by its live region',
      );

      await tap(tester, 'import-confirm');
      expect(shown(tester), refusal);
      final heard = ear.said();
      expectSaidOnce(
        heard,
        refusal,
        viaAnnounce: true,
        why: 'import: the same refusal again',
      );
      expect(
        heard.$1.where((l) => l.contains(saving)),
        isEmpty,
        reason: 'no frame of "Saving…"',
      );

      slots.quota = null;
      await tap(tester, 'import-confirm');
      expect(find.text(s.fileImportSummary(2, 0)), findsOneWidget);
      expect(await recordCount(repo), 2);
      expectNotSaid(ear.said(), refusal, 'import: after adding');
      await tester.pumpWidget(const SizedBox());
      semantics.dispose();
    });
  }
}
