/// The single-instance lock of an encrypted vault (S002, G-40, D-056):
/// while one Human OS process has the vault open, no other can open it.
///
/// Pure Dart: the file adapter is `FileVaultLock` (vault_lock_io.dart).
/// Development's plaintext log and non-development web (memory only) have
/// no lock.
library;

import '../../domain/errors.dart';

/// A lock beside one vault.
abstract interface class VaultLock {
  /// Whether another holder has the lock right now: another process, or
  /// another opening of the same vault in this one. Writes nothing and
  /// never throws; when it cannot tell, it answers false and [acquire]
  /// decides.
  Future<bool> heldElsewhere();

  /// Takes the lock for as long as the vault is open. Throws [VaultInUse]
  /// when another holder has it. Where the medium cannot lock at all (the
  /// lock file cannot be made, or the file system has no locks) it returns
  /// a lock that is not [HeldVaultLock.enforced]: the vault opens as it
  /// did before S002, and the checks of the encrypted sink still apply.
  Future<HeldVaultLock> acquire();

  /// True while this process itself holds the lock (S003): a session the
  /// app lock closed whose last write to the disk has not ended yet.
  bool get heldByThisProcess;
}

/// A lock this session holds.
abstract interface class HeldVaultLock {
  /// True when the operating system holds the lock for this process.
  bool get enforced;

  /// True once [release] ran.
  bool get released;

  /// Gives the lock up. Safe to call more than once; never throws.
  Future<void> release();
}

/// The vault is open in another Human OS window (or process).
class VaultInUse implements Exception, CodedError {
  const VaultInUse();

  @override
  String get code => 'VAULT_IN_USE';

  @override
  String toString() => 'VaultInUse($code)';
}
