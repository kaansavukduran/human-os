/// The encrypted vault before it is opened (ladder F006): what the user
/// must do first, and the only ways to do it. Staging, production and
/// portable builds persist health data through this and nothing else; a
/// failed step writes nothing and never opens a plaintext store.
///
/// Key states (v0.24 "Key loss", DR-09):
/// - NO_VAULT ([VaultAccess.create]): create one with a passphrase and a
///   recovery key shown once, or keep the session in memory only;
/// - LOCKED ([VaultAccess.unlock]): the passphrase opens it;
/// - WRONG_PASSPHRASE: [CryptoFailure] `NOT_AUTHENTIC`; nothing changes;
/// - RECOVERY: the recovery key opens it and a new passphrase replaces the
///   old one ([recover]);
/// - KEY_SLOTS_CHANGED (S007, G-39): line 1's key slots are not proven as
///   a set (a slot removed, put back from an older copy, edited or
///   reordered, or the MAC dropped): the passphrase does not open it; the
///   recovery key opens it only when the person chooses to rebuild the
///   slot list ([recover] with `rebuildKeySlots`);
/// - KEY_LOST (declared by the user): the vault cannot be decrypted by
///   anyone; it is never opened, reset or deleted. [setAside] moves it
///   under a new name before a new vault is created;
/// - UNREADABLE ([VaultAccess.unreadable]): newer or damaged; untouched;
/// - IN_USE ([VaultAccess.inUse], S002): another Human OS process has it
///   open ([VaultLock]); nothing is offered but trying again.
///
/// Pure Dart: the stored bytes go through a [LogSink].
library;

import '../../core/ids.dart';
import '../../domain/errors.dart';
import '../../domain/ports/health_repository.dart';
import '../backup/data_files.dart';
import '../crypto/vault_crypto.dart';
import 'log_repository.dart';
import 'sealed_preferences.dart';
import 'vault_envelope.dart';
import 'vault_lock.dart';

/// What has to happen before the vault can be used.
enum VaultAccess {
  /// No vault yet.
  create,

  /// A vault exists and is locked.
  unlock,

  /// The stored file cannot be used by this app ([VaultInspection.code]).
  unreadable,

  /// Another Human OS window (process) has the vault open (S002, G-40).
  inUse,
}

class VaultInspection {
  const VaultInspection(this.access, [this.code]);

  final VaultAccess access;

  /// Why the vault is [VaultAccess.unreadable] (`ENVELOPE_NEWER`, …).
  final String? code;
}

/// An unlocked vault, ready for the app.
class OpenedVault {
  const OpenedVault({
    required this.repository,
    required this.report,
    required this.sink,
    this.files,
    this.preferences,
    this.changePassphrase,
    this.rotateKey,
  });

  final LogRepository repository;
  final LoadReport report;
  final EncryptedLogSink sink;

  /// Encrypted backups beside the vault; null when this place has none.
  final DataFiles? files;

  /// Display preferences sealed beside the vault; null when none can be kept.
  final SealedAppearanceStore? preferences;

  /// Changes the passphrase while the vault is open (S001); see
  /// [EncryptedVault.changePassphraseOf].
  final PassphraseChanger? changePassphrase;

  /// Seals every entry again under a new data key (S005); see
  /// [EncryptedVault.rotateKeyOf]. Null where the store cannot replace the
  /// file in one step.
  final KeyRotation? rotateKey;
}

/// A data-key rotation of an open vault (S005, G-33 second slice).
class KeyRotation {
  const KeyRotation({required this.check, required this.rotate});

  /// Checks the current passphrase against the stored passphrase slot,
  /// after the writes in flight; writes nothing. Lets the screen say "wrong
  /// passphrase" before it shows a new recovery key.
  final Future<void> Function(String current) check;

  /// Checks [current] again and seals every entry under a new data key,
  /// wrapped under [current] and the new [recoveryKey].
  final Future<void> Function({
    required String current,
    required String recoveryKey,
  })
  rotate;
}

/// Changes the passphrase of an open vault: [current] is checked against
/// the stored passphrase slot, then [next] replaces it.
typedef PassphraseChanger = Future<void> Function({
  required String current,
  required String next,
});

/// A new passphrase refused before any key is derived or anything written.
class PassphraseChangeRefused implements Exception, CodedError {
  const PassphraseChangeRefused(this.code);

  /// `PASSPHRASE_TOO_SHORT` (the rule of first setup and recovery) ·
  /// `PASSPHRASE_UNCHANGED` (the new one is the current one).
  @override
  final String code;

  @override
  String toString() => 'PassphraseChangeRefused($code)';
}

/// Minimum passphrase length in characters (Unicode code points). No
/// composition rules: length is what resists guessing (NIST SP 800-63B).
const int minPassphraseLength = 12;

