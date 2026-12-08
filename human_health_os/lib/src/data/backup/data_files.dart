/// Where backups and exports go (ladder F005). One interface, four
/// adapters: files beside the vault (desktop, phones), a browser download
/// and browser storage (web development builds), this tab's memory (web
/// builds that save nothing, G-32), and memory (tests). Pure Dart.
library;

import 'dart:async' show FutureOr;

import '../local/log_repository.dart' show MemoryLogSink;
import '../local/vault_envelope.dart' show OpenedEnvelope;
import '../local/vault_log.dart' show VaultFormatError;
import 'backup_bundle.dart';
import 'backup_head.dart';

enum DataFileKind { backup, export }

/// The detail of `RESTORE_NOT_SWITCHED` when the live vault changed after
/// it was checked (a write that landed while the session stopped, R026):
/// nothing was switched, the record saved meanwhile stays.
const vaultChangedBeforeSwitch = 'VAULT_CHANGED';

class SavedFile {
  const SavedFile({
    required this.id,
    required this.name,
    required this.bytes,
    required this.modified,
  });

  /// Adapter-specific handle (a path on desktop).
  final String id;
  final String name;
  final int bytes;
  final DateTime modified;
}

class RestoreOutcome {
  const RestoreOutcome({
    required this.records,
    required this.location,
    this.keptPrevious,
  });

  final int records;
  final String location;

  /// Where the vault that was replaced was kept (never deleted).
  final String? keptPrevious;
}

/// The kind of vault a restore may replace, and how its live content is
/// read for the "never replace records" check.
class RestoreTarget {
  /// A development log in plaintext.
  const RestoreTarget.plaintext() : _open = null;

  /// An encrypted vault, read with the key of the unlocked session.
  const RestoreTarget.encrypted(OpenedEnvelope Function(String raw) open)
    : _open = open;

  final OpenedEnvelope Function(String raw)? _open;

  bool get encrypted => _open != null;

  /// Throws `BACKUP_KIND_MISMATCH` unless [staged] is the same kind of
  /// vault: a plaintext backup never lands in an encrypted vault's place
  /// (it would store health data unencrypted), and the reverse cannot be
  /// read by a development build.
  void checkKind(StagedRestore staged) {
    if (staged.encrypted != encrypted) {
      throw const BackupError(
        'BACKUP_KIND_MISMATCH',
        'This backup is not the same kind (encrypted or not) as this vault',
      );
    }
    if (staged.needsKey) {
      throw const BackupError(
        'BACKUP_KEY_NEEDED',
        'An encrypted backup must be opened with its key first',
      );
    }
  }

  /// The check of the live vault before a staged write: a restore (or an
  /// import into an empty vault) is refused while [liveRaw] holds records
  /// ([refuseIfHolds]); an import that only appends to the vault
  /// ([StagedRestore.extendsLive], F005-S4, D-053) is refused unless the
  /// vault file is still exactly what it extends (`IMPORT_VAULT_CHANGED`):
  /// a record saved in between is never lost or overwritten.
  void checkLive(StagedRestore staged, String? liveRaw) {
    final base = staged.extendsLive;
    if (base == null) {
      refuseIfHolds(liveRaw);
      return;
    }
    if (!encrypted ||
        liveRaw == null ||
        liveRaw != base ||
        !staged.payload.startsWith(base)) {
      throw const BackupError(
        'IMPORT_VAULT_CHANGED',
        'The vault changed after the file was checked; nothing was changed',
      );
    }
  }

  /// Throws when restoring would replace records in [liveRaw] (see
  /// [refuseIfHasRecords]). For an encrypted vault, entries that cannot be
  /// read or are missing may be records: the restore is refused then too.
  void refuseIfHolds(String? liveRaw) {
    final open = _open;
    if (open == null || liveRaw == null || liveRaw.trim().isEmpty) {
      refuseIfHasRecords(liveRaw);
      return;
    }
    final OpenedEnvelope opened;
    try {
      opened = open(liveRaw);
    } catch (_) {
      throw const BackupError(
        'RESTORE_TARGET_HAS_RECORDS',
        'The vault on this device cannot be read with this session\'s key; it is not replaced',
      );
    }
    if (opened.unknown > 0) {
      throw BackupError(
        'RESTORE_TARGET_HAS_RECORDS',
        'This device holds ${opened.unknown} entries that cannot be read; restoring would replace them',
      );
    }
    refuseIfHasRecords(opened.inner);
  }
}

abstract interface class DataFiles {
  /// True when saved backups can be listed and restored here.
  bool get canRestore;

  /// True when a backup file the person chooses (a file chooser) is
  /// restored here: the browser, which cannot list files (G-29). Desktop
  /// and phones list the backups beside the vault instead.
  bool get restoresChosenFile;

