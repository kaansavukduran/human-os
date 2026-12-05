// I003: a confirmed measurements import is saved all or nothing on every
// store. A write that fails in the middle of the batch (a disk that fills
// up, a store that refuses a line) leaves nothing of that batch: not on
// disk, not in memory, not after a restart. Each store kind is run: the
// development desktop log, the encrypted vault in a staging, production
// and portable build (real files through the storage choice of
// `storage_io.dart`), and the memory stores. Before I003 the desktop log
// and the vault wrote the batch line by line, so these tests found the
// earlier lines still there. Synthetic data only.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/application/heartbeat_service.dart';
import 'package:human_health_os/src/application/measured_at.dart';
import 'package:human_health_os/src/config/app_config.dart';
import 'package:human_health_os/src/core/ids.dart';
import 'package:human_health_os/src/data/crypto/recovery_key.dart';
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/data/local/storage_io.dart';
import 'package:human_health_os/src/data/local/vault_lock_io.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';
import 'package:human_health_os/src/domain/records/health_record.dart';
import 'package:human_health_os/src/l10n/strings.dart';

import 'encrypted_vault_test.dart' show cheap, pass;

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

final importTime = DateTime.utc(2026, 12, 3, 10);

/// [n] synthetic weights, one minute apart.
String fileOf(int n) => [
  'date,kind,value,unit',
  for (var i = 0; i < n; i++)
    '2026-11-30T${(6 + i ~/ 60).toString().padLeft(2, '0')}:'
        '${(i % 60).toString().padLeft(2, '0')}:00Z,body.weight,'
        '${60 + i % 30}.5,kg',
].join('\n');

const rows = 40;

AppConfig config(BuildProfile p) =>
    AppConfig(profile: p, version: 't', sourceRevision: 't');

// --- A disk that fills up --------------------------------------------------

/// The bytes the disk still takes; null: as many as written.
class DiskBudget {
  int? left;

  /// Takes up to [n] bytes; returns how many fit.
  int take(int n) {
    final l = left;
    if (l == null) return n;
    final fit = n < l ? n : l;
    left = l - fit;
    return fit;
  }
}

FileSystemException diskFull(String path) => FileSystemException(
  'No space left on device',
  path,
  const OSError('No space left on device', 28),
);

final class _RealIO extends IOOverrides {}

File _realFile(String path) =>
    IOOverrides.runWithIOOverrides(() => File(path), _RealIO());

/// A real file whose writes draw on [budget]: a write that does not fit
/// stores what fits, then fails as a full disk does. Appends (the line by
/// line writes) and whole-file writes (a temporary file) alike.
class FullDiskFile implements File {
  FullDiskFile(String path, this.budget) : real = _realFile(path);

  final File real;
  final DiskBudget budget;

  @override
  String get path => real.path;
  @override
  File get absolute => real.absolute;
  @override
  Directory get parent => real.parent;
  @override
  Uri get uri => real.uri;
  @override
  bool get isAbsolute => real.isAbsolute;
  @override
  Future<bool> exists() => real.exists();
  @override
  bool existsSync() => real.existsSync();
  @override
  Future<Uint8List> readAsBytes() => real.readAsBytes();
  @override
  Uint8List readAsBytesSync() => real.readAsBytesSync();
  @override
  Future<String> readAsString({Encoding encoding = utf8}) =>
      real.readAsString(encoding: encoding);
  @override
  String readAsStringSync({Encoding encoding = utf8}) =>
      real.readAsStringSync(encoding: encoding);
  @override
  Future<int> length() => real.length();
  @override
  int lengthSync() => real.lengthSync();
  @override
  Future<File> create({bool recursive = false, bool exclusive = false}) async {
    await real.create(recursive: recursive, exclusive: exclusive);
    return this;
  }

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) =>
      real.delete(recursive: recursive);
  @override
  void deleteSync({bool recursive = false}) =>
      real.deleteSync(recursive: recursive);
  @override
  Future<File> rename(String newPath) => real.rename(newPath);
  @override
  File renameSync(String newPath) => real.renameSync(newPath);

  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) async {
    final raf = await real.open(mode: mode);
    return mode == FileMode.read ? raf : _FullDiskRaf(raf, budget, path);
  }

  @override
  Future<File> writeAsBytes(
    List<int> bytes, {
    FileMode mode = FileMode.write,
    bool flush = false,
  }) async {
    final fit = budget.take(bytes.length);
    await real.writeAsBytes(bytes.sublist(0, fit), mode: mode, flush: flush);
    if (fit < bytes.length) throw diskFull(path);
    return this;
  }

  @override
  Future<File> writeAsString(
    String contents, {
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
    bool flush = false,
  }) => writeAsBytes(encoding.encode(contents), mode: mode, flush: flush);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('FullDiskFile: ${invocation.memberName}');
}