bool passphraseLongEnough(String p) => p.runes.length >= minPassphraseLength;

/// How long a data-key rotation waits for a display-preference save still
/// running before it (S007, S006 review F-2): well inside the write
/// queue's give-up time, so a hung preference write refuses the rotation
/// and never stops the session's saving.
const Duration preferencesWaitBeforeRotation = Duration(seconds: 5);

/// [preferencesWaitBeforeRotation], or half of [repository]'s give-up time
/// when that is shorter (tests).
Duration preferencesWaitBefore(LogRepository repository) {
  final half = repository.giveUpAfter ~/ 2;
  return half < preferencesWaitBeforeRotation
      ? half
      : preferencesWaitBeforeRotation;
}

class EncryptedVault {
  EncryptedVault({
    required this.raw,
    required this.location,
    this.durability = StorageDurability.localFile,
    this.derive = deriveInline,
    KdfParams Function()? newKdf,
    this.setAsideStore,
    this.filesFor,
    this.preferencesFor,
    this.clock = const SystemClock(),
    this.ids,
    this.lock,
  }) : newKdf = newKdf ?? KdfParams.forNewKey;

  /// One process at a time (S002, G-40): taken before the vault is
  /// created, unlocked or recovered, held while it is open, given up when
  /// its sink closes ([EncryptedLogSink.close]) or the step fails. Null
  /// where there is no file to lock (memory, tests).
  final VaultLock? lock;

  /// Where the envelope is stored.
  final LogSink raw;

  /// Human-readable location (a path). No health data.
  final String location;
  final StorageDurability durability;
  final KeyDeriver derive;

  /// Key-derivation parameters for every new wrapped key. Production uses
  /// [KdfParams.forNewKey]; tests may pass a cheaper cost.
  final KdfParams Function() newKdf;

  /// Moves the stored vault aside under a new name and returns where it
  /// went. Never deletes. Null where the medium cannot do that.
  final Future<String> Function(DateTime now)? setAsideStore;

  /// Encrypted backups for an opened vault.
  final DataFiles? Function(EncryptedLogSink sink)? filesFor;

  /// Display preferences sealed beside an opened vault (U018).
  final SealedAppearanceStore? Function(EncryptedLogSink sink)? preferencesFor;
  final Clock clock;
  final IdGenerator? ids;

  /// Reads only; never writes. A file that exists but cannot be read (a
  /// lock held by another program, missing permissions) is unreadable
  /// with `VAULT_READ_FAILED`, so the gate can explain it.
  Future<VaultInspection> inspect() async {
    if (await lock?.heldElsewhere() ?? false) {
      return const VaultInspection(VaultAccess.inUse);
    }
    final String? text;
    try {
      text = await raw.read();
    } catch (_) {
      return const VaultInspection(VaultAccess.unreadable, 'VAULT_READ_FAILED');
    }
    switch (detectStoredVault(text)) {
      case StoredVaultKind.none:
        return const VaultInspection(VaultAccess.create);
      case StoredVaultKind.plaintext:
        return const VaultInspection(VaultAccess.unreadable, 'NOT_ENCRYPTED');
      case StoredVaultKind.unknown:
        return const VaultInspection(
          VaultAccess.unreadable,
          'ENVELOPE_UNREADABLE',
        );
      case StoredVaultKind.encrypted:
        try {
          EnvelopeHeader.parse(
            text!.split('\n').firstWhere((l) => l.trim().isNotEmpty),
          );
          return const VaultInspection(VaultAccess.unlock);
        } on VaultEnvelopeError catch (e) {
          return VaultInspection(VaultAccess.unreadable, e.code);
        }
    }
  }

  /// Creates a new vault. Throws [VaultEnvelopeError] `VAULT_EXISTS` when
  /// anything is stored already (it is never overwritten), [VaultInUse]
  /// when another process holds the lock.
  Future<OpenedVault> create({
    required String passphrase,
    required String recoveryKey,
  }) async {
    if (!passphraseLongEnough(passphrase)) {
      throw ArgumentError('passphrase too short');
    }
    return _locked((held) async {
      if (detectStoredVault(await raw.read()) != StoredVaultKind.none) {
        throw const VaultEnvelopeError('VAULT_EXISTS');
      }
      return _open(
        EncryptedLogSink.forNewVault(
          raw,
          passphrase: passphrase,
          recoveryKey: recoveryKey,
          derive: derive,
          newKdf: newKdf,
        ),
        held,
      );
    });
  }