  /// True when a restored vault is kept in the browser's localStorage
  /// (development web builds), which holds about 5 MB: a chosen backup
  /// larger than that is refused before it is read (R018).
  bool get keepsInBrowserStorage;

  /// True when nothing is saved in this build: a restored backup lives only
  /// in this tab's memory until it is closed or reloaded (web builds other
  /// than development, G-32). Such a build writes no backups or exports.
  bool get sessionOnly;

  /// False where an encrypted backup cannot be opened: the browser, where
  /// the vault cryptography does not run (D-016, G-32). Such a backup is
  /// refused before any key is asked for.
  bool get opensEncryptedBackups;

  /// True when the vault a restore would replace is encrypted. A backup of
  /// the other kind is refused before any key is asked for.
  bool get holdsEncryptedVault;

  /// Saves [text] and returns a human-readable location.
  Future<String> save(DataFileKind kind, String fileName, String text);

  /// Saved backups, newest first.
  Future<List<SavedFile>> backups();

  Future<String> read(SavedFile file);

  /// The first bytes of a listed backup, at most [backupHeadLimit], for its
  /// label (U061): the list never reads a whole backup. Read off the UI
  /// isolate where the platform allows (desktop and phones). Throws when
  /// the file cannot be read.
  Future<BackupHead> readHead(SavedFile file);

  /// The last steps of the restore gate (§36.3): write the staged payload
  /// beside the vault, verify the written copy, keep the old vault, switch.
  /// Refuses (`RESTORE_TARGET_HAS_RECORDS`) when the live vault holds
  /// records: a restore never replaces real history. [beforeSwitch] runs
  /// right before the live vault is moved: the session must stop writing
  /// from then on, whatever happens next, and the adapter waits for it
  /// (the writes already in flight land first). The live vault is then
  /// read again right before the switch: if it is no longer what was
  /// checked (a record saved meanwhile), nothing is switched and the
  /// staged copy is dropped (`RESTORE_NOT_SWITCHED`, R026). Throws `RESTORE_NOT_SWITCHED`
  /// when no file could be moved (nothing changed), and
  /// `RESTORE_SWITCH_FAILED` when the restored copy cannot be moved into
  /// place after the previous vault was moved aside; that vault is then put
  /// back where it was (or its kept path is reported).
  Future<RestoreOutcome> restore(
    StagedRestore staged, {
    required DateTime now,
    FutureOr<void> Function()? beforeSwitch,
  });
}

/// `yyyyMMddTHHmmssZ`, safe in file names on every platform.
String fileStamp(DateTime t) {
  final u = t.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${u.year}${two(u.month)}${two(u.day)}T${two(u.hour)}${two(u.minute)}${two(u.second)}Z';
}

String backupFileName(String vaultId, DateTime t) =>
    'human-os-backup-${_safeIdPart(vaultId)}-${fileStamp(t)}.hhosbackup.json';

/// The first 8 characters of a vault id, kept to letters, digits and '-'
/// (an id read from a damaged file never shapes a path; R005).
String _safeIdPart(String vaultId) {
  final part = vaultId.length > 8 ? vaultId.substring(0, 8) : vaultId;
  return part.replaceAll(RegExp(r'[^A-Za-z0-9-]'), '_');
}

String exportFileName(DateTime t) => 'human-os-export-${fileStamp(t)}.json';

final RegExp _stampInName = RegExp(r'(\d{8}T\d{6}Z)\.hhosbackup\.json$');

/// Newest first by the time in the file name (falling back to the file
/// time), never by the whole name: its vault-id prefix would group backups
/// of different vaults (review finding).
int newestBackupFirst(SavedFile a, SavedFile b) {
  String key(SavedFile f) =>
      _stampInName.firstMatch(f.name)?.group(1) ?? fileStamp(f.modified);
  final c = key(b).compareTo(key(a));
  return c != 0 ? c : b.name.compareTo(a.name);
}

/// Memory adapter for tests: keeps files in a map and restores into a
/// replaceable text slot.
class MemoryDataFiles implements DataFiles {
  MemoryDataFiles({
    this.vaultText,
    this.target = const RestoreTarget.plaintext(),
    this.restoresChosenFile = false,
    this.opensEncryptedBackups = true,
    this.keepsInBrowserStorage = false,
  });

  /// Tests of the development browser build set this.
  @override
  final bool keepsInBrowserStorage;

  final RestoreTarget target;

  /// Tests of the browser's flow set this (a file chooser, no list).
  @override
  final bool restoresChosenFile;

  @override
  final bool opensEncryptedBackups;

