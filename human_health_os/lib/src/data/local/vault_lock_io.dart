/// The single-instance lock on desktop and phones (S002, G-40, D-056): an
/// exclusive operating-system lock (`RandomAccessFile.lock`) on an empty
/// file beside the vault, `<vault file>.open-lock` (for example
/// `vault.hhosvault.open-lock`).
///
/// - A sidecar, not the vault itself: on Windows a byte-range lock is
///   mandatory, so locking the vault would block this app's own reads and
///   the restore's copy of it.
/// - Nothing is ever written into the file, and it is never deleted (a
///   delete while another process waits for the lock would let two holders
///   lock two different files).
/// - The system drops the lock when the process ends, also after a crash,
///   so a stale lock clears itself; there is no lock age or owner id.
/// - POSIX locks (`fcntl`) belong to the process, not to the open file:
///   a second lock from the same process succeeds, and closing any handle
///   of the file drops them all. So this process opens the file through
///   one place only ([FileVaultLock]), keeps a register of what it holds,
///   and runs every step on one path one after another.
library;

import 'dart:async';
import 'dart:io';

import 'vault_lock.dart';

export 'vault_lock.dart';

/// The lock file of [vault].
File openLockFileOf(File vault) => File('${vault.path}.open-lock');

/// Whether a refused lock means another process holds it (fail closed:
/// "in use") rather than that the medium cannot lock (fail open). Exact
/// per platform, since the same number means different things (S002
/// review): `fcntl(F_SETLK)` reports EACCES (13) or EAGAIN, which is 11 on
/// Linux and Android but 35 on macOS and iOS (where 11 is EDEADLK, and 35
/// is EDEADLK on Linux); Windows `LockFileEx` reports ERROR_LOCK_VIOLATION
/// (33), and ERROR_SHARING_VIOLATION (32) is kept for a handle that
/// refuses sharing. Public for tests.
bool lockRefusedByHolder(
  int? code, {
  required bool windows,
  required bool apple,
}) {
  if (code == null) return false;
  if (windows) return code == 32 || code == 33;
  return code == 13 || code == (apple ? 35 : 11);
}

bool _heldByOther(FileSystemException e) => lockRefusedByHolder(
  e.osError?.errorCode,
  windows: Platform.isWindows,
  apple: Platform.isMacOS || Platform.isIOS,
);

class FileVaultLock implements VaultLock {
  FileVaultLock(this.file);

  /// The lock file (`<vault file>.open-lock`).
  final File file;

  /// Locks this process holds, by absolute path.
  static final Map<String, _FileHeld> _held = {};

  /// The last step queued on each path (see the library note).
  static final Map<String, Future<void>> _queue = {};

  String get _path => file.absolute.path;

  /// Runs [step] after the steps already queued on this path.
  Future<T> _serial<T>(Future<T> Function() step) {
    final path = _path;
    final before = _queue[path] ?? Future<void>.value();
    final done = Completer<void>();
    final mine = done.future;
    _queue[path] = mine;
    return before.then((_) => step()).whenComplete(() {
      done.complete();
      if (identical(_queue[path], mine)) _queue.remove(path);
    });
  }

  /// True while this process holds the lock of [file] (tests).
  static bool heldHere(File file) => _held.containsKey(file.absolute.path);

  @override
  bool get heldByThisProcess => _held.containsKey(_path);

  @override
  Future<bool> heldElsewhere() => _serial(() async {
    if (_held.containsKey(_path)) return true;
    // Reads only: a missing file means nobody has locked it yet.
    if (!await file.exists()) return false;
    RandomAccessFile raf;
    try {
      raf = await file.open();
    } on FileSystemException {
      return false;
    }
    try {
      // A shared lock: two windows starting at once do not see each other
      // as holders; one that holds the exclusive lock refuses it.
      await raf.lock(FileLock.shared);
      await raf.unlock();
      return false;
    } on FileSystemException catch (e) {
      return _heldByOther(e);
    } finally {
      // Safe: this process holds no lock on the file (checked above).
      try {
        await raf.close();
      } catch (_) {}
    }
  });

  @override
  Future<HeldVaultLock> acquire() => _serial(() async {
    if (_held.containsKey(_path)) throw const VaultInUse();
    RandomAccessFile raf;
    try {
      await file.parent.create(recursive: true);
      // Append: an existing file is never truncated, and nothing is written.
      raf = await file.open(mode: FileMode.append);
    } on FileSystemException {
      return _Unenforced();
    }
    try {
      await raf.lock(FileLock.exclusive);
    } on FileSystemException catch (e) {
      try {
        await raf.close();
      } catch (_) {}
      if (_heldByOther(e)) throw const VaultInUse();
      // No locks on this file system (some network shares): open as before.
      return _Unenforced();
    }
    final held = _FileHeld(this, raf);
    _held[_path] = held;
    return held;
  });
}

class _FileHeld implements HeldVaultLock {
  _FileHeld(this._owner, this._raf);

  final FileVaultLock _owner;
  final RandomAccessFile _raf;
  bool _released = false;

  @override
  bool get enforced => true;

  @override
  bool get released => _released;

  @override
  Future<void> release() async {
    if (_released) return;
    _released = true;
    await _owner._serial(() async {
      if (identical(FileVaultLock._held[_owner._path], this)) {
        FileVaultLock._held.remove(_owner._path);
      }
      try {
        await _raf.unlock();
      } catch (_) {}
      try {
        await _raf.close();
      } catch (_) {}
    });
  }
}

class _Unenforced implements HeldVaultLock {
  bool _released = false;

  @override
  bool get enforced => false;

  @override
  bool get released => _released;

  @override
  Future<void> release() async {
    _released = true;
  }
}
