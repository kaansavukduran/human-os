// U061 review: the head scan against the restore's whole parse.
//
// A label read from the head must not say a kind the restore's whole parse
// (`backupKindOfText`, as `stageRestore`) would refuse when the head already
// shows why: text after the manifest that breaks JSON, or bytes that are
// not UTF-8, within the first `backupHeadLimit` bytes. On the U061 code such
// files were labelled from their manifest alone ("Not encrypted" or
// "Encrypted"). Also adversarial inputs the scan already handled: a
// `manifest` key inside a string, escaped keys, nested objects, a head cut
// inside an escape or a multi-byte character, and a random fuzz.
//
// Synthetic data only.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/data/backup/backup_bundle.dart'
    show backupEncryptionEnvelope, backupEncryptionNone, backupFormat;
import 'package:human_health_os/src/data/backup/backup_head.dart';

const plainManifest =
    '{"format": "$backupFormat", "format_version": 1, '
    '"encryption": "$backupEncryptionNone"}';
const encManifest =
    '{"format": "$backupFormat", "format_version": 1, '
    '"encryption": "$backupEncryptionEnvelope"}';

/// The first [backupHeadLimit] bytes of [text], which goes on past them.
BackupKind headKind(String text) {
  final b = utf8.encode(text);
  expect(b.length, greaterThan(backupHeadLimit));
  return backupKindOfHead(
    BackupHead(Uint8List.fromList(b.sublist(0, backupHeadLimit)), whole: false),
  );
}

String long(String s) => s + 'p' * (2 * backupHeadLimit);

