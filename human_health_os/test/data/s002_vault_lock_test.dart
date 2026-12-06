// S002 (G-40, F-3, F-4, D-056): the single-instance lock of the encrypted
// vault (an exclusive OS lock on `<vault>.open-lock`, held while the vault
// is open) and the directory sync after each rename the vault makes.
// Synthetic data only; cheap Argon2id; real files in a temp folder.
//
// The cross-process tests start a second Dart process (the SDK's `dart`
// next to the Flutter tool) that uses the same `FileVaultLock`: POSIX locks
// belong to a process, so only a second process shows what another Human
// OS window sees. They are skipped, with the reason, where no `dart` is
// found.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/bootstrap.dart' show closeVaultOf;
import 'package:human_health_os/src/data/backup/data_files.dart';
import 'package:human_health_os/src/data/backup/data_files_io.dart';
import 'package:human_health_os/src/data/crypto/vault_crypto.dart';
import 'package:human_health_os/src/data/local/directory_sync_io.dart';
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/storage_io.dart';
import 'package:human_health_os/src/data/local/vault_lock_io.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';

const pass = 'Mavi-Kedi 7 Ağaç Lamba!';
const recoveryKey = 'ABCD-EFGH-IJKL-MNOP-QRST-UVWX-YZ23-4567';

KdfParams cheap() =>
    KdfParams(salt: randomBytes(16), memoryKib: 64, iterations: 1);

/// The SDK's `dart` beside the Flutter tool running these tests, or null.
String? findDart() {
  final exe = Platform.isWindows ? 'dart.exe' : 'dart';
  final sep = Platform.pathSeparator;
  final root = Platform.environment['FLUTTER_ROOT'];
  final candidates = <String>[
    if (root != null)
      '$root${sep}bin${sep}cache${sep}dart-sdk${sep}bin$sep$exe',
  ];
  // flutter_tester lives under bin/cache/artifacts/engine/<platform>/.
  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 6; i++) {
    candidates.add('${dir.path}${sep}dart-sdk${sep}bin$sep$exe');
    dir = dir.parent;
  }
  for (final c in candidates) {
    if (File(c).existsSync()) return c;
  }
  return null;
}

final String? dartExe = findDart();
final Object skipNoDart = dartExe == null
    ? 'no dart executable found beside the Flutter tool'
    : false;

/// A second process holding or trying [FileVaultLock] on [lockPath].
class OtherProcess {
  OtherProcess._(this.process, this._lines);

  final Process process;
  final StreamIterator<String> _lines;

  static final String _script = _writeScript();

  static String _writeScript() {
    final dir = Directory.systemTemp.createTempSync('hhos-s002-child');
    final f = File('${dir.path}${Platform.pathSeparator}child.dart')
      ..writeAsStringSync(r'''
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:human_health_os/src/data/local/vault_lock_io.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';

Future<void> main(List<String> args) async {
  final lock = FileVaultLock(File(args[0]));
  final lines = StreamIterator(
    stdin.transform(utf8.decoder).transform(const LineSplitter()),
  );
  void say(String s) => stdout.writeln(s);
  switch (args[1]) {
    case 'probe':
      say((await lock.heldElsewhere()) ? 'HELD' : 'FREE');
    case 'try':
      try {
        final held = await lock.acquire();
        say(held.enforced ? 'LOCKED' : 'UNENFORCED');
        await held.release();
      } on VaultInUse {
        say('IN_USE');
      }
    case 'hold':
      final held = await lock.acquire();
      say(held.enforced ? 'LOCKED' : 'UNENFORCED');
      await lines.moveNext(); // "release"
      await held.release();
      say('RELEASED');
      await lines.moveNext(); // "exit" or end of input
  }
  await stdout.flush();
  exit(0);
}
''');
    return f.path;
  }

