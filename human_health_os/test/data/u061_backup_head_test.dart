// U061: a listed backup's label from the first bytes of its file only.
//
// The list read every backup whole and decoded it on the UI isolate, once
// per new file and once per card mount (U060 review, finding 2). A backup
// is written manifest first, so its label needs only the file's head
// (at most `backupHeadLimit` bytes), read in an isolate of its own on
// desktop and phones. A manifest that is not complete in the head is
// unknown, never a guess; a readable file that is not a backup says so.
//
// Synthetic data only (the repository's synthetic vault fixtures).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/data/backup/backup_bundle.dart';
import 'package:human_health_os/src/data/backup/backup_head.dart';
import 'package:human_health_os/src/data/backup/data_files.dart';
import 'package:human_health_os/src/data/backup/data_files_io.dart';
import 'package:human_health_os/src/data/local/log_repository.dart'
    show MemoryLogSink;

final t0 = DateTime.utc(2026, 10, 7, 12);
final vaultLog = File('test/fixtures/vault/v1_forge002.hhoslog.jsonl')
    .readAsStringSync();

String plainBundle() => createBackupBundle(
  vaultLogText: vaultLog,
  appVersion: '0.1.0+1',
  sourceRevision: 'synthetic',
  createdAt: t0,
);

String encryptedBundle() => createEncryptedBackupBundle(
  envelopeText: 'SYNTHETIC-ENVELOPE',
  innerLogText: vaultLog,
  appVersion: '0.1.0+1',
  sourceRevision: 'synthetic',
  createdAt: t0,
);

/// [text] as the head of a file much larger than the head: cut at
/// [backupHeadLimit] (or at [cut]), never the whole file.
BackupHead cutHead(String text, {int? cut}) {
  final b = utf8.encode(text);
  final n = cut ?? (b.length < backupHeadLimit ? b.length : backupHeadLimit);
  return BackupHead(Uint8List.fromList(b.sublist(0, n)), whole: false);
}

BackupKind kindOf(String text, {bool whole = false, int? cut}) =>
    backupKindOfHead(whole ? headOfText(text) : cutHead(text, cut: cut));