  /// Opens the vault with its passphrase. A wrong one throws
  /// [CryptoFailure] `NOT_AUTHENTIC` and changes nothing; [VaultInUse]
  /// when another process holds the lock (checked before any key is
  /// derived); [VaultEnvelopeError] `KEY_SLOTS_CHANGED` when line 1's key
  /// slots are not proven as a set (S007), with nothing written.
  ///
  /// A vault whose line 1 was written before S007 (no key-slot MAC) opens
  /// as before, and is given the MAC right after it opened
  /// ([_addKeySlotMac], D-064).
  Future<OpenedVault> unlock(String passphrase) => _locked((held) async {
    final opened = await _open(
      await EncryptedLogSink.unlock(
        raw,
        passphrase,
        kind: KeyKind.passphrase,
        derive: derive,
      ),
      held,
    );
    await _addKeySlotMac(opened);
    return opened;
  });

  /// Gives an older line 1 the key-slot MAC (S007, D-064), in the open
  /// vault's write queue, before any record is written. Only line 1 changes
  /// (temporary file and one rename: after a crash the old or the new line
  /// 1 is there, and both open). A failure keeps the vault open as it is;
  /// the MAC is added at the next unlock or line-1 write instead. S008: the
  /// same write binds the passphrase slot to the MAC when it is not yet
  /// (also on a line 1 that S007 gave the MAC with its older slots).
  Future<void> _addKeySlotMac(OpenedVault opened) async {
    if (!opened.sink.keySlotsMigrationDue) return;
    try {
      await opened.repository.exclusive(() async {
        await opened.sink.addKeySlotMac();
      });
    } catch (_) {
      // Stays without the MAC; nothing else depends on it.
    }
  }

  /// Runs [step] holding the lock; a step that fails gives it up again.
  Future<OpenedVault> _locked(
    Future<OpenedVault> Function(HeldVaultLock? held) step,
  ) async {
    final held = await lock?.acquire();
    try {
      return await step(held);
    } catch (_) {
      await held?.release();
      rethrow;
    }
  }

  /// Opens the vault with the recovery key and replaces the passphrase.
  /// A wrong key throws [CryptoFailure] `NOT_AUTHENTIC` and changes nothing.
  ///
  /// The key slots are checked as a set first (S007, G-39). When the
  /// recovery key opens the vault but the slot list is not proven (a slot
  /// removed, put back, edited or reordered, the MAC dropped, or an older
  /// line 1 without its passphrase slot or with slots no app writes), the
  /// recovery is refused with [VaultEnvelopeError] `KEY_SLOTS_CHANGED` and
  /// nothing written, unless [rebuildKeySlots]: the person was told and
  /// chose to rebuild the list. Line 1 then holds only the new passphrase
  /// slot and this recovery slot, under a new MAC; no other slot is kept
  /// and none is added back silently.
  Future<OpenedVault> recover({
    required String recoveryKey,
    required String newPassphrase,
    bool rebuildKeySlots = false,
  }) async {
    if (!passphraseLongEnough(newPassphrase)) {
      throw ArgumentError('passphrase too short');
    }
    return _locked((held) async {
      final sink = await EncryptedLogSink.unlock(
        raw,
        recoveryKey,
        kind: KeyKind.recovery,
        derive: derive,
        acceptChangedSlots: rebuildKeySlots,
      );
      final rebuild =
          sink.slotsChanged ||
          (!sink.keySlotsSealed && !sink.keySlotsUsualShape);
      if (rebuild && !rebuildKeySlots) {
        sink.close();
        throw const VaultEnvelopeError(keySlotsChanged);
      }
      // Open and parse first: a vault this app cannot use (written by a
      // newer app, or damaged) is refused before anything is written
      // (review finding). Opening an existing vault only reads; the sealed
      // lines do not change, so the opened state stays valid after the new
      // passphrase.
      final opened = await _open(sink, held);
      await sink.changePassphrase(
        newPassphrase,
        newKdf: newKdf,
        rebuildSlots: rebuild,
      );
      return opened;
    });
  }

  bool get canSetAside => setAsideStore != null;

  /// True while this app itself still holds the vault's lock because the
  /// last session's write to the disk has not ended (S003: the app lock
  /// closed it while a write hung). The gate then says it waits for the
  /// disk, not for "another window".
  bool get waitingForLastSave =>
      (lock?.heldByThisProcess ?? false) && (_lastSink?.writing ?? false);

  /// The sink of the session opened last (S003).
  EncryptedLogSink? _lastSink;

  /// Keeps the stored vault under a new name (key lost, or a damaged file)
  /// so a new one can be created. Returns where it was kept. Holds the
  /// single-instance lock while it moves the file (S002 review): throws
  /// [VaultInUse], and moves nothing, while another window has the vault
  /// open, so a gate shown before that window unlocked cannot move its
  /// live vault away from under it.
  Future<String> setAside() async {
    final held = await lock?.acquire();
    try {
      return await setAsideStore!(clock.nowUtc());
    } finally {
      await held?.release();
    }
  }