class _FullDiskRaf implements RandomAccessFile {
  _FullDiskRaf(this.raf, this.budget, this.path);

  final RandomAccessFile raf;
  final DiskBudget budget;
  @override
  final String path;

  @override
  Future<RandomAccessFile> writeFrom(
    List<int> buffer, [
    int start = 0,
    int? end,
  ]) async {
    final bytes = buffer.sublist(start, end);
    final fit = budget.take(bytes.length);
    await raf.writeFrom(bytes, 0, fit);
    if (fit < bytes.length) throw diskFull(path);
    return this;
  }

  @override
  Future<RandomAccessFile> writeString(
    String string, {
    Encoding encoding = utf8,
  }) => writeFrom(encoding.encode(string));

  @override
  Future<RandomAccessFile> flush() async {
    await raf.flush();
    return this;
  }

  @override
  Future<void> close() => raf.close();

  @override
  Future<RandomAccessFile> lock([
    FileLock mode = FileLock.exclusive,
    int start = 0,
    int end = -1,
  ]) async {
    await raf.lock(mode, start, end);
    return this;
  }

  @override
  Future<RandomAccessFile> unlock([int start = 0, int end = -1]) async {
    await raf.unlock(start, end);
    return this;
  }

  @override
  Future<int> length() => raf.length();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('_FullDiskRaf: ${invocation.memberName}');
}

/// Runs [body] with every file it opens on a disk with [budget].
Future<T> onDisk<T>(DiskBudget budget, Future<T> Function() body) =>
    IOOverrides.runZoned(
      body,
      createFile: (path) => FullDiskFile(path, budget),
    );

// --- Memory stores that refuse a line --------------------------------------

/// A memory store that refuses the write holding its [failAt]th line,
/// counted over every write once armed; a refused write stores nothing.
/// Line by line, the lines before it stay; one write for the batch keeps
/// none.
class RefusesLine extends MemoryLogSink {
  int? failAt;
  int seen = 0;

  @override
  Future<void> appendLine(String line) async {
    final at = failAt;
    if (at != null) {
      final n = line.split('\n').where((l) => l.isNotEmpty).length;
      if (seen + n >= at) {
        failAt = null;
        throw const FileSystemException('No space left on device');
      }
      seen += n;
    }
    return super.appendLine(line);
  }
}

Future<(HeartbeatService, String)> service(HealthRepository repo) async {
  final svc = HeartbeatService(repo, clock: FixedClock(importTime));
  final me = (await svc.ensureSelfProfile()).id;
  return (svc, me);
}

Future<ImportPreview> previewOf(HeartbeatService svc, String me) =>
    svc.previewMeasurementImport(
      profileId: me,
      text: fileOf(rows),
      kindNames: names,
      zone: utc,
    );

Future<int> imported(HealthRepository repo, String me) async =>
    (await repo.records(me))
        .where((r) => r.provenance.kind == ProvenanceKind.imported)
        .length;

/// A typed weight saved before the import: it must stay.
Future<void> typedWeight(HeartbeatService svc, String me) => svc.recordWeightKg(
  profileId: me,
  input: '71',
  observedAt: DateTime.utc(2026, 11, 1, 8),
);

/// The save fails as "nothing was saved": the error is not a partial count.
Matcher get nothingSaved => isA<StorageWriteRefused>().having(
  (e) => e.code,
  'code',
  'VAULT_WRITE_FAILED',
);

/// Temporary files of [log] beside it (S003: each write names its own,
/// `<log>.<16 hex>.tmp`; builds before S003 used `<log>.tmp`).
List<File> tempsOf(File log) => [
  for (final e in log.parent.listSync())
    if (e is File && _looksTemp(log, e.uri.pathSegments.last)) e,
];