void main() {
  test('the envelope name used here is the app\'s', () {
    expect(
      backupKindOfText('{"manifest": $encManifest, "payload": ""}'),
      BackupKind.encrypted,
    );
  });

  test('text after the manifest that breaks JSON within the head: not a '
      'backup, as the whole parse says, not the manifest\'s kind', () {
    for (final m in [plainManifest, encManifest]) {
      for (final after in [
        ' x "payload": "',
        ': "payload": "',
        ', "payload" "',
        ', "payload": x"',
        ', payload": "',
        ', "payload": "\\q',
        ', "payload": "\u0001',
        '} {"payload": "',
        ', , "payload": "',
      ]) {
        final text = long('{"manifest": $m$after');
        expect(backupKindOfText(text), BackupKind.notABackup, reason: after);
        expect(headKind(text), BackupKind.notABackup, reason: after);
      }
    }
  });

  test('a small backup followed by bytes that break JSON (zeros a truncate '
      'adds) within the head: not a backup', () {
    final text = '{"manifest": $plainManifest, "payload": ""}\n';
    final b = Uint8List(backupHeadLimit)..setAll(0, utf8.encode(text));
    expect(
      backupKindOfHead(BackupHead(b, whole: false)),
      BackupKind.notABackup,
    );
    // Whitespace instead of zeros is one JSON document: its kind.
    final ws = Uint8List(backupHeadLimit)
      ..fillRange(0, backupHeadLimit, 0x20)
      ..setAll(0, utf8.encode(text));
    expect(backupKindOfHead(BackupHead(ws, whole: false)), BackupKind.plain);
  });

  test('bytes that are not UTF-8 after the manifest within the head: '
      'unknown, as a whole read that fails', () {
    final b = utf8.encode(long('{"manifest": $plainManifest, "payload": "'));
    b[200] = 0xFF;
    expect(
      backupKindOfHead(
        BackupHead(
          Uint8List.fromList(b.sublist(0, backupHeadLimit)),
          whole: false,
        ),
      ),
      BackupKind.unknown,
    );
  });

  test('a head cut inside an escape or a multi-byte character after the '
      'manifest keeps the manifest\'s kind', () {
    final start = '{"manifest": $plainManifest, "payload": "';
    final n = utf8.encode(start).length;
    final fill = 'p' * (backupHeadLimit - n - 1);
    // ü is two bytes: the head ends after its first.
    expect(headKind('$start$fillü${'p' * 100}"}'), BackupKind.plain);
    // The head ends just after a backslash, then inside \u00.
    expect(headKind('$start$fill\\n${'p' * 100}"}'), BackupKind.plain);
    expect(
      headKind('$start${fill.substring(3)}\\u00e9${'p' * 100}"}'),
      BackupKind.plain,
    );
  });

  test('a manifest cut inside an escape or a multi-byte character: '
      'unknown', () {
    for (final tail in ['ü', '\\n', '\\u00e9']) {
      final pre = '{"manifest": {"s": "';
      final n = utf8.encode(pre).length;
      final text =
          '$pre${'q' * (backupHeadLimit - n - 1)}$tail", '
          '"format": "hhos-backup", "encryption": "none-dev-only"}, '
          '"payload": "${'p' * 100}"}';
      expect(headKind(text), BackupKind.unknown, reason: tail);
      expect(backupKindOfText(text), BackupKind.plain);
    }
  });

  test('"manifest" inside a string, escaped keys and nested objects are '
      'read as JSON reads them', () {
    // The first key is "payload"; "manifest" appears only in its string.
    final inString = jsonEncode('{"manifest": $plainManifest, ');
    expect(
      headKind(
        long('{"payload": ${inString.substring(0, inString.length - 1)}'),
      ),
      BackupKind.unknown,
    );
    // An escaped key that is "manifest" once decoded.
    expect(
      headKind(long('{"\\u006danifest": $plainManifest, "payload": "')),
      BackupKind.plain,
    );
    // A key that only looks like it.
    expect(
      headKind(long('{"manifest ": $plainManifest, "payload": "')),
      BackupKind.unknown,
    );
    // Nested objects with braces in strings; a duplicate encryption key
    // inside the manifest: the last wins, as in the whole parse.
    const nested =
        '{"format": "$backupFormat", "x": {"y": {"z": "}}}{{"}}, '
        '"encryption": "$backupEncryptionEnvelope", '
        '"encryption": "$backupEncryptionNone"}';
    final text = '${long('{"manifest": $nested, "payload": "')}"}';
    expect(headKind(text), BackupKind.plain);
    expect(backupKindOfText(text), BackupKind.plain);
  });

  test('fuzz: a confident label from the head agrees with the whole parse '
      'whenever nothing past the head breaks the file', () {
    final r = Random(61);
    final base =
        '{"manifest": {"format": "hhos-backup", "format_version": 1, '
        '"encryption": "none-dev-only", "s": "a}\\"{b\\\\\\u0041ü"}, '
        '"payload": "${'p' * (2 * backupHeadLimit)}"}';
    const alphabet = '{}[]":,\\ ufmanifest0123';
    var checked = 0;
    for (var n = 0; n < 20000; n++) {
      final chars = base.substring(0, 200).split('');
      for (var j = 1 + r.nextInt(3); j > 0; j--) {
        final at = r.nextInt(160);
        final c = alphabet[r.nextInt(alphabet.length)];
        switch (r.nextInt(3)) {
          case 0:
            chars[at] = c;
          case 1:
            chars.insert(at, c);
          default:
            chars.removeAt(at);
        }
      }
      final text = chars.join() + base.substring(200);
      final head = headKind(text);
      if (head == BackupKind.unknown) continue;
      final full = backupKindOfText(text);
      // Past the head come only the payload's letters and its closing
      // quote and brace. A mutation that left an array or object open
      // before them breaks the file only at its end, which no head sees.
      if (full != head && _openAtEnd(text)) continue;
      checked++;
      expect(head, full, reason: text.substring(0, 160));
    }
    expect(checked, greaterThan(1000));
  });
}

/// True when [text] up to the payload's letters is the start of a JSON
/// document that the payload's closing quote and brace do not close.
bool _openAtEnd(String text) {
  final cut = text.indexOf('pppp');
  final start = cut < 0 ? text : text.substring(0, cut);
  try {
    json.decoder
        .startChunkedConversion(
          ChunkedConversionSink<Object?>.withCallback((_) {}),
        )
        .add(start);
  } on FormatException catch (_) {
    return false; // broken within the head: the head must say so
  }
  try {
    jsonDecode('$start"}');
    return false;
  } on FormatException catch (_) {
    return true;
  }
}