  static Future<OtherProcess> start(String lockPath, String mode) async {
    final p = await Process.start(dartExe!, [
      '--packages=${File('.dart_tool/package_config.json').absolute.path}',
      _script,
      lockPath,
      mode,
    ]);
    unawaited(p.stderr.drain<void>());
    final lines = StreamIterator(
      p.stdout.transform(utf8.decoder).transform(const LineSplitter()),
    );
    return OtherProcess._(p, lines);
  }

  Future<String> next() async {
    final ok = await _lines.moveNext().timeout(const Duration(seconds: 60));
    if (!ok) throw StateError('the other process ended early');
    return _lines.current;
  }

  void send(String line) => process.stdin.writeln(line);

  /// Runs [mode] to its end and returns its single answer.
  static Future<String> answer(String lockPath, String mode) async {
    final p = await start(lockPath, mode);
    final line = await p.next();
    await p.process.exitCode.timeout(const Duration(seconds: 60));
    return line;
  }
}

void main() {
  late Directory tmp;
  late File vaultFile;
  late File lockFile;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('hhos-s002');
    vaultFile = File('${tmp.path}${Platform.pathSeparator}vault.hhosvault');
    lockFile = openLockFileOf(vaultFile);
  });
  tearDown(() {
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  test('the lock file sits beside the vault as <vault>.open-lock', () {
    expect(
      lockFile.path,
      '${tmp.path}${Platform.pathSeparator}vault.hhosvault.open-lock',
    );
  });

  group('S002 FileVaultLock in this process', () {
    test('a second attempt fails while the first is held, and succeeds '
        'after release', () async {
      final a = FileVaultLock(lockFile);
      final b = FileVaultLock(lockFile);
      final held = await a.acquire();
      expect(held.enforced, isTrue);
      expect(FileVaultLock.heldHere(lockFile), isTrue);
      await expectLater(b.acquire(), throwsA(isA<VaultInUse>()));
      expect(await b.heldElsewhere(), isTrue);
      await held.release();
      expect(held.released, isTrue);
      expect(FileVaultLock.heldHere(lockFile), isFalse);
      expect(await b.heldElsewhere(), isFalse);
      final again = await b.acquire();
      expect(again.enforced, isTrue);
      await again.release();
      await again.release(); // twice is fine
    });

    test('the lock file stays empty and is never deleted', () async {
      final held = await FileVaultLock(lockFile).acquire();
      expect(lockFile.lengthSync(), 0);
      await held.release();
      expect(lockFile.existsSync(), isTrue);
      expect(lockFile.lengthSync(), 0);
    });

    test('the probe writes nothing: no lock file is made by it', () async {
      expect(await FileVaultLock(lockFile).heldElsewhere(), isFalse);
      expect(lockFile.existsSync(), isFalse);
      expect(tmp.listSync(), isEmpty);
    });

    test('a probe does not drop a lock this process holds (POSIX locks are '
        'dropped by closing any handle of the file)', () async {
      final held = await FileVaultLock(lockFile).acquire();
      for (var i = 0; i < 3; i++) {
        expect(await FileVaultLock(lockFile).heldElsewhere(), isTrue);
      }
      expect(FileVaultLock.heldHere(lockFile), isTrue);
      await held.release();
    });

    test('where no lock file can be made, the vault opens without the lock '
        '(not enforced), as before S002', () async {
      final blocker = File('${tmp.path}${Platform.pathSeparator}not-a-folder')
        ..writeAsStringSync('');
      final inside = File(
        '${blocker.path}${Platform.pathSeparator}vault.open-lock',
      );
      final held = await FileVaultLock(inside).acquire();
      expect(held.enforced, isFalse);
      await held.release();
      expect(await FileVaultLock(inside).heldElsewhere(), isFalse);
    });
  });

  test('review: only a refusal by a holder counts as "in use", with the '
      'error numbers of each platform', () {
    bool linux(int? c) => lockRefusedByHolder(c, windows: false, apple: false);
    bool apple(int? c) => lockRefusedByHolder(c, windows: false, apple: true);
    bool win(int? c) => lockRefusedByHolder(c, windows: true, apple: false);
    // EACCES and EAGAIN.
    expect([linux(13), linux(11), apple(13), apple(35)], everyElement(isTrue));
    // EDEADLK (35 on Linux, 11 on Apple), ENOLCK (37 / 77), EOPNOTSUPP
    // (95 / 45), EBADF (9), no number: the medium, not a holder.
    for (final c in [35, 37, 95, 9, null]) {
      expect(linux(c), isFalse, reason: 'linux $c');
    }
    for (final c in [11, 77, 45, 9, null]) {
      expect(apple(c), isFalse, reason: 'apple $c');
    }
    expect([win(33), win(32)], everyElement(isTrue));
    for (final c in [5, 1, 11, 13, 35, null]) {
      expect(win(c), isFalse, reason: 'windows $c');
    }
  });

  group('S002 FileVaultLock across processes', () {
    test('another process holding the lock: this one is refused and sees it '
        'held; after its release this one gets it', () async {
      final other = await OtherProcess.start(lockFile.path, 'hold');
      expect(await other.next(), 'LOCKED');
      final mine = FileVaultLock(lockFile);
      expect(await mine.heldElsewhere(), isTrue);
      await expectLater(mine.acquire(), throwsA(isA<VaultInUse>()));
      expect(FileVaultLock.heldHere(lockFile), isFalse);
      other.send('release');
      expect(await other.next(), 'RELEASED');
      expect(await mine.heldElsewhere(), isFalse);
      final held = await mine.acquire();
      expect(held.enforced, isTrue);
      await held.release();
      other.send('exit');
      await other.process.exitCode;
    }, skip: skipNoDart);

    test('this process holding the lock: another is refused, and gets it '
        'after release', () async {
      final held = await FileVaultLock(lockFile).acquire();
      expect(await OtherProcess.answer(lockFile.path, 'probe'), 'HELD');
      expect(await OtherProcess.answer(lockFile.path, 'try'), 'IN_USE');
      await held.release();
      expect(await OtherProcess.answer(lockFile.path, 'probe'), 'FREE');
      expect(await OtherProcess.answer(lockFile.path, 'try'), 'LOCKED');
    }, skip: skipNoDart);

    test('a crash clears the lock: the system drops it when the holding '
        'process dies (killed, no release)', () async {
      final other = await OtherProcess.start(lockFile.path, 'hold');
      expect(await other.next(), 'LOCKED');
      await expectLater(
        FileVaultLock(lockFile).acquire(),
        throwsA(isA<VaultInUse>()),
      );
      other.process.kill(ProcessSignal.sigkill);
      await other.process.exitCode.timeout(const Duration(seconds: 30));
      final held = await FileVaultLock(lockFile).acquire();
      expect(held.enforced, isTrue);
      await held.release();
      expect(lockFile.lengthSync(), 0);
    }, skip: skipNoDart);
  });

  group('S002 the encrypted vault and its lock', () {
    EncryptedVault vault({void Function()? onDerive}) => EncryptedVault(
      raw: FileLogSink(vaultFile),
      location: vaultFile.path,
      newKdf: cheap,
      derive: (secret, params) async {
        onDerive?.call();
        return deriveKey(secret, params);
      },
      lock: FileVaultLock(lockFile),
    );

    test('open: held; a second opening sees "in use" and is refused before '
        'any key is derived; closing gives it up', () async {
      final first = await vault().create(
        passphrase: pass,
        recoveryKey: recoveryKey,
      );
      expect(FileVaultLock.heldHere(lockFile), isTrue);
      var derived = 0;
      final second = vault(onDerive: () => derived++);
      expect((await second.inspect()).access, VaultAccess.inUse);
      await expectLater(second.unlock(pass), throwsA(isA<VaultInUse>()));
      await expectLater(
        second.recover(recoveryKey: recoveryKey, newPassphrase: pass),
        throwsA(isA<VaultInUse>()),
      );
      expect(derived, 0);
      // The app lock (G-36): repository, then sink, then the lock.
      await closeVaultOf(first.repository)!();
      expect(first.sink.isClosed, isTrue);
      expect(FileVaultLock.heldHere(lockFile), isFalse);
      expect((await second.inspect()).access, VaultAccess.unlock);
      final reopened = await second.unlock(pass);
      expect(FileVaultLock.heldHere(lockFile), isTrue);
      reopened.sink.close();
      await reopened.sink.lockReleased;
      expect(FileVaultLock.heldHere(lockFile), isFalse);
    });

    test('a wrong passphrase gives the lock up again', () async {
      final o = await vault().create(
        passphrase: pass,
        recoveryKey: recoveryKey,
      );
      o.sink.close();
      await o.sink.lockReleased;
      await expectLater(
        vault().unlock('not the passphrase at all'),
        throwsA(isA<CryptoFailure>()),
      );
      expect(FileVaultLock.heldHere(lockFile), isFalse);
    });

    test('creating while another opening holds the lock is refused as in '
        'use, not as an existing vault', () async {
      final held = await FileVaultLock(lockFile).acquire();
      await expectLater(
        vault().create(passphrase: pass, recoveryKey: recoveryKey),
        throwsA(isA<VaultInUse>()),
      );
      expect(vaultFile.existsSync(), isFalse);
      await held.release();
    });

    test('F-4: while the vault is open, another process cannot open it, so '
        'it cannot append during a line-1 replace', () async {
      final o = await vault().create(
        passphrase: pass,
        recoveryKey: recoveryKey,
      );
      if (dartExe != null) {
        expect(await OtherProcess.answer(lockFile.path, 'try'), 'IN_USE');
      }
      await o.changePassphrase!(current: pass, next: 'Yeşil Bulut 4 Kapı');
      o.sink.close();
      await o.sink.lockReleased;
      if (dartExe != null) {
        expect(await OtherProcess.answer(lockFile.path, 'try'), 'LOCKED');
      }
      expect(lockFile.lengthSync(), 0);
    });

    test('review: a set-aside is refused while another holder has the '
        'vault open, moves nothing, and gives the lock up after', () async {
      final o = await vault().create(
        passphrase: pass,
        recoveryKey: recoveryKey,
      );
      final bytes = vaultFile.readAsBytesSync();
      var moved = 0;
      EncryptedVault withSetAside() => EncryptedVault(
        raw: FileLogSink(vaultFile),
        location: vaultFile.path,
        newKdf: cheap,
        lock: FileVaultLock(lockFile),
        setAsideStore: (now) async {
          moved++;
          final kept = '${vaultFile.path}.locked-test';
          await vaultFile.rename(kept);
          return kept;
        },
      );
      await expectLater(withSetAside().setAside(), throwsA(isA<VaultInUse>()));
      expect(moved, 0);
      expect(vaultFile.readAsBytesSync(), bytes);
      expect(FileVaultLock.heldHere(lockFile), isTrue, reason: 'still open');
      o.sink.close();
      await o.sink.lockReleased;
      final kept = await withSetAside().setAside();
      expect(moved, 1);
      expect(File(kept).readAsBytesSync(), bytes);
      expect(FileVaultLock.heldHere(lockFile), isFalse);
    });

    test(
      'no secret or record text is ever written into the lock file',
      () async {
        final o = await vault().create(
          passphrase: pass,
          recoveryKey: recoveryKey,
        );
        await o.changePassphrase!(current: pass, next: 'Yeşil Bulut 4 Kapı');
        // While the vault is open its lock covers the whole file, and on
        // Windows a byte-range lock is mandatory: even this process may not
        // read the locked bytes (errno 33, W001). The size comes from the
        // file's metadata, which a lock does not cover: no byte at all.
        expect(FileVaultLock.heldHere(lockFile), isTrue);
        expect(lockFile.lengthSync(), 0);
        o.sink.close();
        await o.sink.lockReleased;
        // Released: the contents themselves can be read on every system.
        expect(FileVaultLock.heldHere(lockFile), isFalse);
        expect(lockFile.readAsBytesSync(), isEmpty);
      },
    );
  });

  group('S002 directory sync after a rename (F-3)', () {
    test('line-1 replace: the folder is synced after the rename', () async {
      final calls = <(String, String)>[];
      final sink = FileLogSink(
        vaultFile,
        directorySync: (dir) async {
          // Recorded with what the vault holds at that moment.
          calls.add((dir.path, vaultFile.readAsStringSync()));
          return true;
        },
      );
      await sink.create('old line 1\nline 2');
      expect(calls, hasLength(1), reason: 'create renames too');
      calls.clear();
      await sink.replaceFirstLine('new line 1');
      expect(calls, hasLength(1));
      expect(calls.single.$1, vaultFile.parent.path);
      expect(calls.single.$2, 'new line 1\nline 2\n');
    });

    test('a failed or impossible sync never turns a done write into a '
        'failure', () async {
      for (final sync in <DirectorySync>[
        (_) async => false,
        (_) async => throw const FileSystemException('no fsync here'),
        (_) => throw StateError('sync failed at once'),
      ]) {
        final sink = FileLogSink(vaultFile, directorySync: sync);
        if (vaultFile.existsSync()) vaultFile.deleteSync();
        await sink.create('a\nb');
        await sink.replaceFirstLine('c');
        expect(vaultFile.readAsStringSync(), 'c\nb\n');
      }
    });

    test('no sync when the rename itself failed', () async {
      var synced = 0;
      final sink = FileLogSink(
        vaultFile,
        rename: (tmp, to) async => throw const FileSystemException('crash'),
        directorySync: (_) async {
          synced++;
          return true;
        },
      );
      vaultFile.writeAsStringSync('a\nb\n');
      await expectLater(
        sink.replaceFirstLine('c'),
        throwsA(isA<FileSystemException>()),
      );
      expect(synced, 0);
      expect(vaultFile.readAsStringSync(), 'a\nb\n');
    });

    test('a backup save syncs the folder after its rename', () async {
      final synced = <String>[];
      Future<bool> record(Directory d) async {
        synced.add(d.path);
        return true;
      }

      final files = FileDataFiles(
        dataDir: tmp,
        vault: vaultFile,
        directorySync: record,
      );
      final where = await files.save(DataFileKind.backup, 'b.json', '{}');
      expect(synced, [File(where).parent.path]);
    });

    test('the platform sync: POSIX folders are synced for real; Windows has '
        'none; a missing folder is false, never an error', () async {
      final ok = await syncDirectory(tmp);
      expect(ok, !Platform.isWindows);
      expect(fsyncDirectoryNow(tmp.path), !Platform.isWindows);
      expect(
        await syncDirectory(
          Directory('${tmp.path}${Platform.pathSeparator}missing'),
        ),
        isFalse,
      );
    });

    test('sealed preferences sync the folder after their rename', () async {
      final o = await EncryptedVault(
        raw: FileLogSink(vaultFile, directorySync: (_) async => true),
        location: vaultFile.path,
        newKdf: cheap,
      ).create(passphrase: pass, recoveryKey: recoveryKey);
      final synced = <String>[];
      final store = sealedPreferencesBeside(
        vaultFile,
        o.sink,
        directorySync: (d) async {
          synced.add(d.path);
          return true;
        },
      );
      await store.save(const AppearanceSettings(language: LanguageChoice.tr));
      expect(synced, [vaultFile.parent.path]);
    });
  });
}