void main() {
  group('kind from the head', () {
    test('a backup is written manifest first; its kind is read from the '
        'head of a file far larger than the head', () {
      final plain = plainBundle();
      final enc = encryptedBundle();
      expect(plain.trimLeft(), startsWith('{\n  "manifest": {'));
      // The payload goes on far past the head: only the head is looked at.
      final big = plain + ' ' * (4 * backupHeadLimit);
      expect(kindOf(big), BackupKind.plain);
      expect(kindOf(enc + ' ' * (4 * backupHeadLimit)), BackupKind.encrypted);
      // Whole files in the head: the same kinds.
      expect(kindOf(plain, whole: true), BackupKind.plain);
      expect(kindOf(enc, whole: true), BackupKind.encrypted);
    });

    test('a manifest cut off by the end of the head is unknown, never '
        'guessed', () {
      final plain = plainBundle();
      final manifestEnd = plain.indexOf('"payload"');
      for (final cut in [0, 1, 5, 14, 40, manifestEnd ~/ 2, manifestEnd - 8]) {
        expect(kindOf(plain, cut: cut), BackupKind.unknown, reason: '$cut');
      }
    });

    test('another first key: unknown (the manifest may come later)', () {
      final d = jsonDecode(plainBundle()) as Map;
      final reordered = jsonEncode({
        'payload': d['payload'],
        'manifest': d['manifest'],
      });
      expect(
        kindOf(reordered + ' ' * backupHeadLimit, cut: 200),
        BackupKind.unknown,
      );
      // Whole, the same file is read as the restore reads it.
      expect(kindOf(reordered, whole: true), BackupKind.plain);
    });

    test('a readable file that is not a backup says so', () {
      for (final text in [
        '',
        '   ',
        'not a backup',
        '[1, 2, 3]',
        '{}',
        '{"a": 1}',
        '{"manifest": {}}',
        '{"manifest": []}',
        '{"manifest": {"format": "other", "encryption": "none-dev-only"}}',
        '{"manifest": {"encryption": "none-dev-only"}}',
      ]) {
        expect(kindOf(text, whole: true), BackupKind.notABackup, reason: text);
      }
      // Not whole: what the head already shows breaks a backup.
      for (final text in [
        'not a backup',
        '[{"manifest": {}}',
        '{"manifest": [',
        '{"manifest" 1',
        '{"manifest": {"format": "other", "encryption": "none-dev-only"}, ',
        '{"manifest": {"format": "hhos-backup",, }, ',
      ]) {
        expect(
          kindOf(text + ' ' * backupHeadLimit),
          BackupKind.notABackup,
          reason: text,
        );
      }
    });

    test('an encryption this app does not know is unknown', () {
      const m = '{"manifest": {"format": "hhos-backup", "encryption": "x"}';
      expect(kindOf('$m}', whole: true), BackupKind.unknown);
      expect(
        kindOf('$m, "payload": "${'p' * backupHeadLimit}"}'),
        BackupKind.unknown,
      );
    });

    test('strings with braces, quotes and escapes inside the manifest; a '
        'byte order mark; bytes that are not UTF-8 are unknown', () {
      const tricky =
          '{"manifest": {"source_revision": "a}\\"{b\\\\", '
          '"format": "hhos-backup", "encryption": "none-dev-only"}, '
          '"payload": "';
      final big = tricky + 'p' * backupHeadLimit;
      expect(kindOf(big), BackupKind.plain);
      final bom = [0xEF, 0xBB, 0xBF, ...utf8.encode(big)];
      expect(
        backupKindOfHead(
          BackupHead(Uint8List.fromList(bom.sublist(0, 400)), whole: false),
        ),
        BackupKind.plain,
      );
      final broken = utf8.encode(tricky)..[25] = 0xFF;
      expect(
        backupKindOfHead(BackupHead(Uint8List.fromList(broken), whole: false)),
        BackupKind.unknown,
      );
      expect(
        backupKindOfHead(BackupHead(Uint8List.fromList(broken), whole: true)),
        BackupKind.unknown,
      );
    });

    test('the copy out reads whole text the same way', () {
      expect(backupKindOfText(plainBundle()), BackupKind.plain);
      expect(backupKindOfText(encryptedBundle()), BackupKind.encrypted);
      expect(backupKindOfText('not a backup'), BackupKind.notABackup);
      // A manifest that reads well, then text that is not JSON: the whole
      // file is not one document, so it is not a backup.
      expect(
        backupKindOfText('${plainBundle().trimRight()} trailing'),
        BackupKind.notABackup,
      );
    });

    test('the memory adapter reads no more than the head', () {
      final text = plainBundle() + ' ' * (10 * backupHeadLimit);
      final head = headOfText(text);
      expect(head.bytes.length, backupHeadLimit);
      expect(head.whole, isFalse);
      final small = headOfText('{"a": "ğüşıöç"}');
      expect(small.whole, isTrue);
      expect(utf8.decode(small.bytes), '{"a": "ğüşıöç"}');
      // Multi-byte characters: cut at the byte limit, not the character.
      final wide = headOfText('ş' * backupHeadLimit);
      expect(wide.bytes.length, backupHeadLimit);
      expect(wide.whole, isFalse);
    });
  });

  group('kinds kept per adapter', () {
    test('kept by id, time, size and head; a changed head is worked out '
        'again; unknown is not kept; files no longer listed are dropped', () {
      final owner = Object();
      final cache = BackupKindCache.of(owner);
      expect(BackupKindCache.of(owner), same(cache));
      expect(BackupKindCache.of(Object()), isNot(same(cache)));
      final when = DateTime.utc(2026, 10, 7);
      final plain = cutHead(plainBundle() + ' ' * backupHeadLimit);
      final enc = cutHead(encryptedBundle() + ' ' * backupHeadLimit);
      BackupKind k(BackupHead h, {String id = 'a', int size = 9}) =>
          cache.kindOf(id: id, modified: when, size: size, head: h);
      expect(k(plain), BackupKind.plain);
      expect(k(plain), BackupKind.plain);
      expect(cache.worked, 1);
      // Same id, time and size, another head: not the old label.
      expect(k(enc), BackupKind.encrypted);
      expect(cache.worked, 2);
      // Unknown is worked out again every time.
      final cut = cutHead(plainBundle(), cut: 30);
      expect(k(cut, id: 'b'), BackupKind.unknown);
      expect(k(cut, id: 'b'), BackupKind.unknown);
      expect(cache.worked, 4);
      cache.keepOnly(const ['b']);
      expect(k(enc), BackupKind.encrypted);
      expect(cache.worked, 5, reason: 'a was dropped');
    });
  });

  group('file adapter', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('u061_head_'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('50 large backups: each head is at most backupHeadLimit bytes, read '
        'in an isolate of its own while this isolate keeps running', () async {
      // Sparse where the file system makes it so (Linux): little real disk
      // use. NTFS (the Windows CI job) and others may allocate every byte
      // a truncate extends, so there each file is far smaller, still 256
      // heads long (U061 review).
      final each = Platform.isLinux ? 256 * 1024 * 1024 : 4 * 1024 * 1024;
      final backups = Directory('${dir.path}/backups')..createSync();
      // JSON whitespace past the head: the zeros the truncate adds come
      // after it, so each head is the start of one JSON document (a head
      // that reaches the zeros already breaks JSON: not a backup).
      final pad = ' ' * (2 * backupHeadLimit);
      final heads = {
        'plain': utf8.encode(plainBundle() + pad),
        'enc': utf8.encode(encryptedBundle() + pad),
      };
      for (var i = 0; i < 50; i++) {
        final kind = i.isEven ? 'plain' : 'enc';
        final f = File(
          '${backups.path}/b$i-$kind-20261007T1200${(i % 60).toString().padLeft(2, '0')}Z.hhosbackup.json',
        ).openSync(mode: FileMode.write);
        f.writeFromSync(heads[kind]!);
        f.truncateSync(each);
        f.closeSync();
      }
      final files = FileDataFiles(
        dataDir: dir,
        vault: File('${dir.path}/vault.hhoslog.jsonl'),
      );
      final list = await files.backups();
      expect(list, hasLength(50));
      expect(list.every((f) => f.bytes == each), isTrue);

      var ticks = 0;
      final beat = Timer.periodic(
        const Duration(milliseconds: 1),
        (_) => ticks++,
      );
      final clock = Stopwatch()..start();
      final kinds = <String, BackupKind>{};
      final cache = BackupKindCache.of(files);
      for (final f in list) {
        final head = await files.readHead(f);
        expect(head.bytes.length, lessThanOrEqualTo(backupHeadLimit));
        expect(head.whole, isFalse);
        kinds[f.name] = cache.kindOf(
          id: f.id,
          modified: f.modified,
          size: f.bytes,
          head: head,
        );
      }
      clock.stop();
      beat.cancel();
      for (final e in kinds.entries) {
        expect(
          e.value,
          e.key.contains('-plain-') ? BackupKind.plain : BackupKind.encrypted,
          reason: e.key,
        );
      }
      // 50 heads, not 12.5 GiB (on Linux): the bytes read are the proof;
      // the bound only catches a far slower read.
      expect(clock.elapsed, lessThan(const Duration(seconds: 20)));
      expect(ticks, greaterThan(0), reason: 'this isolate was not held');
    });

    test('a small file is read whole; a missing file throws', () async {
      final backups = Directory('${dir.path}/backups')..createSync();
      final text = plainBundle();
      File('${backups.path}/s.hhosbackup.json').writeAsStringSync(text);
      final files = FileDataFiles(
        dataDir: dir,
        vault: File('${dir.path}/vault.hhoslog.jsonl'),
      );
      final f = (await files.backups()).single;
      final head = await files.readHead(f);
      expect(head.whole, isTrue);
      expect(utf8.decode(head.bytes), text);
      expect(backupKindOfHead(head), BackupKind.plain);
      File(f.id).deleteSync();
      await expectLater(files.readHead(f), throwsA(anything));
    });
  });

  test('the browser session adapter lists nothing and reads no head', () {
    expect(
      () =>
          SessionDataFiles(MemoryLogSink())
              .readHead(SavedFile(id: 'x', name: 'x', bytes: 0, modified: t0)),
      throwsA(anything),
    );
  });
}
