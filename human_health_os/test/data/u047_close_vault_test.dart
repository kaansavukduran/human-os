// U047 (S002 R-5): the app lock's close (`closeVaultOf`) drops the data key
// and gives up the single-instance lock even when closing the repository
// throws. Before U047 the sink was closed after `repo.close()` with no
// `finally`, so a throwing close left the key in memory and the lock held
// in this process until a restart. Synthetic data only; cheap Argon2id; a
// real file lock in a temp folder.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/bootstrap.dart' show closeVaultOf;
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/data/local/storage_io.dart';
import 'package:human_health_os/src/data/local/vault_envelope.dart';
import 'package:human_health_os/src/data/local/vault_lock_io.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';

import 's002_vault_lock_test.dart' show cheap, pass, recoveryKey;

/// A repository over [sink] whose close fails (injected; today's
/// `LogRepository.close` cannot throw).
class ThrowingCloseRepository extends LogRepository {
  ThrowingCloseRepository(EncryptedLogSink sink)
    : super(
        sink: sink,
        durability: StorageDurability.localFile,
        location: 'synthetic test vault',
        encrypted: true,
      );

  int closes = 0;

  @override
  Future<void> close([String code = 'VAULT_LOCKED']) async {
    closes++;
    throw StateError('synthetic close failure');
  }
}

void main() {
  late Directory dir;
  late File vaultFile;
  late File lockFile;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('hhos-u047-');
    vaultFile = File('${dir.path}/vault.hhosvault');
    lockFile = openLockFileOf(vaultFile);
  });
  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  EncryptedVault vault() => EncryptedVault(
    raw: FileLogSink(vaultFile),
    location: vaultFile.path,
    newKdf: cheap,
    lock: FileVaultLock(lockFile),
  );

  test('a close that throws: the error still reaches the caller, but the '
      'key is dropped and the lock is free; the vault unlocks again', () async {
    final opened = await vault().create(
      passphrase: pass,
      recoveryKey: recoveryKey,
    );
    expect(FileVaultLock.heldHere(lockFile), isTrue);
    final repo = ThrowingCloseRepository(opened.sink);
    final close = closeVaultOf(repo);
    expect(close, isNotNull);

    await expectLater(close!(), throwsA(isA<StateError>()));
    expect(repo.closes, 1);
    // The key is gone: every later read through the sink is refused.
    expect(opened.sink.isClosed, isTrue);
    await expectLater(
      opened.sink.read(),
      throwsA(
        isA<StorageWriteRefused>().having(
          (e) => e.code,
          'code',
          'VAULT_LOCKED',
        ),
      ),
    );
    // The lock is given up in this process, not leaked until a restart.
    expect(FileVaultLock.heldHere(lockFile), isFalse);
    expect((await vault().inspect()).access, VaultAccess.unlock);
    final again = await vault().unlock(pass);
    expect(FileVaultLock.heldHere(lockFile), isTrue);
    again.sink.close();
    await again.sink.lockReleased;
    // Nothing is ever written into the lock file.
    expect(lockFile.lengthSync(), 0);
  });

  test('a close that works is unchanged: key dropped, lock free', () async {
    final opened = await vault().create(
      passphrase: pass,
      recoveryKey: recoveryKey,
    );
    await closeVaultOf(opened.repository)!();
    expect(opened.repository.isClosed, isTrue);
    expect(opened.sink.isClosed, isTrue);
    expect(FileVaultLock.heldHere(lockFile), isFalse);
  });
}
