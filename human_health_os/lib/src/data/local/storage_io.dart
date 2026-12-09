/// Native (dart:io) storage on desktop: the encrypted vault for staging,
/// production and portable builds (F006), the plaintext log for development
/// installs. On Android and iOS the native side reports the app's private
/// folder at start (M001, [loadMobileAppDataDir]); without it the app falls
/// back to memory with a notice.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' show Random;
import 'dart:typed_data';

import 'package:flutter/services.dart' show MethodChannel;

import '../../config/app_config.dart';
import '../../domain/ports/health_repository.dart';
import '../backup/data_files.dart' show RestoreTarget, fileStamp;
import '../backup/data_files_io.dart';
import '../crypto/vault_crypto.dart';
import 'directory_sync_io.dart';
import 'encrypted_vault.dart';
import 'vault_envelope.dart' show EncryptedLogSink;
import 'log_repository.dart';
import 'sealed_preferences.dart';
import 'storage_status.dart';
import 'vault_lock_io.dart';
import 'vault_log.dart' show decodeLogBytes;

export 'storage_status.dart';

final Random _tempRandom = Random.secure();

/// `<target>.<16 hex characters>.tmp` beside [target] (S003; S006 for the
/// preferences): one name per write, to be made with an exclusive create.
File _newTempBeside(File target) {
  final hex = StringBuffer();
  for (var i = 0; i < 8; i++) {
    hex.write(_tempRandom.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return File('${target.path}.$hex.tmp');
}

/// Whether [name] is a temporary file of [target]: one of
/// [_newTempBeside], or `<target>.tmp` as builds before S003 (the log) and
/// S006 (the preferences) named it.
bool _isTempNameOf(File target, String name) {
  final base = target.uri.pathSegments.last;
  if (name == '$base.tmp') return true;
  return name.startsWith(base) &&
      RegExp(r'^\.[0-9a-f]{16}\.tmp$').hasMatch(name.substring(base.length));
}

/// Removes every temporary file of [target] in its folder ([_isTempNameOf])
/// except those in [live] (this store's own writes in flight, checked at
/// the moment of each delete). One that cannot be removed stays; never
/// throws.
///
/// Off the UI isolate (S007, S006 review F-4): the folder is listed in a
/// short-lived background isolate ([Isolate.run]), so a large or slow
/// folder (`HHOS_DATA_DIR` on a network share) never holds the screen.
/// Where no isolate can be started, it is listed here.
Future<void> _removeTempsOf(File target, Set<String> live) async {
  List<String> found;
  try {
    found = await Isolate.run(() => _tempsOf(target));
  } catch (_) {
    found = _tempsOf(target);
  }
  for (final path in found) {
    if (live.contains(path)) continue;
    try {
      await File(path).delete();
    } catch (_) {
      // Left: never read or renamed; tried again at the next open.
    }
  }
}

/// The paths of [target]'s temporary files in its folder; none when the
/// folder cannot be listed.
List<String> _tempsOf(File target) {
  try {
    final dir = target.parent;
    if (!dir.existsSync()) return const [];
    return [
      for (final e in dir.listSync(followLinks: false))
        if (e is File && _isTempNameOf(target, e.uri.pathSegments.last)) e.path,
    ];
  } catch (_) {
    return const [];
  }
}

class FileLogSink
    implements
        LogSink,
        BatchLogSink,
        FirstLineReadable,
        FirstLineReplaceable,
        SizedLogStore,
        StaleTempStore,
        VerifiedReplaceable {
  FileLogSink(
    this.file, {
    Future<void> Function(File tmp, String to)? rename,
    DirectorySync directorySync = syncDirectory,
    this.syncWait = directorySyncWait,
  }) : _rename = rename ?? _renameFile,
       _syncDirectory = directorySync;

  final File file;

  /// Flushes the folder after each rename (S002, F-3); tests inject it.
  final DirectorySync _syncDirectory;

  /// How long a write waits for that flush (S003, S002 review R-6).
  final Duration syncWait;

  static Future<void> _renameFile(File tmp, String to) => tmp.rename(to);

  /// Moves the temp file over the vault in one step (POSIX rename(2); on
  /// Windows Dart's rename replaces an existing file). Tests replace it to
  /// simulate a crash before the move.
  final Future<void> Function(File tmp, String to) _rename;

  /// A temporary file of its own for one write (S003, I003 review F-3):
  /// `<log>.<16 hex characters>.tmp` beside the log, made with an exclusive
  /// create, so a write only ever renames the file it has just written
  /// itself. A leftover of an earlier write (a delete that failed, a
  /// crash) is never truncated, reused or renamed over the log; no reader
  /// opens it; [removeStaleTemps] removes it when the log is opened.
  File _newTemp() => _newTempBeside(file);

  /// Whether [name] is a temporary file of this log: one of [_newTemp], or
  /// `<log>.tmp` as builds before S003 named it.
  bool isTempName(String name) => _isTempNameOf(file, name);

  /// Writes [bytes] to a new temporary file ([_newTemp]) with a flush.
  /// On a failure the file, if this call made it, is removed again.
  Future<File> _writeTemp(List<int> bytes) async {
    final tmp = _newTemp();
    var made = false;
    try {
      await tmp.create(exclusive: true);
      made = true;
      await tmp.writeAsBytes(bytes, flush: true);
      return tmp;
    } catch (_) {
      if (made) await _deleteQuietly(tmp);
      rethrow;
    }
  }

  /// Removes temporary files of this log left by earlier writes (S003,
  /// I003 review F-3): called when the log is opened, which for an
  /// encrypted vault is after its single-instance lock is held. One that
  /// cannot be removed stays where it is and is still never read or
  /// renamed. Never throws.
  @override
  Future<void> removeStaleTemps() async {
    try {
      final dir = file.parent;
      if (!await dir.exists()) return;
      await for (final e in dir.list(followLinks: false)) {
        if (e is File && isTempName(e.uri.pathSegments.last)) {
          await _deleteQuietly(e);
        }
      }
    } catch (_) {
      // Left: never read, never renamed over the log.
    }
  }

  @override
  Future<String?> read() async =>
      await file.exists() ? decodeLogBytes(await file.readAsBytes()) : null;

  @override
  Future<int?> size() async => await file.exists() ? await file.length() : null;

  /// Reads up to the first newline only (S006): a few hundred bytes for a
  /// vault's line 1, in small chunks, never more than [_headLimit].
  @override
  Future<String?> firstLine() async {
    if (!await file.exists()) return null;
    final raf = await file.open();
    try {
      final head = BytesBuilder(copy: false);
      while (head.length < _headLimit) {
        final chunk = await raf.read(_headChunk);
        if (chunk.isEmpty) break;
        final cut = chunk.indexOf(0x0A);
        if (cut >= 0) {
          head.add(Uint8List.sublistView(chunk, 0, cut));
          break;
        }
        head.add(chunk);
      }
      return decodeLogBytes(head.takeBytes());
    } finally {
      await raf.close();
    }
  }

  static const int _headChunk = 4096;
  static const int _headLimit = 1 << 20;

  @override
  Future<void> create(String text) async {
    await file.parent.create(recursive: true);
    // Write to a temp file and rename, so a crash never leaves a half header.
    final tmp = await _writeTemp(utf8.encode('$text\n'));
    await tmp.rename(file.path);
    await syncParentOf(file, _syncDirectory, wait: syncWait);
  }

  /// Appends to the existing log only. A vault file that disappeared (moved
  /// by a restore that failed half-way, or deleted outside the app) is
  /// never re-created by an append: that would start a file without a
  /// header, and later entries would be unreadable (review finding).
  @override
  Future<void> appendLine(String line) async {
    if (!await file.exists()) throw const StorageWriteRefused('VAULT_MISSING');
    final RandomAccessFile raf;
    try {
      raf = await file.open(mode: FileMode.append);
    } on FileSystemException {
      // Not opened (a lock held by another program, permissions): nothing
      // was written, so the caller may reuse what it reserved for the line.
      throw const StorageWriteRefused('VAULT_WRITE_REFUSED');
    }
    try {
      await raf.writeString('$line\n');
      await raf.flush();
    } finally {
      await raf.close();
    }
  }

  /// Appends a batch all or nothing (I003): the stored bytes, kept exactly,
  /// and [lines] go to a temporary file of this write's own ([_newTemp]),
  /// which then replaces the log in one rename (as [create] and
  /// [replaceFirstLine]). A write that fails part way (a full disk) leaves
  /// the log as it was: the temporary file is removed and
  /// [StorageWriteRefused] `VAULT_WRITE_FAILED` says nothing was stored. A
  /// log that disappeared is never re-created (`VAULT_MISSING`), and one
  /// whose bytes are no longer exactly the ones this write copied (another
  /// window of a development build added a line, or the file was replaced)
  /// is not replaced (`VAULT_CHANGED`; S003, I003 review F-3: before, only
  /// the length was compared). Costs a copy of the log per batch, and one
  /// more read; batches are rare (an import), lines stay appends.
  @override
  Future<void> appendLines(List<String> lines) async {
    if (lines.isEmpty) return;
    if (!await file.exists()) throw const StorageWriteRefused('VAULT_MISSING');
    final Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } on FileSystemException {
      throw const StorageWriteRefused('VAULT_WRITE_REFUSED');
    }
    final out = BytesBuilder(copy: false)..add(bytes);
    for (final l in lines) {
      out
        ..add(utf8.encode(l))
        ..addByte(0x0A);
    }
    final staged = out.takeBytes();
    File? tmp;
    var renaming = false;
    try {
      tmp = await _writeTemp(staged);
      if (!await _stillHolds(bytes)) {
        throw const StorageWriteRefused('VAULT_CHANGED');
      }
      renaming = true;
      await _rename(tmp, file.path);
    } catch (e) {
      // rename(2) is atomic: when it reports a failure the log is unchanged.
      // A temporary file that is gone after a failed rename, with the log
      // now exactly as long as what was staged, was moved after all (its
      // outcome was reported wrongly): the batch is stored. A temporary
      // file that only vanished (removed by someone else) is not.
      if (renaming &&
          !await _exists(tmp!) &&
          await _lengthOr(file) == staged.length) {
        await syncParentOf(file, _syncDirectory, wait: syncWait);
        return;
      }
      if (tmp != null) await _deleteQuietly(tmp);
      if (e is StorageWriteRefused) rethrow;
      throw const StorageWriteRefused('VAULT_WRITE_FAILED');
    }
    await syncParentOf(file, _syncDirectory, wait: syncWait);
  }

  /// Replaces the whole log after a check of the staged copy (S005 data-key
  /// rotation, G-33). [text] goes to a temporary file of this write's own
  /// ([_newTemp], with a flush); that file is read back from the disk and
  /// handed to [verify]; then, only if the log still holds exactly
  /// [expected] (compared as the log reads), one rename puts the new file
  /// in place and the folder is synced. [onReplaced] runs right after the
  /// rename, before the sync. Until the rename the log is never touched, so
  /// a crash at any step leaves the old log or the new one, whole; a
  /// leftover temporary file is removed when the log opens
  /// ([removeStaleTemps]). A failure before the rename removes the
  /// temporary file: a log that disappeared is `VAULT_MISSING`, one that
  /// changed `VAULT_CHANGED`, a refused or failed write
  /// `VAULT_WRITE_FAILED`; an error thrown by [verify] is passed on as it
  /// is. A rename reported as failed whose temporary file is gone while the
  /// log now reads as [text] counts as done (as in [appendLines]); one whose
  /// temporary file is gone while the log reads otherwise has an outcome
  /// that is not known: its error is passed on as it is, never as a
  /// [StorageWriteRefused] (S005 review F-1).
  @override
  Future<void> replaceVerified({
    required String expected,
    required String text,
    required Future<void> Function(String staged) verify,
    void Function()? onReplaced,
  }) async {
    if (!await file.exists()) throw const StorageWriteRefused('VAULT_MISSING');
    File? tmp;
    var renaming = false;
    try {
      try {
        tmp = await _writeTemp(utf8.encode(text));
      } on FileSystemException {
        throw const StorageWriteRefused('VAULT_WRITE_FAILED');
      }
      // What the disk holds, not what was handed to it.
      await verify(decodeLogBytes(await tmp.readAsBytes()));
      if (!await file.exists()) {
        throw const StorageWriteRefused('VAULT_MISSING');
      }
      if (decodeLogBytes(await file.readAsBytes()) != expected) {
        throw const StorageWriteRefused('VAULT_CHANGED');
      }
      renaming = true;
      await _rename(tmp, file.path);
    } catch (e) {
      if (renaming && !await _exists(tmp!)) {
        if (await _reads(file, text)) {
          onReplaced?.call();
          await syncParentOf(file, _syncDirectory, wait: syncWait);
          return;
        }
        // S005 review F-1: the temporary file is gone, so the rename may
        // have landed, but the log does not read as the new text: the
        // outcome is not known. Never "refused, log unchanged".
        rethrow;
      }
      if (tmp != null) await _deleteQuietly(tmp);
      if (renaming) throw const StorageWriteRefused('VAULT_WRITE_FAILED');
      rethrow;
    }
    onReplaced?.call();
    await syncParentOf(file, _syncDirectory, wait: syncWait);
  }

  static Future<bool> _reads(File f, String text) async {
    try {
      return decodeLogBytes(await f.readAsBytes()) == text;
    } catch (_) {
      return false;
    }
  }

  /// True when the log still holds exactly [bytes].
  Future<bool> _stillHolds(Uint8List bytes) async {
    if (await file.length() != bytes.length) return false;
    final now = await file.readAsBytes();
    if (now.length != bytes.length) return false;
    for (var i = 0; i < now.length; i++) {
      if (now[i] != bytes[i]) return false;
    }
    return true;
  }

  static Future<int?> _lengthOr(File f) async {
    try {
      return await f.length();
    } catch (_) {
      return null;
    }
  }

  static Future<bool> _exists(File f) async {
    try {
      return await f.exists();
    } catch (_) {
      return true; // unknown: treat as not moved, so it is removed
    }
  }

  static Future<void> _deleteQuietly(File f) async {
    try {
      if (await f.exists()) await f.delete();
    } catch (_) {
      // Left behind: never read or renamed; removed when the log opens.
    }
  }

  /// Replaces line 1 and keeps every byte after the first newline exactly,
  /// also bytes that are not valid UTF-8; temp file and rename, then the
  /// folder is synced where the platform allows it (a failed sync is not a
  /// failed write: the rename is done).
  @override
  Future<void> replaceFirstLine(String line) async {
    final bytes = await file.readAsBytes();
    final cut = bytes.indexOf(0x0A);
    final out = BytesBuilder(copy: false)
      ..add(utf8.encode(line))
      ..addByte(0x0A);
    if (cut >= 0) out.add(Uint8List.sublistView(bytes, cut + 1));
    final tmp = await _writeTemp(out.takeBytes());
    await _rename(tmp, file.path);
    await syncParentOf(file, _syncDirectory, wait: syncWait);
  }
}

const String vaultFileName = 'vault.hhoslog.jsonl';

/// The encrypted vault's file. Staging (and a mislabelled build, which
/// falls back to staging) never opens the production vault.
String encryptedVaultFileName(BuildProfile profile) =>
    profile == BuildProfile.production
    ? 'vault.hhosvault'
    : 'vault-${profile.name}.hhosvault';

/// Argon2id in a background isolate, so the UI keeps drawing while a key is
/// derived (about 0.25 s).
Future<Uint8List> deriveInIsolate(String secret, KdfParams params) =>
    Isolate.run(() => deriveKey(secret, params));

/// XDG data subfolder on Linux (appendix 221, conflict C-4).
const String linuxDataFolder = 'human-health-os';

/// The Linux folder used before F002@v0.32; moved on first start.
const String legacyLinuxDataFolder = 'HumanHealthOS';

/// Folder name on macOS (Application Support) and Windows (LOCALAPPDATA).
const String desktopDataFolder = 'HumanHealthOS';

/// Where the vault goes, or why it cannot go anywhere.
class DataDirectory {
  const DataDirectory(this.dir, {this.legacy, this.invalidVariable});

  /// The data directory, or null (no platform location, or [invalidVariable]).
  final Directory? dir;

  /// Linux only: the pre-F002 folder `HumanHealthOS/` next to [dir].
  final Directory? legacy;

  /// The environment variable that made the location unusable.
  final String? invalidVariable;
}

bool _absolute(String path) => Directory(path).isAbsolute;

/// The app-private folder on Android (Context.filesDir) or iOS (Application
/// Support), reported by the native side; null elsewhere and until
/// [loadMobileAppDataDir] has run. Other apps cannot read it, and the system
/// removes it with the app.
String? mobileAppDataDir;

/// Folder inside [mobileAppDataDir].
const String mobileDataFolder = 'HumanHealthOS';

/// Asks the native side for [mobileAppDataDir] (Android and iOS only). Any
/// failure leaves it null, so the app keeps data in memory, as before.
Future<void> loadMobileAppDataDir() async {
  if (!Platform.isAndroid && !Platform.isIOS) return;
  try {
    final dir = await const MethodChannel('org.humanhealthos/paths')
        .invokeMethod<String>('appDataDir')
        // A side that never answers must not hold the app at start.
        .timeout(const Duration(seconds: 5));
    mobileAppDataDir = dir != null && dir.isNotEmpty && _absolute(dir)
        ? dir
        : null;
  } catch (_) {
    mobileAppDataDir = null;
  }
}

/// Resolves the data directory. Portable mode: a `portable_mode.json` next to
/// the executable puts the vault in `UserData/` beside it (Rufus-like folder).
///
/// `HHOS_DATA_DIR` must be absolute; a relative value is refused instead of
/// being resolved against whatever the working directory happens to be (gap
/// G-19). An empty or relative `XDG_DATA_HOME` is ignored, as the XDG Base
/// Directory spec requires.
DataDirectory resolveDataDirectory({
  Map<String, String>? env,
  String? executablePath,
  bool? mobile,
  String? mobileDir,
}) {
  // Android and iOS: only the app-private folder, never an environment
  // variable or a folder beside the program (M001).
  if (mobile ?? (Platform.isAndroid || Platform.isIOS)) {
    final base = mobileDir ?? mobileAppDataDir;
    return DataDirectory(
      base == null || !_absolute(base)
          ? null
          : Directory('$base${Platform.pathSeparator}$mobileDataFolder'),
    );
  }
  final e = env ?? Platform.environment;
  final override = e['HHOS_DATA_DIR'];
  if (override != null && override.isNotEmpty) {
    return _absolute(override)
        ? DataDirectory(Directory(override))
        : const DataDirectory(null, invalidVariable: 'HHOS_DATA_DIR');
  }
  final exe = File(executablePath ?? Platform.resolvedExecutable);
  final portableMarker = File(
    '${exe.parent.path}${Platform.pathSeparator}portable_mode.json',
  );
  if (portableMarker.existsSync()) {
    return DataDirectory(
      Directory('${exe.parent.path}${Platform.pathSeparator}UserData'),
    );
  }
  final home = e['HOME'];
  final usableHome = home != null && home.isNotEmpty && _absolute(home)
      ? home
      : null;
  if (Platform.isLinux) {
    final xdg = e['XDG_DATA_HOME'];
    final base = xdg != null && xdg.isNotEmpty && _absolute(xdg)
        ? xdg
        : (usableHome == null ? null : '$usableHome/.local/share');
    if (base == null) return const DataDirectory(null);
    return DataDirectory(
      Directory('$base/$linuxDataFolder'),
      legacy: Directory('$base/$legacyLinuxDataFolder'),
    );
  }
  if (Platform.isMacOS) {
    return DataDirectory(
      usableHome == null
          ? null
          : Directory(
              '$usableHome/Library/Application Support/$desktopDataFolder',
            ),
    );
  }
  if (Platform.isWindows) {
    final base = e['LOCALAPPDATA'];
    return DataDirectory(
      base == null || base.isEmpty || !_absolute(base)
          ? null
          : Directory('$base\\$desktopDataFolder'),
    );
  }
  return const DataDirectory(null);
}

/// Display preferences sealed in `<vault>.prefs` beside [vault] (U018),
/// written through a temporary file and a rename. Each write has a
/// temporary file of its own, `<vault>.prefs.<16 hex>.tmp`, made with an
/// exclusive create like the log's (S006, S005 review F-3): two writes (a
/// save and a rotation's second sealing, or another window's save) never
/// share one, so neither renames a file the other is still writing or has
/// already moved. A leftover (a crash, a delete that failed) holds only
/// sealed text, is never read, and is removed when the vault next opens
/// ([SealedAppearanceStore.tidy]), as is `<vault>.prefs.tmp`
/// from builds before S006.
SealedAppearanceStore sealedPreferencesBeside(
  File vault,
  EncryptedLogSink sink, {
  DirectorySync directorySync = syncDirectory,
}) {
  final file = File('${vault.path}.prefs');
  // This store's temporary files while their write runs: the leftover
  // cleanup, which runs beside the writes (S007), never removes one.
  final live = <String>{};
  return SealedAppearanceStore(
    sink: sink,
    read: () async => await file.exists() ? await file.readAsString() : null,
    write: (text) async {
      final tmp = _newTempBeside(file);
      live.add(tmp.path);
      var made = false;
      try {
        await tmp.create(exclusive: true);
        made = true;
        await tmp.writeAsString(text, flush: true);
        await tmp.rename(file.path);
      } catch (_) {
        if (made) {
          try {
            if (await tmp.exists()) await tmp.delete();
          } catch (_) {
            // Left: never read; removed when the vault next opens.
          }
        }
        rethrow;
      } finally {
        live.remove(tmp.path);
      }
      await syncParentOf(file, directorySync);
    },
    removeTemps: () => _removeTempsOf(file, live),
  );
}

/// True when `portable_mode.json` sits next to the executable.
bool isPortableMode({String? executablePath}) {
  final exe = File(executablePath ?? Platform.resolvedExecutable);
  return File('${exe.parent.path}${Platform.pathSeparator}portable_mode.json')
      .existsSync();
}

/// Moves the pre-F002 Linux folder to its XDG name (C-4). Only a rename in
/// the same parent folder, so it is atomic; the old folder is never merged
/// or deleted. Returns the folder to use and what happened.
({Directory dir, StorageNote? note}) adoptLegacyFolder(
  Directory target,
  Directory legacy,
) {
  if (!legacy.existsSync()) return (dir: target, note: null);
  if (target.existsSync()) {
    return (
      dir: target,
      note: StorageNote(StorageNoteKind.legacyFolderLeft, legacy.path),
    );
  }
  try {
    legacy.renameSync(target.path);
    return (
      dir: target,
      note: StorageNote(StorageNoteKind.movedLegacyFolder, target.path),
    );
  } on FileSystemException {
    return (
      dir: legacy,
      note: StorageNote(StorageNoteKind.legacyFolderInUse, legacy.path),
    );
  }
}

/// [mobile] stands in for an Android or iOS host (tests).
Future<StorageChoice> createPlatformRepository(
  AppConfig config, {
  Map<String, String>? env,
  String? executablePath,
  bool? mobile,
}) async {
  final isMobile = mobile ?? (Platform.isAndroid || Platform.isIOS);
  final portable = !isMobile && isPortableMode(executablePath: executablePath);
  final resolved = resolveDataDirectory(
    env: env,
    executablePath: executablePath,
    mobile: isMobile,
  );
  if (resolved.invalidVariable != null) {
    return StorageChoice(
      inMemoryRepository(),
      reason: StorageReason.dataDirInvalid,
      detail: resolved.invalidVariable,
    );
  }
  var dir = resolved.dir;
  if (dir == null) {
    return StorageChoice(
      inMemoryRepository(),
      reason: StorageReason.platformNotBuilt,
    );
  }
  // D-009/D-010/F006: staging, production and portable builds keep health
  // data only in the encrypted vault; nothing is written before the user
  // creates or unlocks it, and nothing plaintext ever lands next to the app.
  if (!config.mayPersistUnencrypted || portable) {
    final file = File(
      '${dir.path}${Platform.pathSeparator}${encryptedVaultFileName(config.profile)}',
    );
    final dataDir = dir;
    return StorageChoice(
      inMemoryRepository(),
      derive: deriveInIsolate,
      vault: EncryptedVault(
        raw: FileLogSink(file),
        location: file.path,
        derive: deriveInIsolate,
        // S002 (G-40, D-056): one process at a time opens this vault.
        lock: FileVaultLock(openLockFileOf(file)),
        setAsideStore: (now) async {
          final kept = '${file.path}.locked-${fileStamp(now)}';
          await file.rename(kept);
          await syncParentOf(file, syncDirectory);
          return kept;
        },
        filesFor: (sink) => FileDataFiles(
          dataDir: dataDir,
          vault: file,
          target: RestoreTarget.encrypted(sink.open),
        ),
        preferencesFor: (sink) => sealedPreferencesBeside(file, sink),
      ),
    );
  }
  final notes = <StorageNote>[];
  final legacy = resolved.legacy;
  if (legacy != null) {
    final adopted = adoptLegacyFolder(dir, legacy);
    dir = adopted.dir;
    if (adopted.note != null) notes.add(adopted.note!);
  }
  final file = File('${dir.path}${Platform.pathSeparator}$vaultFileName');
  return StorageChoice(
    LogRepository(
      sink: FileLogSink(file),
      durability: StorageDurability.localFile,
      location: file.path,
    ),
    notes: notes,
    // Opening an encrypted backup derives a key: off the UI thread here too.
    derive: deriveInIsolate,
    files: FileDataFiles(dataDir: dir, vault: file),
  );
}

/// Drops the copy a phone's chooser made of a chosen file (F005-S3,
/// D-050). On Android file_picker copies the file into the app's cache
/// folder (`cache/file_picker/...`), on iOS into the app's `tmp` folder: an
/// unencrypted copy of the person's file inside the app. [clearChooser]
/// (file_picker's own clean-up) runs, then [path] is deleted if, and only
/// if, it lies inside that app-owned folder. The person's own file,
/// anywhere else, is never touched. Desktop choosers make no copy: nothing
/// is done there. Never throws.
Future<void> dropChooserCopy(
  String? path, {
  required Future<void> Function() clearChooser,
}) async {
  final android = Platform.isAndroid;
  if (!android && !Platform.isIOS) return;
  try {
    await clearChooser();
  } catch (_) {
    // The path check below still runs.
  }
  final appDir = mobileAppDataDir;
  if (path == null || appDir == null) return;
  final sep = Platform.pathSeparator;
  final folder = pickerCopyFolder(
    appDataDir: appDir,
    android: android,
    sep: sep,
  );
  if (folder == null || !isInside(path, folder, sep)) return;
  try {
    final copy = File(path);
    if (await copy.exists()) await copy.delete();
  } catch (_) {
    // Already gone, or the system clears it with the cache.
  }
}

/// The app-owned folder where a phone's chooser puts its copy of a chosen
/// file, from the app's data folder as the native side reports it
/// ([appDataDir]): Android `filesDir` → its sibling `cache`; iOS
/// `Library/Application Support` → the container's `tmp`. Null when
/// [appDataDir] does not have that shape.
String? pickerCopyFolder({
  required String appDataDir,
  required bool android,
  required String sep,
}) {
  final parts = appDataDir.split(sep);
  while (parts.length > 1 && parts.last.isEmpty) {
    parts.removeLast();
  }
  final up = android ? 1 : 2;
  if (parts.length <= up + 1) return null;
  final shaped = android
      ? parts.last == 'files'
      : parts.last == 'Application Support' &&
            parts[parts.length - 2] == 'Library';
  if (!shaped) return null;
  return [
    ...parts.sublist(0, parts.length - up),
    android ? 'cache' : 'tmp',
  ].join(sep);
}

/// Whether [path] lies strictly inside [folder] (no `.` or `..` segments,
/// which could lead out of it).
bool isInside(String path, String folder, String sep) {
  final prefix = folder.endsWith(sep) ? folder : '$folder$sep';
  if (!path.startsWith(prefix) || path.length == prefix.length) return false;
  return !path
      .substring(prefix.length)
      .split(sep)
      .any((s) => s == '..' || s == '.' || s.isEmpty);
}
