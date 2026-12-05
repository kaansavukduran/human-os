// I001 (G-31 first slice): saving a confirmed measurements import. The
// lines marked "will be added" become ordinary measurement records with
// provenance `imported`, the file's name and the import time, written in
// one batch through the save queue; a preview alone or a cancel writes
// nothing; the encrypted vault holds them sealed and refuses them once
// closed. Synthetic data only.
import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/application/heartbeat_service.dart';
import 'package:human_health_os/src/application/measured_at.dart';
import 'package:human_health_os/src/core/ids.dart';
import 'package:human_health_os/src/data/crypto/recovery_key.dart';
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';
import 'package:human_health_os/src/domain/records/health_record.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'encrypted_vault_test.dart' show cheap, pass;
import 'sealed_text.dart';

final names = importKindNames([
  for (final lang in AppLang.values)
    for (final k in importableKinds) (k, S(lang).recordKind(k)),
]);

class FixedClock implements Clock {
  FixedClock(this.now);
  DateTime now;
  @override
  DateTime nowUtc() => now;
}

const utc = OffsetRuleZone(_zero);
Duration _zero(DateTime _) => Duration.zero;

const file =
    'date;kind;value;unit\n'
    '2026-11-30 07:45;Vücut ağırlığı;72,4;kg\n'
    '2026-11-30 07:50;vital.blood_pressure;128/82;mmHg\n'
    '2026-11-30 08:00;body.fat_percentage;21,5;%\n'
    '2026-11-30 08:05;glucose.capillary;95;mg/dL\n'
    '2026-11-30 08:10;body.weight;159;lb\n'
    '2026-11-30 08:15;body.weight;;kg\n';

final importTime = DateTime.utc(2026, 12, 3, 10);

Future<(HeartbeatService, String)> service(LogRepository repo) async {
  await repo.open();
  final svc = HeartbeatService(repo, clock: FixedClock(importTime));
  final me = (await svc.ensureSelfProfile()).id;
  return (svc, me);
}

Future<ImportPreview> preview(HeartbeatService svc, String me) =>
    svc.previewMeasurementImport(
      profileId: me,
      text: file,
      kindNames: names,
      zone: utc,
    );