  Future<OpenedVault> _open(EncryptedLogSink sink, HeldVaultLock? held) async {
    // Given up when the sink closes (the app lock, or the app closing).
    if (held != null) sink.holdLock(held);
    _lastSink = sink;
    final repository = LogRepository(
      sink: sink,
      durability: durability,
      location: location,
      encrypted: true,
      clock: clock,
      ids: ids,
    );
    final report = await repository.open();
    // One store for the session: the appearance saves and the rotation's
    // second sealing share its queue (S006, S005 review F-3). Leftovers of
    // earlier preference writes are removed in the background from now on,
    // under the vault's lock (S007, S006 review F-4: listed off the UI
    // isolate; nothing waits for it).
    final preferences = preferencesFor?.call(sink);
    preferences?.tidy().ignore();
    return OpenedVault(
      repository: repository,
      report: report,
      sink: sink,
      files: filesFor?.call(sink),
      preferences: preferences,
      changePassphrase: changePassphraseOf(repository, sink),
      rotateKey: raw is VerifiedReplaceable
          ? rotateKeyOf(repository, sink, preferences)
          : null,
    );
  }

  /// How the data key of the open vault ([repository] over [sink]) is
  /// rotated (S005, G-33 second slice, D-062): after the record writes in
  /// flight and before later ones ([LogRepository.exclusive]); refused once
  /// the session stopped writing (restore, import switch, app lock), and
  /// with `KEY_ROTATION_RUNNING` while another rotation of this session has
  /// not ended (never queued behind it). The passphrase stays; the recovery
  /// key is the new one the person confirmed. The display preferences
  /// sealed beside the vault ([preferences]) are sealed again under the new
  /// key once the vault file is replaced; a failure there keeps the
  /// rotation (the preferences then read as unusable and fall back to the
  /// defaults, as for any unusable file). The whole rotation runs in the
  /// preferences' own queue ([SealedAppearanceStore.sealAgainAround], S006):
  /// a preference save started meanwhile waits and then seals under the
  /// new key, so no choice is lost or sealed under the old key. A
  /// preference save that is still running is waited for at most
  /// [preferencesWaitBefore] (S007, S006 review F-2): when it has not ended
  /// by then (a disk that hangs) the rotation is refused with
  /// [KeyRotationRefused] `PREFERENCES_NOT_RESPONDING` and nothing written,
  /// instead of holding the write queue until the session stops saving.
  KeyRotation rotateKeyOf(
    LogRepository repository,
    EncryptedLogSink sink, [
    SealedAppearanceStore? preferences,
  ]) {
    var running = false;
    return KeyRotation(
      check: (current) => repository.exclusive(
        () => sink.checkPassphrase(
          current,
          keyWork: repository.outsideDiskBounds,
        ),
      ),
      rotate: ({required String current, required String recoveryKey}) async {
        if (running) throw const KeyRotationRefused('KEY_ROTATION_RUNNING');
        running = true;
        try {
          await repository.exclusive(() async {
            Future<void> rotate() => sink.rotateDataKey(
              current: current,
              recoveryKey: recoveryKey,
              newKdf: newKdf,
              keyWork: repository.outsideDiskBounds,
            );
            await (preferences?.sealAgainAround(
                  rotate,
                  wait: preferencesWaitBefore(repository),
                ) ??
                rotate());
          });
        } finally {
          running = false;
        }
      },
    );
  }

  /// How the passphrase of the open vault ([repository] over [sink]) is
  /// changed (S001, G-33 first slice). The new passphrase follows the rule
  /// of first setup and recovery ([passphraseLongEnough]) and must differ
  /// from [current]; the change runs after the record writes in flight and
  /// before later ones, and is refused once the session stopped writing
  /// (a restore replaced the file, or the app lock closed the vault).
  /// Only line 1 changes: the data key, the recovery slot and every sealed
  /// line stay as they are (no key rotation).
  PassphraseChanger changePassphraseOf(
    LogRepository repository,
    EncryptedLogSink sink,
  ) => ({required String current, required String next}) async {
    if (!passphraseLongEnough(next)) {
      throw const PassphraseChangeRefused('PASSPHRASE_TOO_SHORT');
    }
    if (next == current) {
      throw const PassphraseChangeRefused('PASSPHRASE_UNCHANGED');
    }
    await repository.exclusive(
      () => sink.replacePassphrase(
        current: current,
        next: next,
        newKdf: newKdf,
        // Argon2id is not a wait for the disk (U052, S003 review L-4).
        keyWork: repository.outsideDiskBounds,
      ),
    );
  };
}