  @override
  bool get sessionOnly => false;

  final Map<String, String> files = {};
  final Map<String, DateTime> times = {};

  /// The "live vault" a restore replaces.
  String? vaultText;
  String? kept;

  @override
  bool get canRestore => true;

  @override
  bool get holdsEncryptedVault => target.encrypted;

  @override
  Future<String> save(DataFileKind kind, String fileName, String text) async {
    final id = '${kind.name}/$fileName';
    files[id] = text;
    times[id] = DateTime.now().toUtc();
    return 'memory:$id';
  }

  @override
  Future<List<SavedFile>> backups() async => [
    for (final e in files.entries)
      if (e.key.startsWith('backup/'))
        SavedFile(
          id: e.key,
          name: e.key.substring('backup/'.length),
          bytes: e.value.length,
          modified: times[e.key]!,
        ),
  ]..sort(newestBackupFirst);

  /// Whole reads ([read]) so far: tests.
  int wholeReads = 0;

  /// Bytes read by [readHead] so far, per file id: tests.
  final Map<String, int> headBytesRead = {};

  @override
  Future<String> read(SavedFile file) async {
    wholeReads++;
    return files[file.id]!;
  }

  @override
  Future<BackupHead> readHead(SavedFile file) async {
    final head = headOfText(files[file.id]!);
    headBytesRead.update(
      file.id,
      (n) => n + head.bytes.length,
      ifAbsent: () => head.bytes.length,
    );
    return head;
  }

  @override
  Future<RestoreOutcome> restore(
    StagedRestore staged, {
    required DateTime now,
    FutureOr<void> Function()? beforeSwitch,
  }) async {
    target.checkKind(staged);
    target.checkLive(staged, vaultText);
    staged.verifyWritten(staged.payload);
    final checked = vaultText;
    await beforeSwitch?.call();
    // A write that landed while this session stopped: nothing is switched.
    if (vaultText != checked) {
      throw const BackupError('RESTORE_NOT_SWITCHED', vaultChangedBeforeSwitch);
    }
    kept = vaultText;
    vaultText = staged.payload;
    return RestoreOutcome(
      records: staged.state!.records.length,
      location: 'memory',
      keptPrevious: kept == null ? null : 'memory:before-restore',
    );
  }
}

/// Web builds that save nothing (G-32): a chosen backup is restored into
/// this tab's memory, through the same gate, and the session reopens on it.
/// Nothing is written anywhere; the data is gone when the tab closes.
class SessionDataFiles implements DataFiles {
  SessionDataFiles(this.sink, {this.opensEncryptedBackups = false});

  /// The memory store of this session; a restore replaces its text.
  final MemoryLogSink sink;

  /// What this tab held before the last restore (never records: a restore
  /// is refused while it holds any). Reloading the tab goes back to empty.
  String? previous;

  @override
  final bool opensEncryptedBackups;

  @override
  bool get canRestore => false;

  @override
  bool get restoresChosenFile => true;

  /// Kept in this tab's memory only.
  @override
  bool get keepsInBrowserStorage => false;

  @override
  bool get sessionOnly => true;

  @override
  bool get holdsEncryptedVault => false;

  @override
  Future<String> save(DataFileKind kind, String fileName, String text) =>
      throw StateError('This build saves no files (G-32)');

  @override
  Future<List<SavedFile>> backups() async => const [];

  @override
  Future<String> read(SavedFile file) =>
      throw StateError('This build lists no backups');

  @override
  Future<BackupHead> readHead(SavedFile file) =>
      throw StateError('This build lists no backups');

  @override
  Future<RestoreOutcome> restore(
    StagedRestore staged, {
    required DateTime now,
    FutureOr<void> Function()? beforeSwitch,
  }) async {
    const RestoreTarget.plaintext().checkKind(staged);
    final checked = sink.text;
    refuseIfHasRecords(checked);
    staged.verifyWritten(staged.payload);
    await beforeSwitch?.call();
    if (sink.text != checked) {
      throw const BackupError('RESTORE_NOT_SWITCHED', vaultChangedBeforeSwitch);
    }
    previous = sink.text;
    sink.text = staged.payload;
    return RestoreOutcome(
      records: staged.state!.records.length,
      location: 'memory',
    );
  }
}

/// Named text slots (the browser's localStorage); pure Dart so the browser
/// restore steps are tested on the VM.
abstract interface class TextSlots {
  String? get(String key);

  /// May throw (a full browser storage); nothing is changed then.
  void set(String key, String value);
  void remove(String key);
}

