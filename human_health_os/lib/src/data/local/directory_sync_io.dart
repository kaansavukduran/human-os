/// Directory sync after a rename (S002, review finding F-3, D-056).
///
/// A rename changes the directory, not the file: until the directory itself
/// reaches the disk, a power loss can bring the old name back. On POSIX the
/// fix is to open the directory and `fsync` it.
///
/// dart:io cannot do that: `File(dir).open()` refuses a directory (`EISDIR`,
/// checked on Linux with Dart 3.13), and `Directory` has no flush. So the
/// three C library calls `open`, `fsync` and `close` are made through
/// dart:ffi (part of the Dart SDK; no package). Where this is not possible
/// the result is false and nothing else happens:
/// - Windows: there is no directory fsync (NTFS journals its metadata, but
///   Dart's rename does not ask for write-through); always false.
/// - any lookup or call that fails: false.
/// A failed sync never turns a completed rename into a reported failure,
/// and a sync that does not return holds a write for at most
/// [directorySyncWait] (S003).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

/// Flushes the entries of a directory (a rename in it) to the disk where
/// the platform allows it. Returns whether it did; never throws.
typedef DirectorySync = Future<bool> Function(Directory dir);

/// The platform's [DirectorySync]: POSIX `open(dir, O_RDONLY)`, `fsync`,
/// `close`, in a background isolate (an fsync may wait for the disk).
Future<bool> syncDirectory(Directory dir) async {
  if (Platform.isWindows) return false;
  final path = dir.absolute.path;
  try {
    return await Isolate.run(() => fsyncDirectoryNow(path));
  } catch (_) {
    return false;
  }
}

/// How long a write waits for the folder sync after its rename (S003, S002
/// review R-6). The rename is already done; a sync that never returns (a
/// hung network mount) is left running in its isolate and the write goes
/// on, reported as not synced.
const Duration directorySyncWait = Duration(seconds: 5);

/// Calls [sync] for the folder that holds [file], waiting at most [wait];
/// never throws.
Future<void> syncParentOf(
  File file,
  DirectorySync sync, {
  Duration wait = directorySyncWait,
}) async {
  final done = Completer<void>();
  void finish([Object? _]) {
    if (!done.isCompleted) done.complete();
  }

  Timer? limit;
  try {
    final running = sync(file.parent);
    // A timer of the root zone: it only bounds this wait, so a test's fake
    // clock does not count it as work left pending.
    limit = Zone.root.createTimer(wait, finish);
    unawaited(running.then(finish, onError: finish));
    await done.future;
  } catch (_) {
    // The rename is done; the sync only makes it durable sooner. A sync
    // still running after [wait] is left in its isolate.
  } finally {
    limit?.cancel();
  }
}

/// [syncDirectory] on the calling isolate. Never throws.
bool fsyncDirectoryNow(String path) {
  if (Platform.isWindows) return false;
  try {
    final bytes = Uint8List.fromList([...utf8.encode(path), 0]);
    // O_RDONLY is 0 everywhere; O_DIRECTORY differs per platform and is not
    // needed to open a directory for fsync.
    final fd = _open(bytes.address, 0);
    if (fd < 0) return false;
    try {
      return _fsync(fd) == 0;
    } finally {
      _close(fd);
    }
  } catch (_) {
    return false;
  }
}

// `open` is variadic in C; with no third argument (no O_CREAT) the two named
// arguments are passed as in a plain call on every supported ABI.
@Native<Int32 Function(Pointer<Uint8>, Int32)>(symbol: 'open', isLeaf: true)
external int _open(Pointer<Uint8> path, int flags);

@Native<Int32 Function(Int32)>(symbol: 'fsync')
external int _fsync(int fd);

@Native<Int32 Function(Int32)>(symbol: 'close', isLeaf: true)
external int _close(int fd);