/// Any `<log>…tmp` beside [log], judged without the code under test (S003
/// review: asking `isTempName` let a broken name check hide a leftover).
bool _looksTemp(File log, String name) =>
    name.startsWith(log.uri.pathSegments.last) && name.endsWith('.tmp');

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('hhos-i003-'));
  tearDown(() => tmp.deleteSync(recursive: true));

  /// Files in the data folder other than the store and its lock: a
  /// temporary file left behind would be a copy of the batch.
  List<String> leftovers(String storePath) => [
    for (final e in File(storePath).parent.listSync())
      if (e.path != storePath && !e.path.endsWith('.open-lock')) e.path,
  ];

  test('development desktop log (not encrypted): a disk that fills up in '
      'the middle of the batch keeps none of it; the typed entry stays; the '
      'same save works once there is room', () async {
    final budget = DiskBudget();
    await onDisk(budget, () async {
      final choice = await createPlatformRepository(
        config(BuildProfile.development),
        env: {'HHOS_DATA_DIR': '${tmp.path}/data', 'HOME': tmp.path},
        executablePath: '${tmp.path}/bin/human_health_os',
      );
      expect(choice.vault, isNull);
      final repo = choice.repository as LogRepository;
      expect(repo.description.encrypted, isFalse);
      expect(repo.description.durability, StorageDurability.localFile);
      await repo.open();
      final (svc, me) = await service(repo);
      await typedWeight(svc, me);
      final p = await previewOf(svc, me);
      expect(p.toAdd, rows);
      final store = repo.description.location;
      final before = _realFile(store).readAsBytesSync();
      // Room for about three of the 40 lines.
      budget.left = 2000;
      await expectLater(
        svc.saveMeasurementImport(profileId: me, preview: p, fileName: 'a.csv'),
        throwsA(nothingSaved),
      );
      expect(_realFile(store).readAsBytesSync(), before);
      expect(leftovers(store), isEmpty);
      expect(await imported(repo, me), 0);
      expect(await repo.records(me), hasLength(1));

      // After a restart: still only the typed entry.
      final again = LogRepository(
        sink: FileLogSink(File(store)),
        durability: StorageDurability.localFile,
        location: store,
      );
      final report = await again.open();
      expect(report.warnings, isEmpty);
      expect(await again.records(me), hasLength(1));

      // Room again: the same save adds every line once.
      budget.left = null;
      final out = await svc.saveMeasurementImport(
        profileId: me,
        preview: p,
        fileName: 'a.csv',
      );
      expect(out.added, rows);
      final reloaded = LogRepository(
        sink: FileLogSink(File(store)),
        durability: StorageDurability.localFile,
        location: store,
      );
      expect((await reloaded.open()).warnings, isEmpty);
      expect(await imported(reloaded, me), rows);
      expect(leftovers(store), isEmpty);
    });
  });

  for (final kind in ['staging', 'production', 'portable']) {
    test('encrypted vault ($kind build): a disk that fills up in the middle '
        'of the batch keeps none of it, also after unlocking again; then the '
        'save works and every entry opens', () async {
      final budget = DiskBudget();
      await onDisk(budget, () async {
        final appDir = Directory('${tmp.path}/HumanHealthOS')..createSync();
        if (kind == 'portable') {
          _realFile('${appDir.path}/portable_mode.json')
              .writeAsStringSync('{}');
        }
        final choice = await createPlatformRepository(
          config(
            kind == 'production'
                ? BuildProfile.production
                : kind == 'staging'
                ? BuildProfile.staging
                : BuildProfile.development,
          ),
          env: kind == 'portable'
              ? {'HOME': tmp.path}
              : {'HHOS_DATA_DIR': '${tmp.path}/data', 'HOME': tmp.path},
          executablePath: '${appDir.path}/human_health_os',
        );
        final location = choice.vault!.location;
        expect(
          location,
          endsWith(switch (kind) {
            'production' => 'vault.hhosvault',
            'staging' => 'vault-staging.hhosvault',
            _ => 'UserData${Platform.pathSeparator}vault-development.hhosvault',
          }),
        );
        // The vault of that build, on its own file, with its lock, and a
        // cheap key cost so the test stays quick (the write path is the
        // same: the sealing sink over the file).
        EncryptedVault vault() => EncryptedVault(
          raw: FileLogSink(File(location)),
          location: location,
          newKdf: cheap,
          lock: FileVaultLock(openLockFileOf(File(location))),
        );
        final opened = await vault().create(
          passphrase: pass,
          recoveryKey: newRecoveryKey(),
        );
        expect(opened.repository.description.encrypted, isTrue);
        final (svc, me) = await service(opened.repository);
        await typedWeight(svc, me);
        final p = await previewOf(svc, me);
        final before = _realFile(location).readAsBytesSync();
        budget.left = 2500;
        await expectLater(
          svc.saveMeasurementImport(
            profileId: me,
            preview: p,
            fileName: 'a.csv',
          ),
          throwsA(nothingSaved),
        );
        expect(_realFile(location).readAsBytesSync(), before);
        expect(leftovers(location), isEmpty);
        expect(await imported(opened.repository, me), 0);
        budget.left = null;
        await opened.repository.close();
        opened.sink.close();
        await opened.sink.lockReleased;

        // Unlocked again: only the typed entry, no missing entry noticed.
        final second = await vault().unlock(pass);
        expect(second.report.warnings, isEmpty);
        expect(await second.repository.records(me), hasLength(1));
        final (svc2, _) = await service(second.repository);
        final out = await svc2.saveMeasurementImport(
          profileId: me,
          preview: await previewOf(svc2, me),
          fileName: 'a.csv',
        );
        expect(out.added, rows);
        await second.repository.close();
        second.sink.close();
        await second.sink.lockReleased;

        final third = await vault().unlock(pass);
        expect(third.report.warnings, isEmpty);
        expect(await imported(third.repository, me), rows);
        expect(await third.repository.records(me), hasLength(rows + 1));
        await third.repository.close();
        third.sink.close();
        await third.sink.lockReleased;
      });
    });
  }

  test('encrypted vault over a store that refuses the batch\'s fifth line: '
      'none of its sealed lines are stored, the numbers are given back, and '
      'the next save leaves no gap', () async {
    final raw = RefusesLine();
    final opened = await EncryptedVault(
      raw: raw,
      location: 'test',
      newKdf: cheap,
    ).create(passphrase: pass, recoveryKey: newRecoveryKey());
    final (svc, me) = await service(opened.repository);
    await typedWeight(svc, me);
    final p = await previewOf(svc, me);
    final before = raw.text;
    raw.failAt = 5;
    await expectLater(
      svc.saveMeasurementImport(profileId: me, preview: p, fileName: 'a.csv'),
      throwsA(isA<FileSystemException>()),
    );
    expect(raw.text, before);
    expect(await imported(opened.repository, me), 0);
    await svc.saveMeasurementImport(
      profileId: me,
      preview: p,
      fileName: 'a.csv',
    );
    final again = await EncryptedVault(
      raw: raw,
      location: 'test',
      newKdf: cheap,
    ).unlock(pass);
    expect(again.report.warnings, isEmpty);
    expect(await imported(again.repository, me), rows);
  });

  test('memory only (a non-development web build, or no data folder): a '
      'refused line in the middle keeps none of the batch', () async {
    final sink = RefusesLine();
    final repo = LogRepository(
      sink: sink,
      durability: StorageDurability.memoryOnly,
      location: 'memory (not saved)',
    );
    await repo.open();
    final (svc, me) = await service(repo);
    final p = await previewOf(svc, me);
    final before = sink.text;
    sink.failAt = 5;
    await expectLater(
      svc.saveMeasurementImport(profileId: me, preview: p, fileName: 'a.csv'),
      throwsA(isA<FileSystemException>()),
    );
    expect(sink.text, before);
    expect(await repo.records(me), isEmpty);
  });

  test('every store the app writes to saves a batch in one write', () {
    expect(MemoryLogSink(), isA<BatchLogSink>());
    expect(FileLogSink(File('${tmp.path}/x')), isA<BatchLogSink>());
    // The encrypted sink is checked through the vault tests above; the
    // development browser store (SlotLogSink) in i002_import_save_test.
  });

  test('a desktop log that disappeared is never re-created by a batch, and '
      'one that grew meanwhile (another window) is not replaced', () async {
    final file = File('${tmp.path}/log.jsonl');
    final sink = FileLogSink(file);
    await expectLater(
      sink.appendLines(['{"x":1}']),
      throwsA(
        isA<StorageWriteRefused>().having(
          (e) => e.code,
          'code',
          'VAULT_MISSING',
        ),
      ),
    );
    expect(file.existsSync(), isFalse);

    await sink.create('{"h":1}');
    // Another writer adds a line between the read and the rename.
    final racing = FileLogSink(_GrowsAfterRead(file));
    await expectLater(
      racing.appendLines(['{"x":2}']),
      throwsA(
        isA<StorageWriteRefused>().having(
          (e) => e.code,
          'code',
          'VAULT_CHANGED',
        ),
      ),
    );
    expect(file.readAsStringSync(), '{"h":1}\n{"other":1}\n');
    expect(tempsOf(file), isEmpty);
  });

  test('a rename that fails leaves the log as it was and no temporary '
      'file', () async {
    final file = File('${tmp.path}/log.jsonl');
    await FileLogSink(file).create('{"h":1}');
    final sink = FileLogSink(
      file,
      rename: (tmp, to) async =>
          throw const FileSystemException('crash before the move'),
    );
    await expectLater(
      sink.appendLines(['{"x":1}', '{"x":2}']),
      throwsA(nothingSaved),
    );
    expect(file.readAsStringSync(), '{"h":1}\n');
    expect(tempsOf(file), isEmpty);
    await FileLogSink(file).appendLines(['', '{"x":1}']);
    expect(file.readAsStringSync(), '{"h":1}\n\n{"x":1}\n');
  });

  // I003 review: a rename that moved the file but reported a failure must
  // count as stored. Called a failure, the encrypted vault would give its
  // numbers back and seal the next lines with numbers already in the file.
  test('a rename that moved the file but reported a failure counts as '
      'stored; the encrypted vault never reuses those numbers', () async {
    final location = '${tmp.path}/vault.hhosvault';
    var wrongReport = false;
    final raw = FileLogSink(
      File(location),
      rename: (t, to) async {
        await t.rename(to);
        if (wrongReport) {
          wrongReport = false;
          throw const FileSystemException('moved, reported as failed');
        }
      },
    );
    final opened = await EncryptedVault(
      raw: raw,
      location: location,
      newKdf: cheap,
    ).create(passphrase: pass, recoveryKey: newRecoveryKey());
    final (svc, me) = await service(opened.repository);
    await typedWeight(svc, me);
    final p = await previewOf(svc, me);
    wrongReport = true;
    final out = await svc.saveMeasurementImport(
      profileId: me,
      preview: p,
      fileName: 'a.csv',
    );
    expect(out.added, rows);
    expect(tempsOf(File(location)), isEmpty);
    // One more entry after it: numbered after the batch, not over it.
    await svc.recordWeightKg(
      profileId: me,
      input: '72',
      observedAt: DateTime.utc(2026, 11, 2, 8),
    );
    final seqs = [
      for (final l in File(location).readAsLinesSync().skip(1))
        if (l.isNotEmpty) (jsonDecode(l) as Map)['s'] as int,
    ];
    expect(seqs.toSet(), hasLength(seqs.length), reason: 'a number reused');
    final again = await EncryptedVault(
      raw: FileLogSink(File(location)),
      location: location,
      newKdf: cheap,
    ).unlock(pass);
    expect(again.report.warnings, isEmpty);
    expect(await again.repository.records(me), hasLength(rows + 2));
  });

  // S003 (I003 review F-3): a leftover is never reused or renamed over
  // the log; it is removed when the log is opened.
  test('a temporary file left by a crash is never read as the log, never '
      'reused by the next batch, and removed when the log opens', () async {
    final file = File('${tmp.path}/log.jsonl');
    await FileLogSink(file).create('{"h":1}');
    final leftover = File('${file.path}.tmp')
      ..writeAsStringSync('{"h":1}\n{"half":');
    final sink = FileLogSink(file);
    expect(await sink.read(), '{"h":1}\n');
    await sink.appendLines(['{"x":1}']);
    expect(file.readAsStringSync(), '{"h":1}\n{"x":1}\n');
    expect(leftover.readAsStringSync(), '{"h":1}\n{"half":');
    await sink.removeStaleTemps();
    expect(tempsOf(file), isEmpty);
  });
}

/// The log file, where a second writer appends a line right after this
/// process read it (the size check before the rename sees it).
class _GrowsAfterRead implements File {
  _GrowsAfterRead(this.real);

  final File real;
  var grown = false;

  @override
  String get path => real.path;
  @override
  Directory get parent => real.parent;
  @override
  File get absolute => real.absolute;
  @override
  Future<bool> exists() => real.exists();
  @override
  Future<Uint8List> readAsBytes() async {
    final b = await real.readAsBytes();
    if (!grown) {
      grown = true;
      real.writeAsStringSync('{"other":1}\n', mode: FileMode.append);
    }
    return b;
  }

  @override
  Future<int> length() => real.length();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('_GrowsAfterRead: ${invocation.memberName}');
}
