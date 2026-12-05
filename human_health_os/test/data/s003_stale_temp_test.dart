// S003 (I003 independent review F-3), within the vault's current format: a
// temporary file a write leaves beside the log (a delete that failed, a
// crash) is never taken for the log, never swapped in and never replayed.
// Each write makes a temporary file of its own (`<log>.<16 hex>.tmp`, an
// exclusive create) and renames only that file; the log is replaced only
// while it still holds exactly the bytes the write copied; leftovers are
// removed when the log opens (for an encrypted vault: under its lock), and
// one that cannot be removed stays untouched and unread. Synthetic data.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/data/crypto/recovery_key.dart';
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/storage_io.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';

import 'encrypted_vault_test.dart' show cheap, pass;

/// The log, replaced right after this process read it by another file of
/// the same length (the length check before I003's rename cannot see it).
class _SwappedAfterRead implements File {
  _SwappedAfterRead(this.real);

  final File real;
  var swapped = false;

  @override
  String get path => real.path;
  @override
  Uri get uri => real.uri;
  @override
  Directory get parent => real.parent;
  @override
  File get absolute => real.absolute;
  @override
  Future<bool> exists() => real.exists();
  @override
  Future<Uint8List> readAsBytes() async {
    final b = await real.readAsBytes();
    if (!swapped) {
      swapped = true;
      final other = List<int>.of(b);
      other[other.length - 3] = 0x32; // `1` becomes `2`: same length
      real.writeAsBytesSync(other);
    }
    return b;
  }

  @override
  Future<int> length() => real.length();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('_SwappedAfterRead: ${invocation.memberName}');
}

List<File> tempsOf(File log) => [
  for (final e in log.parent.listSync())
    if (e is File && _looksTemp(log, e.uri.pathSegments.last)) e,
];

/// Any `<log>…tmp` beside [log], judged without the code under test (S003
/// review: asking `isTempName` let a broken name check hide a leftover).
bool _looksTemp(File log, String name) =>
    name.startsWith(log.uri.pathSegments.last) && name.endsWith('.tmp');

Matcher refused(String code) =>
    throwsA(isA<StorageWriteRefused>().having((e) => e.code, 'code', code));

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('hhos-s003-tmp-'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('each write renames a temporary file of its own, never one that '
      'was there before', () async {
    final file = File('${dir.path}/log.jsonl');
    final moved = <String>[];
    final sink = FileLogSink(
      file,
      rename: (t, to) async {
        moved.add(t.uri.pathSegments.last);
        await t.rename(to);
      },
    );
    await FileLogSink(file).create('{"h":1}');
    // Leftovers of earlier writes, under the old and the new name.
    final old = File('${file.path}.tmp')..writeAsStringSync('{"h":9}\n');
    final other = File('${file.path}.00112233445566ff.tmp')
      ..writeAsStringSync('{"h":8}\n');
    await sink.appendLines(['{"x":1}']);
    await sink.appendLines(['{"x":2}']);
    await sink.replaceFirstLine('{"h":2}');
    expect(moved, hasLength(3));
    expect(moved.toSet(), hasLength(3), reason: 'one name per write');
    for (final m in moved) {
      expect(m, matches(RegExp(r'^log\.jsonl\.[0-9a-f]{16}\.tmp$')));
      expect(m, isNot(other.uri.pathSegments.last));
    }
    expect(file.readAsStringSync(), '{"h":2}\n{"x":1}\n{"x":2}\n');
    expect(old.readAsStringSync(), '{"h":9}\n', reason: 'never reused');
    expect(other.readAsStringSync(), '{"h":8}\n', reason: 'never reused');
  });

  test('a leftover that is still there (its removal failed or never ran) '
      'is never read, reused or renamed over the log; removal never '
      'throws', () async {
    final file = File('${dir.path}/log.jsonl');
    await FileLogSink(file).create('{"h":1}');
    final leftover = File('${file.path}.tmp')
      ..writeAsStringSync('{"h":1}\n{"stale":1}\n');
    // Under the new name but not a file: removal cannot take it.
    final stuck = Directory('${file.path}.0123456789abcdef.tmp')..createSync();
    final sink = FileLogSink(file);
    expect(await sink.read(), '{"h":1}\n');
    await sink.appendLines(['{"x":1}']);
    expect(file.readAsStringSync(), '{"h":1}\n{"x":1}\n');
    expect(leftover.readAsStringSync(), '{"h":1}\n{"stale":1}\n');
    await sink.removeStaleTemps();
    expect(leftover.existsSync(), isFalse);
    expect(stuck.existsSync(), isTrue, reason: 'left, and no error');
    await sink.appendLines(['{"x":2}']);
    expect(await sink.read(), '{"h":1}\n{"x":1}\n{"x":2}\n');
    // A folder that is gone: nothing to remove, no error.
    await FileLogSink(File('${dir.path}/none/log.jsonl')).removeStaleTemps();
  });

  test('a log replaced by another of the same length after the read is '
      'not replaced again: VAULT_CHANGED', () async {
    final file = File('${dir.path}/log.jsonl');
    await FileLogSink(file).create('{"h":1}');
    await expectLater(
      FileLogSink(_SwappedAfterRead(file)).appendLines(['{"x":1}']),
      refused('VAULT_CHANGED'),
    );
    expect(file.readAsStringSync(), '{"h":2}\n', reason: 'the other file');
    expect(tempsOf(file), isEmpty);
  });

  test('a temporary file that only vanished (removed by someone else) is '
      'not counted as stored', () async {
    final file = File('${dir.path}/log.jsonl');
    await FileLogSink(file).create('{"h":1}');
    final sink = FileLogSink(
      file,
      rename: (t, to) async {
        await t.delete();
        throw FileSystemException('no such file', t.path);
      },
    );
    await expectLater(
      sink.appendLines(['{"x":1}']),
      refused('VAULT_WRITE_FAILED'),
    );
    expect(file.readAsStringSync(), '{"h":1}\n');
  });

  test('encrypted vault: a failed batch\'s sealed leftover is removed at the '
      'next unlock, before its given-back numbers are used again', () async {
    final location = '${dir.path}/vault.hhosvault';
    var crash = true;
    final raw = FileLogSink(
      File(location),
      rename: (t, to) async {
        if (crash) throw const FileSystemException('crash before the move');
        await t.rename(to);
      },
    );
    final vault = EncryptedVault(raw: raw, location: location, newKdf: cheap);
    final opened = await vault.create(
      passphrase: pass,
      recoveryKey: newRecoveryKey(),
    );
    // The failed batch's own temporary file is removed after the failure;
    // one the delete could not remove is modelled by keeping a copy.
    final before = File(location).readAsBytesSync();
    await expectLater(
      opened.sink.appendLines(['{"op":"x","data":{}}']),
      refused('VAULT_WRITE_FAILED'),
    );
    expect(File(location).readAsBytesSync(), before);
    final stale = File('$location.aaaaaaaaaaaaaaaa.tmp')
      ..writeAsBytesSync([...before, ...utf8.encode('{"s":1}\n')]);
    opened.sink.close();
    crash = false;
    final again = await vault.unlock(pass);
    expect(stale.existsSync(), isFalse, reason: 'removed under the lock');
    expect(again.report.warnings, isEmpty);
    expect(tempsOf(File(location)), isEmpty);
    again.sink.close();
  });
}
