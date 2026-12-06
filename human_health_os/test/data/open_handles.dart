// W001: which files under a folder this test process still has open.
// Windows refuses to delete an open file (errno 32), so a test that leaves
// a handle open fails there only. Linux lists the process's open files in
// /proc/self/fd, so the same leak is caught on Linux before a delete.
import 'dart:io';

/// The files under [dir] that this process holds open, or null where the
/// host cannot list them (no /proc/self/fd: macOS, Windows). There the
/// delete itself is the check (Windows refuses an open file).
List<String>? openHandlesUnder(Directory dir) {
  final fds = Directory('/proc/self/fd');
  if (!Platform.isLinux || !fds.existsSync()) return null;
  final root = dir.resolveSymbolicLinksSync();
  final open = <String>[];
  for (final fd in fds.listSync(followLinks: false)) {
    try {
      final target = Link(fd.path).targetSync();
      if (target == root || target.startsWith('$root/')) open.add(target);
    } on FileSystemException {
      // Closed between the listing and the read.
    }
  }
  return open;
}
