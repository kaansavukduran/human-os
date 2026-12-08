/// A listed backup's label from the start of its file only (U061).
///
/// A bundle is written manifest first (`{"manifest": {…}, "payload": …}`,
/// see `backup_bundle.dart`), and the manifest is a few hundred bytes while
/// the payload is the whole vault log. The list of backups therefore reads
/// at most [backupHeadLimit] bytes of each file and takes its kind from the
/// manifest found there. When the manifest is not complete in those bytes
/// (or another key comes first) the kind is unknown: never a guess.
///
/// Pure Dart (no IO): reading the bytes is the adapter's job.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'backup_bundle.dart'
    show backupEncryptionEnvelope, backupEncryptionNone, backupFormat;

/// The most bytes read from the start of a backup for its label.
const int backupHeadLimit = 16 * 1024;

/// What a listed backup is, from its manifest.
enum BackupKind {
  /// The manifest names the encrypted envelope.
  encrypted,

  /// The manifest names a development (unencrypted) bundle.
  plain,

  /// The file was read and is not a backup: not a JSON object, or its
  /// manifest is not a Human OS backup manifest. It cannot be restored.
  notABackup,

  /// Not known: the manifest is not within the bytes read, or it names an
  /// encryption this app does not know. Never guessed to be either kind.
  unknown,
}

/// The first bytes of a backup file: at most [backupHeadLimit].
class BackupHead {
  BackupHead(this.bytes, {required this.whole})
    : fingerprint = sha256.convert(bytes).toString();

  /// The bytes read from the start of the file.
  final Uint8List bytes;

  /// True when [bytes] are the whole file.
  final bool whole;

  /// A hash of [bytes]: a file changed in its first bytes (its manifest)
  /// has a new one, even at the same size and modified time.
  final String fingerprint;
}

/// The head of [text] as a file of UTF-8 bytes would give it: its first
/// [limit] bytes, without encoding the rest (memory adapters).
BackupHead headOfText(String text, {int limit = backupHeadLimit}) {
  final prefix = text.length > limit ? text.substring(0, limit) : text;
  final encoded = utf8.encode(prefix);
  final whole = prefix.length == text.length && encoded.length <= limit;
  return BackupHead(
    encoded.length > limit
        ? Uint8List.fromList(encoded.sublist(0, limit))
        : encoded,
    whole: whole,
  );
}

/// The kind of a whole backup's text: from its manifest, as the restore
/// reads it (`readBackup`): a JSON object whose `manifest` has the backup
/// `format`. Used where the whole file is read anyway (the copy out).
BackupKind backupKindOfText(String text) {
  final Object? doc;
  try {
    doc = jsonDecode(text);
  } catch (_) {
    return BackupKind.notABackup;
  }
  return _kindOfDoc(doc);
}

BackupKind _kindOfDoc(Object? doc) {
  final m = doc is Map ? doc['manifest'] : null;
  return m is Map ? _kindOfManifest(m) : BackupKind.notABackup;
}

BackupKind _kindOfManifest(Map<Object?, Object?> m) {
  if (m['format'] != backupFormat) return BackupKind.notABackup;
  return switch (m['encryption']) {
    backupEncryptionEnvelope => BackupKind.encrypted,
    backupEncryptionNone => BackupKind.plain,
    _ => BackupKind.unknown,
  };
}

/// The kind of a backup from its [head] alone. The whole file in the head:
/// as [backupKindOfText]. Otherwise only the first key of the document is
/// looked at: `manifest` with a complete object gives its kind; any other
/// first key, or a manifest cut off by the head's end, is unknown. Text
/// that already breaks JSON anywhere within the head, also after the
/// manifest, is not a backup; bytes that are not UTF-8 are unknown (the
/// whole read would fail: "could not be read"). A later duplicate
/// `manifest` key past the head cannot be seen: the label is the first
/// manifest's claim.
BackupKind backupKindOfHead(BackupHead head) {
  final b = head.bytes;
  if (head.whole) {
    final String text;
    try {
      text = utf8.decode(b);
    } catch (_) {
      return BackupKind.unknown;
    }
    return backupKindOfText(text);
  }
  // Anywhere in the head, also after the manifest (U061 review): bytes
  // that are not UTF-8 make the whole read fail, and text that already
  // breaks JSON is not one document, so the restore refuses it whatever
  // its manifest says.
  final broken = _breakInHead(b);
  if (broken != null) return broken;
  var i = 0;
  // A byte order mark, as Dart's UTF-8 decoder drops it.
  if (b.length >= 3 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF) i = 3;
  int skip(int at) {
    while (at < b.length &&
        (b[at] == 0x20 || b[at] == 0x0A || b[at] == 0x0D || b[at] == 0x09)) {
      at++;
    }
    return at;
  }

  i = skip(i);
  if (i == b.length) return BackupKind.unknown;
  if (b[i] != _openBrace) return BackupKind.notABackup;
  i = skip(i + 1);
  if (i == b.length) return BackupKind.unknown;
  if (b[i] != _quote) return BackupKind.notABackup;
  final keyEnd = _stringEnd(b, i);
  if (keyEnd < 0) return BackupKind.unknown;
  final Object? key;
  try {
    key = jsonDecode(utf8.decode(b.sublist(i, keyEnd)));
  } on FormatException catch (_) {
    return BackupKind.unknown;
  }
  // The manifest may come later in a file this app did not write.
  if (key != 'manifest') return BackupKind.unknown;
  i = skip(keyEnd);
  if (i == b.length) return BackupKind.unknown;
  if (b[i] != _colon) return BackupKind.notABackup;
  i = skip(i + 1);
  if (i == b.length) return BackupKind.unknown;
  if (b[i] != _openBrace) return BackupKind.notABackup;
  final end = _objectEnd(b, i);
  if (end < 0) return BackupKind.unknown;
  final String manifestText;
  try {
    manifestText = utf8.decode(b.sublist(i, end));
  } on FormatException catch (_) {
    return BackupKind.unknown;
  }
  final Object? m;
  try {
    m = jsonDecode(manifestText);
  } on FormatException catch (_) {
    return BackupKind.notABackup;
  }
  return m is Map ? _kindOfManifest(m) : BackupKind.notABackup;
}