void main() {
  test('the added lines become measurement records with provenance '
      '"imported", the file name and the import time', () async {
    final (svc, me) = await service(inMemoryRepository());
    final p = await preview(svc, me);
    expect(p.toAdd, 4);
    expect(p.skipped, 2);
    final out = await svc.saveMeasurementImport(
      profileId: me,
      preview: p,
      fileName: 'olcumler.csv',
    );
    expect(out.added, 4);
    expect(out.skipped, 2);
    expect(out.importedAt, importTime);
    final all = await svc.repository.records(me);
    expect(all, hasLength(4));
    for (final r in all) {
      expect(r.provenance.kind, ProvenanceKind.imported);
      expect(r.provenance.sourceId, 'olcumler.csv');
      expect(r.provenance.sourceVersion, measurementsCsvFormat);
      expect(r.recordedAt, importTime);
      expect(r.valueStatus, ValueStatus.present);
      expect(r.context, isNull);
      expect(r.supersedesId, isNull);
      expect(r.schemaVersion, HealthRecord.writeSchemaFor(r.kind));
    }
    final byKind = {for (final r in all) r.kind: r};
    final w = byKind[RecordKind.bodyWeight]!;
    expect(w.quantity, const Quantity(72.4, 'kg'));
    expect(w.originalText, '72,4');
    expect(w.state, RecordState.observed);
    expect(w.observedAt, DateTime.utc(2026, 11, 30, 7, 45));
    final bp = byKind[RecordKind.bloodPressure]!;
    expect(bp.quantity, isNull);
    expect(
      bp.details,
      const BloodPressureDetails(
        systolic: 128,
        diastolic: 82,
        systolicText: '128',
        diastolicText: '82',
      ),
    );
    // The device's estimate stays reported, never an observed fact.
    expect(byKind[RecordKind.bodyFatPercentage]!.state, RecordState.reported);
    // Kept in the unit as written, never converted.
    expect(
      byKind[RecordKind.capillaryGlucose]!.quantity,
      const Quantity(95, 'mg/dL'),
    );
  });

  test('I001 follow-up (review F-1, F-2): a date without a time is skipped '
      'and never saved with a time made up for it', () async {
    final sink = MemoryLogSink();
    final repo = LogRepository(
      sink: sink,
      durability: StorageDurability.localFile,
      location: 'dev',
    );
    final (svc, me) = await service(repo);
    final p = await svc.previewMeasurementImport(
      profileId: me,
      text:
          'date;kind;value;unit\n'
          '2026-11-30;body.weight;72,4;kg\n'
          '2026-11-30;vital.blood_pressure;128/82;mmHg\n'
          // Today, before noon: once "in the future", now a missing time.
          '2026-12-03;glucose.capillary;95;mg/dL\n'
          '2026-11-30 12:00;body.weight;72,5;kg\n',
      kindNames: names,
      zone: utc,
    );
    expect(p.rows.take(3).map((r) => r.skip), [
      ImportSkip.timeMissing,
      ImportSkip.timeMissing,
      ImportSkip.timeMissing,
    ]);
    expect(p.rows.take(3).map((r) => r.at), everyElement(isNull));
    expect(p.toAdd, 1);
    final out = await svc.saveMeasurementImport(
      profileId: me,
      preview: p,
      fileName: 'dates.csv',
    );
    expect(out.added, 1);
    expect(out.skipped, 3);
    final all = await repo.records(me);
    // Only the line that gave its own time (12:00 written in the file).
    expect(all, hasLength(1));
    expect(all.single.quantity, const Quantity(72.5, 'kg'));
    expect(all.single.originalText, '72,5');
    expect(all.where((r) => r.kind != RecordKind.bodyWeight), isEmpty);
    expect(sink.text, isNot(contains('72,4')));
  });

  test('review I001: the kept file name has no control characters or '
      'direction marks', () async {
    final (svc, me) = await service(inMemoryRepository());
    final p = await preview(svc, me);
    await svc.saveMeasurementImport(
      profileId: me,
      preview: p,
      fileName: '\u202Evsc.olcumler\r\n.csv',
    );
    for (final r in await svc.repository.records(me)) {
      expect(r.provenance.sourceId, 'vsc.olcumler.csv');
    }
  });

  test('a preview, and a cancel after it, write nothing', () async {
    final sink = MemoryLogSink();
    final repo = LogRepository(
      sink: sink,
      durability: StorageDurability.localFile,
      location: 'dev',
    );
    final (svc, me) = await service(repo);
    final before = sink.text;
    var appended = 0;
    repo.afterRecordAppended = () => appended++;
    final p = await preview(svc, me);
    expect(p.toAdd, 4);
    // Cancel: the screen drops the preview; nothing calls the save.
    expect(sink.text, before);
    expect(await repo.records(me), isEmpty);
    expect(appended, 0);
  });

  test('one batch: one notice, and a second import of the same file adds '
      'nothing', () async {
    final repo = inMemoryRepository();
    final (svc, me) = await service(repo);
    var appended = 0;
    repo.afterRecordAppended = () => appended++;
    await svc.saveMeasurementImport(
      profileId: me,
      preview: await preview(svc, me),
      fileName: 'a.csv',
    );
    expect(appended, 1);
    final again = await preview(svc, me);
    expect(again.toAdd, 0);
    expect(
      again.rows.where((r) => r.skip == ImportSkip.duplicateOfRecord),
      hasLength(4),
    );
  });

  test('a line saved by another entry after the preview is not written '
      'twice', () async {
    final (svc, me) = await service(inMemoryRepository());
    final p = await preview(svc, me);
    await svc.recordMeasurement(
      profileId: me,
      kind: RecordKind.capillaryGlucose,
      input: const MeasurementInput(
        value: '95',
        unit: 'mg/dL',
        when: '2026-11-30 08:05',
      ),
      zone: utc,
    );
    final out = await svc.saveMeasurementImport(
      profileId: me,
      preview: p,
      fileName: 'a.csv',
    );
    expect(out.added, 3);
    expect(out.skipped, 3);
    expect(await svc.repository.records(me), hasLength(4));
  });

  test('a broken rule in any record of a batch writes none of them', () async {
    final sink = MemoryLogSink();
    final repo = LogRepository(
      sink: sink,
      durability: StorageDurability.localFile,
      location: 'dev',
    );
    final (_, me) = await service(repo);
    final before = sink.text;
    HealthRecord weight(String id, double v) => HealthRecord(
      id: id,
      profileId: me,
      kind: RecordKind.bodyWeight,
      state: RecordState.observed,
      valueStatus: ValueStatus.present,
      quantity: Quantity(v, 'kg'),
      originalText: '$v',
      provenance: const Provenance(kind: ProvenanceKind.imported),
      observedAt: DateTime.utc(2026, 11, 1),
      recordedAt: importTime,
    );
    await expectLater(
      repo.appendRecords([weight('a', 70), weight('b', 900)]),
      throwsA(isA<RecordValidationError>()),
    );
    await expectLater(
      repo.appendRecords([weight('a', 70), weight('a', 71)]),
      throwsA(
        isA<RecordValidationError>().having(
          (e) => e.code,
          'code',
          'BATCH_ID_REUSED',
        ),
      ),
    );
    expect(sink.text, before);
  });

  // I003: every store of the app saves the batch in one write
  // (i003_import_atomic_test). Only a sink that cannot batch, as this test
  // double, still writes line by line and is counted.
  test('a sink that cannot batch and fails part way says how many '
      'landed', () async {
    final sink = MemoryLogSink();
    final repo = LogRepository(
      sink: sink,
      durability: StorageDurability.localFile,
      location: 'dev',
    );
    final (svc, me) = await service(repo);
    final p = await preview(svc, me);
    // The first line lands; the second append fails.
    final failing = _FailSecond(sink);
    final repo2 = LogRepository(
      sink: failing,
      durability: StorageDurability.localFile,
      location: 'dev',
    );
    final (svc2, me2) = await service(repo2);
    expect(me2, me);
    await expectLater(
      svc2.saveMeasurementImport(profileId: me2, preview: p, fileName: 'a'),
      throwsA(
        isA<ImportSaveFailed>()
            .having((e) => e.saved, 'saved', 1)
            .having((e) => e.total, 'total', 4),
      ),
    );
  });

  test('a schema 16 record in the batch runs the upgrade checkpoint once, '
      'before the first line', () async {
    final sink = MemoryLogSink();
    final repo = LogRepository(
      sink: sink,
      durability: StorageDurability.localFile,
      location: 'dev',
    );
    final (svc, me) = await service(repo);
    await svc.recordWeightKg(
      profileId: me,
      input: '70',
      observedAt: DateTime.utc(2026, 10, 1),
    );
    final linesBefore = sink.text!.split('\n').length;
    var checkpoints = 0;
    repo.beforeSchemaUpgrade = () async {
      checkpoints++;
      expect(sink.text!.split('\n').length, linesBefore);
    };
    await svc.saveMeasurementImport(
      profileId: me,
      preview: await preview(svc, me),
      fileName: 'a.csv',
    );
    expect(checkpoints, 1);
  });

  group('encrypted vault', () {
    EncryptedVault vaultOn(MemoryLogSink raw) => EncryptedVault(
      raw: raw,
      location: 'test',
      durability: StorageDurability.localFile,
      newKdf: cheap,
    );

    test('imported records are sealed: the file holds no value, kind, unit '
        'or file name, and they are there after unlocking again', () async {
      final raw = MemoryLogSink();
      final opened = await vaultOn(raw)
          .create(passphrase: pass, recoveryKey: newRecoveryKey());
      expect(opened.repository.description.encrypted, isTrue);
      final svc = HeartbeatService(
        opened.repository,
        clock: FixedClock(importTime),
      );
      final me = (await svc.ensureSelfProfile()).id;
      final out = await svc.saveMeasurementImport(
        profileId: me,
        preview: await preview(svc, me),
        fileName: 'ozel-olcumler.csv',
      );
      expect(out.added, 4);
      // Each needle as the plain record writes it: a bare `128` or `mg/dL`
      // also turns up in random base64 or the vault id (P001 gate failure).
      final needles = [
        'ozel-olcumler',
        '"imported"',
        'body.weight',
        'glucose',
        '"mg/dL"',
        '72,4',
        '"128"',
        '128.0',
        measurementsCsvFormat,
      ];
      // The needles are real: a development log of the same import holds
      // every one of them.
      final plainSink = MemoryLogSink();
      final (plainSvc, plainMe) = await service(
        LogRepository(
          sink: plainSink,
          durability: StorageDurability.localFile,
          location: 'dev',
        ),
      );
      await plainSvc.saveMeasurementImport(
        profileId: plainMe,
        preview: await preview(plainSvc, plainMe),
        fileName: 'ozel-olcumler.csv',
      );
      for (final n in needles) {
        expect(plainSink.text, contains(n), reason: n);
      }
      expectNoPlaintext(raw.text!, needles);
      final again = await vaultOn(raw).unlock(pass);
      expect(again.report.warnings, isEmpty);
      final records = await again.repository.records(me);
      expect(records, hasLength(4));
      expect(
        records.every((r) => r.provenance.sourceId == 'ozel-olcumler.csv'),
        isTrue,
      );
    });

    test(
      'a closed (locked) vault refuses the batch and writes nothing',
      () async {
        final raw = MemoryLogSink();
        final opened = await vaultOn(raw)
            .create(passphrase: pass, recoveryKey: newRecoveryKey());
        final svc = HeartbeatService(
          opened.repository,
          clock: FixedClock(importTime),
        );
        final me = (await svc.ensureSelfProfile()).id;
        final p = await preview(svc, me);
        await opened.repository.close();
        final before = raw.text;
        await expectLater(
          svc.saveMeasurementImport(profileId: me, preview: p, fileName: 'a'),
          throwsA(isA<StorageWriteRefused>()),
        );
        expect(raw.text, before);
      },
    );
  });
}

/// Passes appends through to [inner] and fails the second record line.
class _FailSecond implements LogSink {
  _FailSecond(this.inner);

  final MemoryLogSink inner;
  var records = 0;

  @override
  Future<String?> read() => inner.read();

  @override
  Future<void> create(String text) => inner.create(text);

  @override
  Future<void> appendLine(String line) async {
    if (line.contains('record.append') && ++records == 2) {
      throw const StorageWriteRefused('VAULT_WRITE_REFUSED');
    }
    return inner.appendLine(line);
  }
}
