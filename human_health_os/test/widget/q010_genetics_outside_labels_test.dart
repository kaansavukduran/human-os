// Q010 review: on Genetics with a file loaded, the dbSNP, UniProt and
// ClinVar steps name those English-only sites' own menu path, labels and
// file names. As the USDA button on Plant chemicals (U046), each one is
// quoted verbatim in both languages and glossed in Turkish; every other word
// of the Turkish text is Turkish. The screen matrix's no_english_on_tr check
// excepts exactly these quoted strings on this page (EN_ON_TR_EXCEPTIONS in
// tools/flutter_screen_matrix.mjs). The DNA file here is SYNTHETIC.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'g001_genetics_test.dart'
    show FakePicker, open, reveal, tap, variantsFile;

/// Each outside label as the site shows it, with its Turkish gloss (the
/// text in brackets right after the quoted label in Turkish).
const _glossed = {
  dbsnpSendToPath: 'Gönder > Dosya > Biçim: Özet > Dosya oluştur',
  uniprotReviewed: 'incelenmiş',
  uniprotDownload: 'İndir',
  uniprotFormatTsv: 'Biçim: TSV',
  uniprotGeneNames: 'gen adları',
  uniprotProteinNames: 'protein adları',
  uniprotFunction: 'işlev',
};

/// The exact strings the matrix tool excepts on TR Genetics with a file.
const _toolExceptions = [
  '"Send to > File > Format: Summary > Create File"',
  '"variant_summary.txt.gz"',
  '"variant_summary.txt"',
  '"Reviewed"',
  '"Download"',
  '"Format: TSV"',
  '"Gene Names"',
  '"Protein names"',
  '"Function [CC]"',
];

/// English words that would show our own prose was left untranslated.
final _english = RegExp(
  r'\b(send|to|file|format|summary|create|download|reviewed|gene|names|'
  r'function|entry|choose|load|columns|the|and|with|then|here)\b',
  caseSensitive: false,
);

void main() {
  test('the outside labels are quoted verbatim in both languages, and each '
      'is glossed in Turkish', () {
    // Kept in step with the tool's exact allow-list.
    expect([
      for (final c in [
        dbsnpSendToPath,
        clinvarSummaryGz,
        clinvarSummaryTxt,
        uniprotReviewed,
        uniprotDownload,
        uniprotFormatTsv,
        uniprotGeneNames,
        uniprotProteinNames,
        uniprotFunction,
      ])
        '"$c"',
    ], _toolExceptions);
    const en = S(AppLang.en);
    const tr = S(AppLang.tr);
    expect(en.dbsnpHow, contains('"$dbsnpSendToPath"'));
    expect(en.clinvarHow, contains('"$clinvarSummaryGz"'));
    expect(en.clinvarHowWeb, contains('"$clinvarSummaryTxt"'));
    for (final MapEntry(key: label, value: gloss) in _glossed.entries) {
      final quoted = '"$label" ($gloss)';
      expect(
        '${tr.dbsnpHow} ${tr.uniprotHow}',
        contains(quoted),
        reason: label,
      );
      if (label != dbsnpSendToPath) {
        expect(en.uniprotHow, contains('"$label"'));
      }
    }
    // Refusals name the same labels, glossed.
    expect(
      tr.dbsnpRefusal('NOT_SUMMARY'),
      contains('"$dbsnpSummaryFormat" (Biçim: Özet)'),
    );
    expect(
      tr.uniprotRefusal('NOT_UNIPROT'),
      contains('"$uniprotEntry" (kayıt) ve "$uniprotGeneNames" (gen adları)'),
    );
    // Our own words are Turkish once the quoted labels are taken out.
    for (final t in [
      tr.dbsnpHow,
      tr.dbsnpLoad,
      tr.dbsnpRefusal('NOT_SUMMARY'),
      tr.uniprotHow,
      tr.uniprotRefusal('NOT_UNIPROT'),
      tr.clinvarHow,
      tr.clinvarHowWeb,
      tr.clinvarRefusal('NOT_CLINVAR'),
      tr.clinvarRefusal('GZ_HERE'),
    ]) {
      final own = t.replaceAll(RegExp(r'"[^"]*"'), ' ');
      expect(_english.hasMatch(own), isFalse, reason: t);
    }
  });

  for (final (locale, lang) in [
    (const Locale('en'), AppLang.en),
    (const Locale('tr'), AppLang.tr),
  ]) {
    testWidgets('${locale.languageCode}: with a file loaded, the dbSNP, '
        'UniProt and ClinVar steps show the outside labels quoted', (
      tester,
    ) async {
      final s = S(lang);
      await open(
        tester,
        FakePicker([('q010-synthetic.txt', utf8.encode(variantsFile(12)))]),
        locale: locale,
      );
      await tap(tester, 'genetics-choose');
      final shown = <String>[];
      for (final key in ['dbsnp-how', 'uniprot-how', 'clinvar-how']) {
        final f = find.byKey(ValueKey(key));
        await reveal(tester, f);
        shown.add(tester.widget<Text>(f).data!);
      }
      final all = shown.join(' ');
      expect(shown[0], s.dbsnpHow);
      expect(shown[1], s.uniprotHow);
      expect(shown[2], startsWith(s.clinvarHow));
      for (final q in [
        '"$dbsnpSendToPath"',
        '"$uniprotReviewed"',
        '"$uniprotDownload"',
        '"$uniprotFormatTsv"',
        '"$uniprotGeneNames"',
        '"$uniprotProteinNames"',
        '"$uniprotFunction"',
        '"$clinvarSummaryGz"',
      ]) {
        expect(all, contains(q));
      }
      final load = find.byKey(const ValueKey('dbsnp-load'));
      await reveal(tester, load);
      expect(
        find.descendant(of: load, matching: find.text(s.dbsnpLoad)),
        findsOneWidget,
      );
      if (lang == AppLang.tr) {
        expect(s.dbsnpLoad, 'dbSNP özet dosyası yükle');
        // As the tool reads it: the excepted strings out, no English left.
        var rest = '$all ${s.dbsnpLoad}';
        for (final e in _toolExceptions) {
          rest = rest.split(e).join(' ');
        }
        expect(_english.hasMatch(rest), isFalse, reason: rest);
      } else {
        expect(_english.hasMatch(all), isTrue);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
