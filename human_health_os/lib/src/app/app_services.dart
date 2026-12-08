/// Everything the UI needs at startup, built once in `main()` and injected,
/// so widget tests can run the real app on an in-memory or temp-dir vault.
library;

import 'package:flutter/foundation.dart';

import '../application/heartbeat_service.dart';
import '../config/app_config.dart';
import '../data/backup/backup_bundle.dart' show StagedRestore;
import '../data/backup/data_files.dart';
import '../data/backup/dev_import.dart' show ImportPlan, StagedImport;
import '../data/local/encrypted_vault.dart' show KeyRotation, PassphraseChanger;
import '../data/local/vault_envelope.dart' show KeyDeriver, deriveInline;
import '../core/capabilities.dart';
import '../domain/ports/health_repository.dart';
import '../domain/ports/storage_status.dart';
import '../domain/profile/profile.dart';
import '../features/genetics/genome_file_picker.dart';
import '../data/local/sealed_preferences.dart';
import '../features/today/backup_file_picker.dart' show BackupFilePicker;
import '../features/today/save_copy.dart' show SaveCopy;

class AppServices {
  const AppServices({
    required this.config,
    required this.registry,
    required this.heartbeat,
    required this.self,
    required this.storage,
    this.storageReason,
    this.storageDetail,
    this.storageNotes = const [],
    this.loadWarnings = const [],
    this.dataFiles,
    this.makeBackup,
    this.lockStorage,
    this.restartRequired,
    this.checkpointSaved,
    this.recordsAppended,
    this.genomePicker,
    this.saveCopy,
    this.vaultPreferences,
    this.deriveKey = deriveInline,
    this.backupPicker,
    this.reopenAfterRestore,
    this.replacedBy,
    this.reloadPage,
    this.closeVault,
    this.planDevelopmentImport,
    this.stageDevelopmentImport,
    this.changePassphrase,
    this.rotateKey,
    this.writeWatch,
  });

  final AppConfig config;
  final CapabilityRegistry registry;
  final HeartbeatService heartbeat;
  final Profile self;
  final StorageDescription storage;

  /// Why data is or is not saved durably, as reported by the adapter; null
  /// when no adapter reported one (tests). The UI localizes it
  /// (`S.storageNotice`).
  final StorageReason? storageReason;

  /// Context for [storageReason] (a variable name or an error code).
  final String? storageDetail;

  /// Things the adapter did at startup (e.g. moved the data folder).
  final List<StorageNote> storageNotes;

  /// Saved entries skipped while opening the vault.
  final List<LoadWarning> loadWarnings;

  /// Backups and exports (F005); null when this build may not write them.
  final DataFiles? dataFiles;

  /// A backup bundle of the stored vault as it is now (plaintext log or
  /// encrypted envelope, byte for byte); null for a memory-only store.
  final Future<String> Function(DateTime now)? makeBackup;

  /// Opens encrypted backups (Argon2id; an isolate on native).
  final KeyDeriver deriveKey;

  /// Stops all writes in this session with a code (before a restore or an
  /// import switches the vault file) and completes once the writes already
  /// in flight have landed (R026).
  final Future<void> Function(String code)? lockStorage;

  /// True once the vault file was replaced in this session: every screen
  /// must stop offering writes, backups and exports until a restart.
  final ValueNotifier<bool>? restartRequired;

  /// Where the upgrade checkpoint was saved in this session (a backup made
  /// before the first record of a newer schema); null until then (F007).
  final ValueNotifier<String?>? checkpointSaved;

  /// Counts the records written in this session; screens that depend on
  /// whether the store holds records listen to it (F005-S3: the import
  /// entry leaves once a record exists). Null where nothing reports it.
  final ValueNotifier<int>? recordsAppended;

  /// Chooses a raw DNA file (G001); null means the system dialog. Tests and
  /// the browser smoke put a fake here instead of a native dialog.
  final GenomeFilePicker? genomePicker;

  /// Copies a saved file out of a phone's private folder (M002); null means
  /// the system dialog on phones and none elsewhere. Tests put a fake here.
  final SaveCopy? saveCopy;

  /// Display preferences sealed beside an opened encrypted vault (U018);
  /// the app adopts them once the vault is open.
  final SealedAppearanceStore? vaultPreferences;

  /// Chooses a backup file to restore where saved backups cannot be listed
  /// (the browser, G-29); null means the system chooser. Tests put a fake.
  final BackupFilePicker? backupPicker;

  /// Session-only builds (G-32): reopens the session on the restored memory
  /// store and hands the new services to [replacedBy]. Null elsewhere: a
  /// restore there needs a restart.
  final Future<void> Function()? reopenAfterRestore;

  /// Set once this session was reopened on restored data; the app shows the
  /// new services from then on.
  final ValueNotifier<AppServices?>? replacedBy;

  /// Reloads the page: in the browser the way out once a restore has run,
  /// whether it finished or not (G-29). Null outside the browser.
  final void Function()? reloadPage;

  /// Closes an opened encrypted vault for the app lock (G-36, D-046): a
  /// record write in flight finishes, then every later write is refused,
  /// the decrypted state is dropped and the data key is overwritten in
  /// memory. Writes nothing. Null where there is no key to drop
  /// (development builds, memory-only sessions).
  final Future<void> Function()? closeVault;

  /// Compares a checked development file with the unlocked encrypted vault
  /// (F005-S4, G-76, D-053): new records, records already here (skipped),
  /// conflicting ones (blocking). Writes nothing. Null exactly where
  /// [stageDevelopmentImport] is.
  final Future<ImportPlan> Function(StagedImport source)? planDevelopmentImport;

  /// Builds, in memory, the unlocked encrypted vault with the plan's
  /// records added (after its log header when it holds none, F005-S3,
  /// D-050; after its stored lines, unchanged, when it holds records,
  /// F005-S4, D-053), ready for the restore adapter's staged write. Writes
  /// nothing. Null where there is no encrypted vault whose file a restore
  /// can replace (development builds, memory-only sessions, the browser).
  final Future<StagedRestore> Function(ImportPlan plan, DateTime now)?
  stageDevelopmentImport;

  /// Changes the passphrase of the open encrypted vault (S001, G-33 first
  /// slice). Null wherever no encrypted vault is open: development builds
  /// (a plaintext log), memory-only sessions and non-development web
  /// builds (memory only, G-32). Settings shows "Change passphrase" only
  /// when it is set.
  final PassphraseChanger? changePassphrase;

  /// Rotates the data key of the open encrypted vault (S002, G-33 second
  /// slice): every entry sealed again under a new key, with a new recovery
  /// key. Null wherever [changePassphrase] is, and where the store cannot
  /// replace the vault file in one step. Settings shows "Rotate the key"
  /// only when it is set.
  final KeyRotation? rotateKey;

  /// Whether a save waits longer than usual for the disk or did not finish
  /// in time (S003, S002 review R-6); the app shows it above every page.
  /// Null where the repository has no write queue to watch.
  final StorageWriteWatch? writeWatch;
}
