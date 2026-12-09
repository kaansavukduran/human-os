// U063@v0.32: UI follow-ups to U062 (reports/ui/U063_REPORT.md): plain
// words for the restore check and the automatic "not saved" fallbacks
// (D11 and the review's note), and Measurements as a card on Today (D12).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/domain/ports/storage_status.dart';
import 'package:human_health_os/src/domain/records/health_record.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'f007_measurements_test.dart' show settle;
import 'u005_settings_test.dart' show launchWith;

void main() {
  const en = S(AppLang.en);
  const tr = S(AppLang.tr);

  // D11: the restore preview, the check line and the refusal named the
  // check by its technical name.
  test('restore preview, check and refusal lines say what the check means, '
      'without "checksum"', () {
    for (final s in const [en, tr]) {
      final lines = [
        s.restorePreview('b.json', 3, 1, 'today', '0.3.0'),
        s.backupChecked(3, 1, 'today'),
        s.backupCheckedEncrypted(3, 'today'),
        s.backupError('DIGEST_MISMATCH'),
        s.backupError('DIGEST_MISMATCH', null, true),
        s.importPreview(
          name: 'b.json',
          export: false,
          records: 3,
          profiles: 1,
          made: null,
          version: null,
        ),
        s.importPreview(
          name: 'e.json',
          export: true,
          records: 3,
          profiles: 1,
          made: null,
          version: null,
        ),
        s.browserRestoreExplain,
      ];
      for (final t in lines) {
        expect(t.toLowerCase(), isNot(contains('checksum')), reason: t);
        expect(t, isNot(contains('sağlama')), reason: t);
      }
    }
    // The help text and the preview use the same words for the same check.
    expect(en.browserRestoreExplain, contains('whole and not damaged'));
    expect(en.backupChecked(3, 1, 'x'), contains('whole and not damaged'));
    expect(tr.browserRestoreExplain, contains('eksiksiz ve bozulmamış'));
    expect(tr.backupChecked(3, 1, 'x'), contains('eksiksiz ve bozulmamış'));
    // U063 review: the digest covers the backup's content, not its
    // manifest (the date and app version shown beside it), so every line
    // says the content is whole, never the whole file.
    for (final s in const [en, tr]) {
      for (final t in [
        s.restorePreview('b.json', 3, 1, 'today', '0.3.0'),
        s.backupChecked(3, 1, 'today'),
        s.backupCheckedEncrypted(3, 'today'),
        s.importPreview(
          name: 'b.json',
          export: false,
          records: 3,
          profiles: 1,
          made: null,
          version: null,
        ),
        s.browserRestoreExplain,
      ]) {
        expect(
          t,
          contains(
            s.lang == AppLang.en
                ? 'content is whole and not damaged'
                : 'çeriği eksiksiz ve bozulmamış', // İçeriği or içeriği
          ),
          reason: t,
        );
        expect(t, isNot(contains('file is whole')), reason: t);
        expect(t, isNot(contains('Dosya eksiksiz')), reason: t);
      }
    }
    expect(
      en.backupError('DIGEST_MISMATCH'),
      'This backup is damaged: part of the file is missing or was changed '
      'after it was made. Nothing was changed.',
    );
    expect(
      tr.backupError('DIGEST_MISMATCH'),
      'Bu yedek bozuk: dosyanın bir kısmı eksik ya da yedek alındıktan sonra '
      'değiştirilmiş. Hiçbir şey değişmedi.',
    );
  });

  // U062 review: the automatic fallbacks (saved data unreadable, or written
  // by a newer version) said "New entries are kept in memory only".
  test('the automatic fallbacks say entries are not saved and last until '
      'Human OS closes, without "memory"', () {
    for (final detail in [
      'VAULT_NEWER',
      'RECORD_SCHEMA_NEWER',
      'ENVELOPE_NEWER',
      'VAULT_READ_FAILED',
    ]) {
      final e = en.storageNotice(
        StorageReason.vaultUnreadable,
        detail: detail,
        profile: 'staging',
      )!;
      final t = tr.storageNotice(
        StorageReason.vaultUnreadable,
        detail: detail,
        profile: 'staging',
      )!;
      expect(e, isNot(contains('memory')), reason: e);
      expect(t, isNot(contains('bellek')), reason: t);
      expect(
        e,
        contains('entries are not saved: they last only until Human OS closes'),
        reason: e,
      );
      expect(
        t,
        contains(
          'yazdıkların kaydedilmez: yalnız Human OS kapanana kadar '
          'kalır',
        ),
        reason: t,
      );
      // Nothing on disk changed, in every case.
      expect(e, contains('Nothing was changed on disk'));
      expect(t, contains('Diskte hiçbir şey değiştirilmedi'));
    }
  });

  // D12: Measurements was a plain section between the weight card and
  // the check-in cards.
  for (final width in [360.0, 1440.0]) {
    testWidgets('${width.toInt()} px: Measurements is a card like weight, '
        'with the same edges, inside padding and a heading', (tester) async {
      await launchWith(tester);
      tester.view.physicalSize = Size(width, 3200);
      await tester.pump();
      await settle(tester);
      expect(tester.takeException(), isNull);

      final card = find.byKey(const ValueKey('measurements-card'));
      expect(tester.widget(card), isA<Card>());
      expect((tester.widget(card) as Card).semanticContainer, isFalse);
      final weight = find.byKey(const ValueKey('weight-card'));
      final m = tester.getRect(card);
      final w = tester.getRect(weight);
      expect(m.left, w.left);
      expect(m.width, w.width);

      // The heading sits 20 in from the card's edge, as weight's does.
      final heading = find.descendant(
        of: card,
        matching: find.text(en.measurementsTitle),
      );
      final weightHeading = find.descendant(
        of: weight,
        matching: find.text(en.weightTitle),
      );
      final h = tester.getTopLeft(heading);
      final wh = tester.getTopLeft(weightHeading);
      expect(h.dx - m.left, wh.dx - w.left);
      expect(h.dy - m.top, wh.dy - w.top);

      // A tile stays inside the card, inside its padding.
      final tile = find.byKey(
        ValueKey('measure-tile-${RecordKind.bloodPressure.code}'),
      );
      final t = tester.getRect(tile);
      expect(t.left, greaterThanOrEqualTo(m.left + 20));
      expect(t.right, lessThanOrEqualTo(m.right - 20));

      // The heading is its own heading node, and each tile its own button.
      final semantics = tester.ensureSemantics();
      expect(
        tester.getSemantics(heading),
        matchesSemantics(label: en.measurementsTitle, isHeader: true),
      );
      expect(
        tester
            .getSemantics(
              find.byKey(
                ValueKey('measure-latest-${RecordKind.bloodPressure.code}'),
              ),
            )
            .getSemanticsData()
            .flagsCollection
            .isButton,
        isTrue,
      );
      semantics.dispose();
    });
  }
}