/// [BackupKind.unknown] when [b] is not UTF-8 (a character cut by the
/// head's end is not counted), [BackupKind.notABackup] when its text
/// already breaks JSON, null when it can be the start of a JSON document.
/// Neither decoder is closed: the rest of the file is not known.
BackupKind? _breakInHead(Uint8List b) {
  final text = StringBuffer();
  try {
    utf8.decoder
        .startChunkedConversion(StringConversionSink.fromStringSink(text))
        .add(b);
  } on FormatException catch (_) {
    return BackupKind.unknown;
  }
  try {
    json.decoder
        .startChunkedConversion(
          ChunkedConversionSink<Object?>.withCallback((_) {}),
        )
        .add(text.toString());
  } on FormatException catch (_) {
    return BackupKind.notABackup;
  }
  return null;
}

const int _openBrace = 0x7B;
const int _closeBrace = 0x7D;
const int _quote = 0x22;
const int _backslash = 0x5C;
const int _colon = 0x3A;

/// The index just past the JSON string starting at [start] (a quote), or
/// -1 when it does not end within [b]. Structural characters are ASCII and
/// never part of a multi-byte UTF-8 sequence, so bytes are scanned as is.
int _stringEnd(Uint8List b, int start) {
  for (var i = start + 1; i < b.length; i++) {
    if (b[i] == _backslash) {
      i++;
    } else if (b[i] == _quote) {
      return i + 1;
    }
  }
  return -1;
}

/// The index just past the JSON object starting at [start] (a brace), or
/// -1 when it does not close within [b].
int _objectEnd(Uint8List b, int start) {
  var depth = 0;
  for (var i = start; i < b.length; i++) {
    final c = b[i];
    if (c == _quote) {
      final e = _stringEnd(b, i);
      if (e < 0) return -1;
      i = e - 1;
    } else if (c == _openBrace) {
      depth++;
    } else if (c == _closeBrace) {
      depth--;
      if (depth == 0) return i + 1;
    }
  }
  return -1;
}

/// Kinds already worked out, kept in memory for as long as the adapter
/// they were read through (one per vault or session): a Your data card
/// built again (Today left and opened again, a restart of the page) does
/// not work them out again (U061). Keyed by file id, modified time, size
/// and the hash of the head, so a file changed in place at the same size
/// and time loses its old label. Nothing here is written anywhere.
class BackupKindCache {
  BackupKindCache._();

  static final Expando<BackupKindCache> _forAdapter = Expando('backup kinds');

  /// The cache of [adapter] (any object: one per `DataFiles`).
  static BackupKindCache of(Object adapter) =>
      _forAdapter[adapter] ??= BackupKindCache._();

  final Map<String, (String, BackupKind)> _byId = {};

  /// How many heads were worked out (not taken from the cache): tests.
  int worked = 0;

  /// The kind of the file [id] with [head]. An unknown kind is not kept:
  /// it is worked out again on the next refresh.
  BackupKind kindOf({
    required String id,
    required DateTime modified,
    required int size,
    required BackupHead head,
  }) {
    final key = '${modified.toIso8601String()}|$size|${head.fingerprint}';
    final kept = _byId[id];
    if (kept != null && kept.$1 == key) return kept.$2;
    worked++;
    final kind = backupKindOfHead(head);
    if (kind == BackupKind.unknown) {
      _byId.remove(id);
    } else {
      _byId[id] = (key, kind);
    }
    return kind;
  }

  /// Forgets files no longer listed: the cache holds one entry per listed
  /// backup at most.
  void keepOnly(Iterable<String> ids) {
    final keep = ids.toSet();
    _byId.removeWhere((id, _) => !keep.contains(id));
  }
}