/// The last steps of the restore gate for a development vault kept in
/// browser storage under [vaultKey] (G-29): the payload is written to a
/// staging slot and read back, the previous content is kept under
/// `<vaultKey>.before-restore-<time>` (never deleted, never over an earlier
/// kept copy), then the vault slot
/// is replaced and read back. Same refusals as the desktop adapter.
Future<RestoreOutcome> restoreIntoSlots(
  TextSlots slots,
  String vaultKey,
  StagedRestore staged, {
  required DateTime now,
  FutureOr<void> Function()? beforeSwitch,
}) async {
  const RestoreTarget.plaintext().checkKind(staged);
  final live = slots.get(vaultKey);
  refuseIfHasRecords(live);
  final restoring = '$vaultKey.restoring';
  try {
    slots.set(restoring, staged.payload);
    staged.verifyWritten(slots.get(restoring) ?? '');
  } catch (_) {
    _quietRemove(slots, restoring);
    rethrow;
  }
  // From here the vault slot changes: this session stops writing first,
  // and the writes already in flight land (R026).
  try {
    await beforeSwitch?.call();
  } catch (_) {
    _quietRemove(slots, restoring);
    rethrow;
  }
  // Read again right before the switch: a record saved meanwhile is never
  // replaced; nothing is switched.
  if (slots.get(vaultKey) != live) {
    _quietRemove(slots, restoring);
    throw const BackupError('RESTORE_NOT_SWITCHED', vaultChangedBeforeSwitch);
  }
  String? kept;
  if (live != null) {
    // Never over an earlier kept copy: a second restore in the same second
    // moves on until its name is free (like the desktop checkpoints).
    var stamp = now;
    String asideAt(DateTime t) => '$vaultKey.before-restore-${fileStamp(t)}';
    while (slots.get(asideAt(stamp)) != null) {
      stamp = stamp.add(const Duration(seconds: 1));
    }
    final aside = asideAt(stamp);
    try {
      slots.set(aside, live);
    } catch (_) {
      _quietRemove(slots, restoring);
      throw const BackupError('RESTORE_NOT_SWITCHED', '');
    }
    kept = aside;
  }
  // The staged copy is dropped first: browser storage is small.
  _quietRemove(slots, restoring);
  try {
    slots.set(vaultKey, staged.payload);
    staged.verifyWritten(slots.get(vaultKey) ?? '');
  } catch (_) {
    // Never leave the vault slot with something else: put the previous
    // content back (it is also kept under [kept]).
    try {
      if (live == null) {
        slots.remove(vaultKey);
      } else {
        slots.set(vaultKey, live);
      }
    } catch (_) {
      // It stays under [kept]; the message says so.
    }
    if (kept == null) throw const BackupError('RESTORE_NOT_SWITCHED', '');
    throw BackupError(
      'RESTORE_SWITCH_FAILED',
      slots.get(vaultKey) == live ? '' : kept,
    );
  }
  return RestoreOutcome(
    records: staged.state!.records.length,
    location: vaultKey,
    keptPrevious: kept,
  );
}

void _quietRemove(TextSlots slots, String key) {
  try {
    slots.remove(key);
  } catch (_) {
    // A leftover staged copy is harmless.
  }
}

/// Throws when a restore would replace health records in [liveVaultText]:
/// `RESTORE_TARGET_NEWER` for a vault written by a newer app (it holds data
/// this version cannot see), `RESTORE_TARGET_HAS_RECORDS` when it holds any
/// record, readable or not. Only a vault without a single record line (for
/// example a fresh one, or a file that is not a vault at all) may be
/// replaced; the adapter keeps it instead of deleting it.
void refuseIfHasRecords(String? liveVaultText) {
  if (liveVaultText == null || liveVaultText.trim().isEmpty) return;
  // Record lines count even when replay skips them (e.g. a damaged profile
  // line makes every record UNKNOWN_PROFILE): they are still someone's data.
  var records = _recordLines(liveVaultText);
  try {
    final parsed = parseLiveRecordCount(liveVaultText);
    if (parsed > records) records = parsed;
  } on VaultFormatError catch (e) {
    if (e.code == 'VAULT_NEWER' || e.code == 'RECORD_SCHEMA_NEWER') {
      throw const BackupError(
        'RESTORE_TARGET_NEWER',
        'The data on this device was written by a newer Human OS',
      );
    }
  } catch (_) {
    // Unparseable: the raw record-line count above decides.
  }
  if (records > 0) {
    throw BackupError(
      'RESTORE_TARGET_HAS_RECORDS',
      'This device already holds $records records; restoring would replace them',
    );
  }
}

/// Lines that look like stored records, counted without trusting the rest
/// of the file (used when the vault cannot be parsed).
int _recordLines(String text) =>
    text.split('\n').where((l) => l.contains('"op":"record.append"')).length;
