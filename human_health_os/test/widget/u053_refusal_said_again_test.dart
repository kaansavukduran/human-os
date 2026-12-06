// U053 (Q016 review F-5): a refused save that repeats the same words was
// not read out again. The line is a live region, and a screen reader is
// given a live region only when it is new or its words change, so the
// second identical refusal was silent (TalkBack, VoiceOver, NVDA). Each
// refusal is now said exactly once per press: the first by the live
// region, a repeat by an announcement where the platform takes them, else
// by a fresh live region; success says no refusal.
//
// What a screen reader is given is modelled from the semantics tree the
// way the engines decide it (a live-region node that is new, or whose
// label changed, is read out) plus the announcements sent on the
// accessibility channel (`takeAnnouncements`). Real screen readers were
// not run. Five sheets and the import page, EN and TR, with and without
// platform announcements, at 320x640 1×. Synthetic data only.
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/bootstrap.dart' show servicesFor;
import 'package:human_health_os/src/core/capabilities.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f005s2_web_restore_test.dart' show FakePicker;
import 'f007_measurements_test.dart' show dev;
import 'i001_import_screen_test.dart' show choose, host, small, tap;
import 'q016_full_store_test.dart'
    show QuotaSlots, browserRepo, plain, recordCount, startApp;
import 'u052_screen_save_states_test.dart' show byKey, pressSave, sheets;

/// What a screen reader is handed between two calls of [said]: the label
/// of each live region that appeared or whose label changed, and each
/// announcement.
class Listener {
  Listener(this.tester) {
    _live = _liveRegions();
    tester.takeAnnouncements();
  }

  final WidgetTester tester;
  late Map<int, String> _live;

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

  /// (live-region labels read out, announcements) since the last call.
  (List<String>, List<CapturedAccessibilityAnnouncement>) said() {
    final now = _liveRegions();
    final live = [
      for (final MapEntry(:key, :value) in now.entries)
        if (value.isNotEmpty && _live[key] != value) value,
    ];
    _live = now;
    return (live, tester.takeAnnouncements());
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

void main() {
  const langs = [
    (LanguageChoice.en, AppLang.en, Locale('en')),
    (LanguageChoice.tr, AppLang.tr, Locale('tr')),
  ];
  // Android takes no announcements (a fresh live region); iOS and web do.
  const modes = [(false, 'fresh live region'), (true, 'announcement')];

  for (final (choice, lang, _) in langs) {
    final s = S(lang);
    final refusal = s.inputError('VAULT_WRITE_FAILED');
    for (final (viaAnnounce, how) in modes) {
      for (final sheet in sheets) {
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
          expect(await recordCount(repo), 1);
          expectNotSaid(ear.said(), refusal, '${sheet.name}: after saving');
          await tester.pumpWidget(const SizedBox());
          semantics.dispose();
        });
      }
    }
  }

  const file =
      'date,kind,value,unit\n'
      '2025-11-30 07:45,Body weight,72.4,kg\n'
      '2025-11-30 07:50,Blood pressure,128/82,mmHg\n';
  for (final (_, lang, locale) in langs) {
    final s = S(lang);
    final refusal = s.fileImportNothingSaved(2, 'VAULT_WRITE_FAILED');
    for (final (viaAnnounce, how) in modes) {
      testWidgets('import ${lang.name} ($how): "Nothing was saved" after '
          'Add twice is said twice, once each; adding says no refusal', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        announcing(tester, viaAnnounce);
        small(tester);
        final slots = QuotaSlots();
        final repo = browserRepo(slots);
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
        slots.fill();
        final ear = Listener(tester);

        String shown() {
          final t = tester.widget<Text>(
            find.descendant(
              of: find.byKey(
                const ValueKey('import-notice'),
                skipOffstage: false,
              ),
              matching: find.byType(Text, skipOffstage: false),
              skipOffstage: false,
            ),
          );
          return plain(t.data ?? t.textSpan!.toPlainText());
        }

        await tap(tester, 'import-confirm');
        expect(shown(), refusal);
        expectSaidOnce(
          ear.said(),
          refusal,
          viaAnnounce: false,
          why: 'import: first refusal, by its live region',
        );

        await tap(tester, 'import-confirm');
        expect(shown(), refusal);
        expectSaidOnce(
          ear.said(),
          refusal,
          viaAnnounce: viaAnnounce,
          why: 'import: the same refusal again',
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
}
