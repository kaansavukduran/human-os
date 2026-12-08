import 'dart:convert' show jsonDecode;

import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/export.dart';
import '../../data/backup/backup_bundle.dart';
import '../../data/backup/data_files.dart';
import '../../data/backup/dev_import.dart';
import '../../core/redact.dart' show errorCode;
import '../../data/crypto/recovery_key.dart' show RecoveryKeyFormatError;
import '../../data/local/vault_envelope.dart' show KeyKind;
import '../../l10n/strings.dart';
import '../../presentation/widgets/sheet_parts.dart'
    show ClearOnCover, InViewWhenShown;
import '../../presentation/widgets/status_chip.dart';
import '../../presentation/widgets/whole_label_field.dart';
import '../../presentation/widgets/whole_words.dart';
import '../../navigation/destination_switch.dart';
import '../../navigation/destinations.dart' show DestinationId;
import '../import/measurement_import_screen.dart';
import '../timeline/timeline_screen.dart' show fmtWhen;
import 'backup_file_picker.dart';
import 'save_copy.dart';

/// Your data (ladder F005, F006): create a backup, export the records, check
/// a saved backup and restore one through the staged restore gate. An
/// encrypted vault's backups stay encrypted; restoring one needs the
/// backup's own passphrase or recovery key. Export from an encrypted vault
/// writes plaintext, so it runs only after a warning, a required
/// confirmation and a place the person chooses (G-34, D-044). In the
/// browser a backup file the person chooses goes through the same gate,
/// with a preview before anything changes (G-29).
class YourDataCard extends StatefulWidget {
  const YourDataCard({super.key, required this.services});

  final AppServices services;

  @override
  State<YourDataCard> createState() => _YourDataCardState();
}

class _YourDataCardState extends State<YourDataCard> {
  /// Anything opened over Today (a page such as the summary, Genetics,
  /// Settings or the measurement import; a sheet; a dialog): the card's
  /// last answer goes first, or it was read out again when Today came back
  /// ("Saved to …" or a refusal, after nothing but Back; U058). U056
  /// cleared it before the card's own dialogs only. "Save a copy" goes with
  /// it: its words say the copy is not encrypted (each listed backup keeps
  /// its own, U059).
  ///
  /// After a restore ran, its answer stays (U058 review): it is the only
  /// place that says where the previous data file was kept, or that the
  /// previous file is back, and nothing else can be done on the card until
  /// a restart. It stays drawn and readable but is no longer a live
  /// region, so it is not read out again when Today comes back.
  ///
  /// Runs inside [ClearOnCover] (U059): only the answer's lines, which
  /// listen to [_line], are built again; the card, its buttons and its
  /// backup rows are not.
  void _onCovered() {
    if (_message == null && _copyable == null) return;
    _copyable = null;
    if (_restored && _message != null) {
      _quietAnswer = _answers;
    } else {
      _message = null;
    }
    _line.value++;
  }

  /// Ticks when [_onCovered] changed the answer: the answer's lines alone
  /// build again.
  final _line = ValueNotifier<int>(0);

  /// The answer ([_answers]) that stays after a cover without being read
  /// out again; a later answer is a live region again.
  int _quietAnswer = -1;

  List<SavedFile> _backups = const [];

  /// Each listed backup's kind, read from its manifest (U060), by name.
  Map<String, _BackupKind> _kinds = const {};

  /// Kinds already read, by file (id, time, size): a file that has not
  /// changed is not read again on every reload. A file that could not be
  /// read is not kept here: it is tried again on the next reload.
  final Map<String, _BackupKind> _kindCache = {};

  /// True while the encrypted vault holds no records: the import entry
  /// then explains a first import (F005-S3, D-050); otherwise a merge
  /// (F005-S4, D-053).
  bool _vaultEmpty = false;
  String? _message;
  bool _messageIsError = false;

  /// Answers shown on the message line so far ([InViewWhenShown.attempt],
  /// U056): an answer that comes before the next frame (a backup or an
  /// import refused at once) leaves the line in place, so the same words
  /// again were silent and the line was not brought back into view.
  int _answers = 0;

  /// Whether the last answer came right after one of this card's dialogs
  /// closed ([InViewWhenShown.sayAgain]): the dialog hides the page from
  /// screen readers until it is gone, so the line is a new node when the
  /// page comes back and its live region reads it out; said again as well,
  /// it was heard twice.
  bool _afterDialog = false;

  /// The file just saved, when it can be copied out (phones, M002).
  Copyable? _copyable;
  bool _busy = false;

  /// What is running while [_busy] (said in words, announced).
  String? _busyLabel;

  /// Kept in AppServices, not here: leaving and returning to Today must not
  /// re-enable writes after a restore (review finding).
  bool get _restored => _s.restartRequired?.value ?? false;

  AppServices get _s => widget.services;
  DataFiles? get _files => _s.dataFiles;

  @override
  void initState() {
    super.initState();
    _reload();
    // A checkpoint made by a save elsewhere on Today shows up in the list.
    widget.services.checkpointSaved?.addListener(_reload);
    // A record saved anywhere ends "the vault is empty": the import entry
    // says at once that records are merged, not on the next visit.
    widget.services.recordsAppended?.addListener(_recheckEmpty);
  }

  @override
  void dispose() {
    widget.services.checkpointSaved?.removeListener(_reload);
    widget.services.recordsAppended?.removeListener(_recheckEmpty);
    _line.dispose();
    super.dispose();
  }

  Future<bool> _isVaultEmpty() async =>
      _s.stageDevelopmentImport != null &&
      (await _s.heartbeat.repository.records(_s.self.id)).isEmpty;

  Future<void> _recheckEmpty() async {
    if (!_vaultEmpty) return;
    final empty = await _isVaultEmpty();
    if (mounted && empty != _vaultEmpty) setState(() => _vaultEmpty = empty);
  }

  Future<void> _reload() async {
    final f = _files;
    if (f == null || !f.canRestore) return;
    final list = await f.backups();
    final kinds = <String, _BackupKind>{};
    for (final b in list) {
      kinds[b.name] = await _kindOfFile(f, b);
    }
    final empty = await _isVaultEmpty();
    if (mounted) {
      setState(() {
        _backups = list;
        _kinds = kinds;
        _vaultEmpty = empty;
      });
    }
  }

  Future<void> _run(
    Future<String> Function(S s) action,
    S s, {
    String? busy,
    bool chosenFile = false,
    bool importing = false,
    bool afterDialog = false,
  }) async {
    setState(() {
      _busy = true;
      _busyLabel = busy ?? s.busyWorking;
      _message = null;
      _copyable = null;
    });
    try {
      final msg = await action(s);
      _message = msg;
      _messageIsError = false;
      _answers++;
      _afterDialog = afterDialog;
      await _reload();
    } catch (e) {
      _message = _describe(e, s, chosenFile: chosenFile, importing: importing);
      _messageIsError = true;
      _answers++;
      _afterDialog = afterDialog;
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _busyLabel = null;
        });
      }
    }
  }

  /// The reason in words; for a chosen file also the way out. Once a
  /// restore has stopped this session's writes (even one that then failed)
  /// another file cannot be tried: the way out is a reload in the browser
  /// (R018), a restart elsewhere (said by the message itself). [importing]:
  /// records were being brought in, so the words name that, not a restore.
  String _describe(
    Object e,
    S s, {
    bool chosenFile = false,
    bool importing = false,
  }) {
    final inBrowser = _files?.restoresChosenFile ?? false;
    if (e is BackupError && inBrowser) {
      final browser = s.browserRestoreFailed(
        e.code,
        e.message,
        importing: importing,
      );
      if (browser != null) return browser;
    }
    final again = !chosenFile
        ? ''
        : !_restored
        ? '\n${s.tryAnotherFile}'
        : inBrowser
        ? '\n${s.reloadToGoOn}'
        : '';
    return switch (e) {
      ImportError() => s.importError(e.code, e.detail) + again,
      BackupError() => s.backupError(e.code, e.message, importing) + again,
      RecoveryKeyFormatError() => s.recoveryKeyFormat,
      // A read, write or rename failed outside the restore gate's checks;
      // nothing was switched (review finding: it used to say "storage").
      _ => s.dataFileFailed(errorCode(e) ?? e.runtimeType.toString()) + again,
    };
  }

  /// [afterDialog]: the answer comes as one of this card's dialogs closes.
  void _say(String? message, {bool error = false, bool afterDialog = false}) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _busyLabel = null;
      _message = message;
      _messageIsError = error;
      _copyable = null;
      if (message != null) {
        _answers++;
        _afterDialog = afterDialog;
      }
    });
  }

  void _working(String label) {
    if (!mounted) return;
    setState(() {
      _busy = true;
      _busyLabel = label;
      _message = null;
      _copyable = null;
    });
  }

  /// No more writes from this session, and the ones already in flight
  /// landed (R026): the adapter re-reads the vault after this, so a record
  /// saved meanwhile refuses the switch instead of being lost.
  Future<void> _lockAfterRestore() async {
    _s.restartRequired?.value = true;
    await _s.lockStorage?.call('RESTART_REQUIRED');
  }

  Future<String> _backup(S s) async {
    final now = DateTime.now().toUtc();
    final bundle = await _s.makeBackup!(now);
    final where = await _files!.save(
      DataFileKind.backup,
      backupFileName(_s.storage.vaultId, now),
      bundle,
    );
    return _saved(s, where, (
      name: backupFileName(_s.storage.vaultId, now),
      text: bundle,
      mime: 'application/json',
    ));
  }

  Future<String> _export(S s) async {
    final now = DateTime.now().toUtc();
    final json = exportRecordsJson(
      profile: _s.self,
      records: await _s.heartbeat.repository.records(_s.self.id),
      exportedAt: now,
      appVersion: _s.config.version,
    );
    final where = await _files!.save(
      DataFileKind.export,
      exportFileName(now),
      json,
    );
    return _saved(s, where, (
      name: exportFileName(now),
      text: json,
      mime: 'application/json',
    ));
  }

  /// On phones the folder is private: say so and offer a copy (M002).
  String _saved(S s, String where, Copyable file) {
    if (saveCopyFor(_s) == null) return s.savedTo(where);
    _copyable = file;
    return _s.storage.encrypted
        ? s.savedInApp
        : '${s.savedInApp} ${s.copyNotEncrypted}';
  }

  Future<void> _saveCopy(S s) async {
    final file = _copyable;
    if (file == null) return;
    await _copyOut(s, () async => file);
  }

  /// A listed backup copied out (U059): "Save a copy" goes with the answer
  /// when anything covers Today (U058), so each backup kept in the app has
  /// its own. The same bytes as in the app's folder (an encrypted vault's
  /// backups stay encrypted), through the same system save dialog; nothing
  /// else is written.
  ///
  /// In a build that keeps data only in the encrypted vault, a listed
  /// backup that is not encrypted (a development build's, left in the same
  /// folder of the same app) is never copied out: refused in words before
  /// the save dialog opens (U059 review). Plain data leaves such a build
  /// only through its own export, which says so first.
  ///
  /// A backup whose manifest cannot be read is not guessed to be either
  /// kind (U060): such a build refuses it in those words.
  Future<void> _copyBackup(SavedFile f, S s) => _copyOut(s, () async {
    final text = await _files!.read(f);
    if (_s.storage.encrypted) {
      switch (_kindOf(text)) {
        case _BackupKind.encrypted:
          break;
        case _BackupKind.plain:
          throw const _CopyRefused(_BackupKind.plain);
        case _BackupKind.unknown:
          throw const _CopyRefused(_BackupKind.unknown);
      }
    }
    return (name: f.name, text: text, mime: 'application/json');
  });

  /// What a backup's manifest says it is (U059 review, U060): encrypted
  /// or not; [_BackupKind.unknown] when the text is not a backup whose
  /// manifest names either, never a guess.
  static _BackupKind _kindOf(String text) {
    try {
      final doc = jsonDecode(text);
      final m = doc is Map ? doc['manifest'] : null;
      final e = m is Map ? m['encryption'] : null;
      return switch (e) {
        backupEncryptionEnvelope => _BackupKind.encrypted,
        backupEncryptionNone => _BackupKind.plain,
        _ => _BackupKind.unknown,
      };
    } catch (_) {
      return _BackupKind.unknown;
    }
  }

  /// A listed backup's kind; a file that cannot be read is unknown (U060).
  Future<_BackupKind> _kindOfFile(DataFiles files, SavedFile f) async {
    final id = '${f.id}|${f.modified.toIso8601String()}|${f.bytes}';
    final kept = _kindCache[id];
    if (kept != null) return kept;
    final _BackupKind kind;
    try {
      kind = _kindOf(await files.read(f));
    } catch (_) {
      return _BackupKind.unknown;
    }
    if (kind != _BackupKind.unknown) _kindCache[id] = kind;
    return kind;
  }

  String _kindWords(S s, _BackupKind? k) => switch (k) {
    _BackupKind.encrypted => s.backupKindEncrypted,
    _BackupKind.plain => s.backupKindPlain,
    _BackupKind.unknown || null => s.backupKindUnknown,
  };

  /// Copies [file] out where the person chooses (M002); cancelled, nothing
  /// changes.
  Future<void> _copyOut(S s, Future<Copyable> Function() file) async {
    final copy = saveCopyFor(_s);
    if (copy == null) return;
    try {
      final f = await file();
      final ok = await copy.save(
        fileName: f.name,
        text: f.text,
        mimeType: f.mime,
        title: s.saveCopy,
      );
      if (ok && mounted) {
        setState(() {
          _message = s.copySaved(f.name);
          _messageIsError = false;
          // The offer under the line stays only for the file it is about.
          if (_copyable?.name != f.name) _copyable = null;
          _answers++;
          _afterDialog = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _message = switch (e) {
            _CopyRefused(kind: _BackupKind.plain) => s.copyRefusedNotEncrypted,
            _CopyRefused() => s.copyRefusedKindUnknown,
            _ => s.dataFileFailed(errorCode(e) ?? e.runtimeType.toString()),
          };
          _messageIsError = true;
          _answers++;
          _afterDialog = false;
        });
      }
    }
  }

  Future<String> _check(SavedFile f, S s) async {
    final staged = stageRestore(await _files!.read(f));
    final m = staged.manifest;
    return staged.encrypted
        ? s.backupCheckedEncrypted(m.recordCount, fmtWhen(m.createdAt))
        : s.backupChecked(m.recordCount, m.profileCount, fmtWhen(m.createdAt));
  }

  /// Asks for the passphrase (or recovery key) an encrypted backup was made
  /// with. Null when cancelled.
  Future<(String, KeyKind)?> _askBackupKey(S s) =>
      showDialog<(String, KeyKind)>(
        context: context,
        builder: (c) {
          final field = TextEditingController();
          var recovery = false;
          return StatefulBuilder(
            builder: (c, setDialog) => AlertDialog(
              scrollable: true,
              title: Text(s.openBackupTitle),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.openBackupExplain),
                  const SizedBox(height: 12),
                  WholeLabelField(
                    label: recovery ? s.recoveryKeyLabel : s.passphrase,
                    knownWidth: dialogContentWidth(c),
                    field: (labelText) => TextField(
                      key: const ValueKey('backup-secret'),
                      controller: field,
                      obscureText: !recovery,
                      enableSuggestions: false,
                      autocorrect: false,
                      decoration: InputDecoration(
                        labelText: labelText,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                  CheckboxListTile(
                    key: const ValueKey('backup-use-recovery'),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: recovery,
                    onChanged: (v) => setDialog(() => recovery = v ?? false),
                    title: Text(s.useRecoveryKeyInstead),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(c).pop(),
                  child: Text(s.cancel),
                ),
                FilledButton(
                  key: const ValueKey('confirm-open-backup'),
                  onPressed: () => Navigator.of(c).pop((
                    field.text,
                    recovery ? KeyKind.recovery : KeyKind.passphrase,
                  )),
                  child: Text(s.restoreBackup),
                ),
              ],
            ),
          );
        },
      );

  Future<void> _restore(SavedFile f, S s) async {
    // The last answer goes before the dialog (U056 review), as for a
    // chosen file and the import: "Restore this backup?" hides the page
    // from screen readers, and a line still there when it closes
    // (cancelled, or the answer still being read) is a new node read out
    // again.
    _say(null);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: Text(s.restoreTitle),
        content: Text(s.restoreExplain),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: Text(s.cancel),
          ),
          FilledButton(
            key: const ValueKey('confirm-restore'),
            onPressed: () => Navigator.of(c).pop(true),
            child: Text(s.restoreBackup),
          ),
        ],
      ),
    );
    if (ok != true) return;
    // Read once: the checks, the key prompt and the restore all use the
    // same bytes.
    final StagedRestore staged;
    try {
      staged = stageRestore(await _files!.read(f));
    } catch (e, st) {
      if (mounted) {
        await _run((s) => Future.error(e, st), s, afterDialog: true);
      }
      return;
    }
    if (!mounted) return;
    if (staged.encrypted != _files!.holdsEncryptedVault) {
      // Refused before any key is asked for or derived (review finding).
      await _run(
        (s) async => throw const BackupError(
          'BACKUP_KIND_MISMATCH',
          'Not the same kind of vault',
        ),
        s,
        afterDialog: true,
      );
      return;
    }
    (String, KeyKind)? key;
    if (staged.needsKey) {
      // Nothing is shown behind the key's dialog either.
      _say(null);
      key = await _askBackupKey(s);
      if (key == null || !mounted) return;
    }
    await _run(
      (s) async {
        var st = staged;
        if (key != null) {
          st = await unlockStagedRestore(
            st,
            key.$1,
            kind: key.$2,
            derive: _s.deriveKey,
          );
        }
        final out = await _files!.restore(
          st,
          now: DateTime.now().toUtc(),
          // From the moment the vault file starts to change, this session's
          // memory no longer matches it: no more writes, even if the switch
          // fails half-way (review finding).
          beforeSwitch: _lockAfterRestore,
        );
        await _lockAfterRestore();
        return st.encrypted
            ? s.restoredEncrypted(out.records, out.keptPrevious)
            : s.restored(out.records, out.keptPrevious);
      },
      s,
      afterDialog: true,
    );
  }

  /// Export from an encrypted vault (G-34, D-044): the plaintext file is
  /// written only after the warning is confirmed, and only where the person
  /// chooses in the system's save dialog; never into a folder of the app's
  /// choosing, never silently.
  Future<void> _exportEncrypted(S s) async {
    // The last answer goes before the warning's dialog (U056 review).
    _say(null);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) {
        var understood = false;
        return StatefulBuilder(
          builder: (c, setDialog) => AlertDialog(
            key: const ValueKey('export-warning'),
            scrollable: true,
            title: Text(s.exportWarningTitle),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.exportWarning,
                  key: const ValueKey('export-warning-text'),
                  style: Theme.of(c).textTheme.bodyLarge
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Text(s.exportWhere),
                CheckboxListTile(
                  key: const ValueKey('export-understand'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: understood,
                  onChanged: (v) => setDialog(() => understood = v ?? false),
                  title: Text(s.exportUnderstand),
                ),
              ],
            ),
            actions: [
              TextButton(
                key: const ValueKey('cancel-export'),
                onPressed: () => Navigator.of(c).pop(false),
                child: Text(s.cancel),
              ),
              FilledButton(
                key: const ValueKey('confirm-export'),
                onPressed: understood ? () => Navigator.of(c).pop(true) : null,
                child: Text(s.exportChooseWhere),
              ),
            ],
          ),
        );
      },
    );
    if (ok != true) {
      _say(s.exportCancelled, afterDialog: true);
      return;
    }
    final copy = _s.saveCopy ?? const SystemSaveCopy();
    await _run(
      (s) async {
        final now = DateTime.now().toUtc();
        final records = await _s.heartbeat.repository.records(_s.self.id);
        final json = exportRecordsJson(
          profile: _s.self,
          records: records,
          exportedAt: now,
          appVersion: _s.config.version,
        );
        final name = exportFileName(now);
        final saved = await copy.save(
          fileName: name,
          text: json,
          mimeType: 'application/json',
          title: s.exportChooseWhere,
        );
        if (!saved) return s.exportCancelled;
        final n = records.where((r) => r.profileId == _s.self.id).length;
        return s.exportedUnencrypted(n, name);
      },
      s,
      afterDialog: true,
    );
  }

  /// The browser (G-29): a backup file the person chooses goes through the
  /// same gate as a saved one: manifest and checksum, schema compatibility,
  /// the backup's own key when encrypted, a preview, an explicit
  /// confirmation, then the adapter's staged write. Nothing changes before
  /// the confirmation or on any failure.
  Future<void> _restoreChosen(S s) async {
    final files = _files!;
    final picker = _s.backupPicker ?? const SystemBackupFilePicker();
    _working(s.busyReading);
    final PickedBackup? picked;
    StagedRestore staged;
    try {
      picked = await picker.pick(
        title: s.chooseBackupTitle,
        // Checked from the file's size before it is read (R018).
        limit: files.keepsInBrowserStorage
            ? BackupSizeLimit.browserStorage
            : BackupSizeLimit.anyBackup,
      );
      if (picked == null) {
        _say(s.noFileChosen);
        return;
      }
      _working(s.busyChecking);
      staged = stageRestore(picked.text);
      if (staged.encrypted && !files.opensEncryptedBackups) {
        throw const BackupError('BACKUP_ENCRYPTED_BROWSER', '');
      }
      if (staged.encrypted != files.holdsEncryptedVault) {
        // Refused before any key is asked for or derived.
        throw const BackupError('BACKUP_KIND_MISMATCH', '');
      }
    } catch (e) {
      _say(_describe(e, s, chosenFile: true), error: true);
      return;
    }
    if (!mounted) return;
    if (staged.needsKey) {
      _say(null);
      final key = await _askBackupKey(s);
      if (!mounted) return;
      if (key == null) {
        _say(s.restoreCancelled, afterDialog: true);
        return;
      }
      _working(s.busyChecking);
      try {
        staged = await unlockStagedRestore(
          staged,
          key.$1,
          kind: key.$2,
          derive: _s.deriveKey,
        );
      } catch (e) {
        _say(_describe(e, s, chosenFile: true), error: true, afterDialog: true);
        return;
      }
    }
    if (!mounted) return;
    _say(null);
    final st = staged;
    final m = st.manifest;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        key: const ValueKey('restore-preview'),
        scrollable: true,
        title: Text(s.restoreTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              s.restorePreview(
                picked!.name,
                st.state!.records.length,
                st.state!.profiles.length,
                fmtWhen(m.createdAt),
                m.sourceAppVersion,
              ),
              key: const ValueKey('restore-preview-text'),
            ),
            const SizedBox(height: 8),
            Text(s.restoreKeepsCurrent),
            if (files.sessionOnly) ...[
              const SizedBox(height: 8),
              Text(
                s.sessionRestoreNotice,
                key: const ValueKey('restore-preview-session'),
                style: Theme.of(c).textTheme.bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            key: const ValueKey('cancel-restore-file'),
            onPressed: () => Navigator.of(c).pop(false),
            child: Text(s.cancel),
          ),
          FilledButton(
            key: const ValueKey('confirm-restore-file'),
            onPressed: () => Navigator.of(c).pop(true),
            child: Text(s.restoreBackup),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (ok != true) {
      _say(s.restoreCancelled, afterDialog: true);
      return;
    }
    final messenger = ScaffoldMessenger.maybeOf(context);
    await _run(
      (s) async {
        final out = await files.restore(
          st,
          now: DateTime.now().toUtc(),
          beforeSwitch: _lockAfterRestore,
        );
        await _lockAfterRestore();
        if (files.sessionOnly) {
          // This tab's memory now holds the backup: the session reopens on
          // it at once (a reload would lose it).
          final msg = s.restoredInSession(out.records);
          await _s.reopenAfterRestore?.call();
          messenger?.showSnackBar(
            SnackBar(
              key: const ValueKey('restored-in-session'),
              content: Text(msg),
              duration: const Duration(seconds: 30),
              showCloseIcon: true,
            ),
          );
          return msg;
        }
        if (st.encrypted) {
          return s.restoredEncrypted(out.records, out.keptPrevious);
        }
        return s.restoredInBrowser(out.records, out.keptPrevious);
      },
      s,
      busy: s.busyRestoring,
      chosenFile: true,
      afterDialog: true,
    );
  }

  /// Records of a development build into this encrypted vault (F005-S3,
  /// D-050; F005-S4, D-053): a backup or an export the person chooses goes
  /// through the same gate as a restore (manifest and checksum where
  /// present, format and record-schema compatibility, counts, every record
  /// rule), is compared with the vault (new, already here, conflicting),
  /// then a preview with the counts and the warning that the chosen file is
  /// not encrypted and is never deleted by the app, a required
  /// confirmation, then the adapter's staged write. A conflict blocks the
  /// whole import; nothing is written before the confirmation; a failure
  /// changes nothing.
  Future<void> _importDevelopment(S s) async {
    final plan = _s.planDevelopmentImport!;
    final prepare = _s.stageDevelopmentImport!;
    final files = _files!;
    final picker = _s.backupPicker ?? const SystemBackupFilePicker();
    _working(s.busyReading);
    final PickedBackup? picked;
    final StagedImport imp;
    final ImportPlan p;
    try {
      picked = await picker.pick(title: s.chooseImportTitle);
      if (picked == null) {
        _say(s.noFileChosen);
        return;
      }
      _working(s.busyCheckingFile);
      imp = stageImport(picked.text, now: DateTime.now().toUtc());
      p = await plan(imp);
    } catch (e) {
      _say(_describe(e, s, chosenFile: true, importing: true), error: true);
      return;
    }
    if (!mounted) return;
    _say(null);
    // Nothing to write: the preview says why, with one way out.
    final stop = p.blocked
        ? s.importBlocked(
            conflicts: p.conflictIds.length,
            competing: p.competingIds.length,
          )
        : p.nothingNew
        ? s.importNothingNew
        : null;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) {
        var understood = false;
        return StatefulBuilder(
          builder: (c, setDialog) => AlertDialog(
            key: const ValueKey('import-preview'),
            scrollable: true,
            title: Text(
              p.blocked ? s.importBlockedTitle : s.importTitle,
              key: const ValueKey('import-preview-title'),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.importPreview(
                    name: picked!.name,
                    export: imp.source == ImportSource.jsonExport,
                    records: imp.recordCount,
                    profiles: imp.profileCount,
                    made: imp.madeAt == null ? null : fmtWhen(imp.madeAt!),
                    version: imp.sourceAppVersion,
                  ),
                  key: const ValueKey('import-preview-text'),
                ),
                const SizedBox(height: 8),
                Text(
                  s.importCounts(
                    fresh: p.newCount,
                    present: p.alreadyPresent,
                    conflicts: p.conflictIds.length,
                    competing: p.competingIds.length,
                  ),
                  key: const ValueKey('import-counts'),
                  style: Theme.of(c).textTheme.bodyLarge,
                ),
                if (imp.skippedEntries > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    s.importSkipped(imp.skippedEntries),
                    key: const ValueKey('import-skipped'),
                  ),
                ],
                const SizedBox(height: 8),
                if (stop != null)
                  Text(
                    stop,
                    key: const ValueKey('import-stop-text'),
                    style: Theme.of(c).textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: p.blocked ? Theme.of(c).colorScheme.error : null,
                    ),
                  )
                else ...[
                  Text(
                    s.importWarning,
                    key: const ValueKey('import-warning-text'),
                    style: Theme.of(c).textTheme.bodyLarge
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Text(p.intoEmptyVault ? s.importHow : s.importHowMerge),
                  CheckboxListTile(
                    key: const ValueKey('import-understand'),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: understood,
                    onChanged: (v) => setDialog(() => understood = v ?? false),
                    title: Text(s.importUnderstand),
                  ),
                ],
              ],
            ),
            actions: [
              if (stop != null)
                FilledButton(
                  key: const ValueKey('close-import'),
                  onPressed: () => Navigator.of(c).pop(false),
                  child: Text(s.importClose),
                )
              else ...[
                TextButton(
                  key: const ValueKey('cancel-import'),
                  onPressed: () => Navigator.of(c).pop(false),
                  child: Text(s.cancel),
                ),
                FilledButton(
                  key: const ValueKey('confirm-import'),
                  onPressed: understood
                      ? () => Navigator.of(c).pop(true)
                      : null,
                  child: Text(s.importConfirm),
                ),
              ],
            ],
          ),
        );
      },
    );
    if (!mounted) return;
    if (stop != null) {
      _say(stop, error: p.blocked, afterDialog: true);
      return;
    }
    if (ok != true) {
      _say(s.importCancelled, afterDialog: true);
      return;
    }
    await _run(
      (s) async {
        final now = DateTime.now().toUtc();
        final RestoreOutcome out;
        try {
          final staged = await prepare(p, now);
          out = await files.restore(
            staged,
            now: now,
            // From the moment the vault file starts to change, this
            // session's memory no longer matches it: no more writes.
            beforeSwitch: _lockAfterRestore,
          );
        } on BackupError catch (e) {
          if (e.code == 'RESTORE_TARGET_HAS_RECORDS') {
            throw const ImportError('IMPORT_VAULT_CHANGED');
          }
          if (e.code == 'IMPORT_VAULT_CHANGED') {
            throw const ImportError('IMPORT_VAULT_CHANGED');
          }
          rethrow;
        }
        await _lockAfterRestore();
        return p.intoEmptyVault
            ? s.imported(imp.recordCount, imp.profileCount, out.keptPrevious)
            : s.importedMerged(p.newCount, p.alreadyPresent, out.keptPrevious);
      },
      s,
      busy: s.busyImporting,
      chosenFile: true,
      importing: true,
      afterDialog: true,
    );
  }

  Widget _chosenFileButton(S s) => OutlinedButton.icon(
    key: const ValueKey('restore-from-file'),
    onPressed: _busy || _restored ? null : () => _restoreChosen(s),
    icon: const Icon(Icons.upload_file_outlined),
    label: WholeWordText(s.restoreFromFile),
  );

  List<Widget> _status(S s, TextTheme text) => [
    if (_busy && _busyLabel != null) ...[
      const SizedBox(height: 8),
      Semantics(
        liveRegion: true,
        child: Row(
          key: const ValueKey('data-busy'),
          children: [
            const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 8),
            Flexible(child: Text(_busyLabel!, style: text.bodyMedium)),
          ],
        ),
      ),
    ],
    // The answer's lines (U059): built again alone when a cover clears
    // them ([_onCovered]), not with the card.
    ValueListenableBuilder<int>(
      valueListenable: _line,
      builder: (context, _, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_restored && _message == null) ...[
            const SizedBox(height: 8),
            Text(
              _files?.restoresChosenFile ?? false
                  ? s.restartToUseBrowser
                  : s.restartToUse,
              key: const ValueKey('restart-to-use'),
              style: text.bodyMedium,
            ),
          ],
          if (_message != null) ...[
            const SizedBox(height: 8),
            // Brought into view; the same words again said once more (U056).
            InViewWhenShown(
              message: _message!,
              attempt: _answers,
              sayAgain: !_afterDialog,
              child: Semantics(
                liveRegion: _answers != _quietAnswer,
                child: Text(
                  _message!,
                  key: const ValueKey('data-message'),
                  style: text.bodyMedium?.copyWith(
                    color: _messageIsError
                        ? Theme.of(context).colorScheme.error
                        : null,
                  ),
                ),
              ),
            ),
          ],
          // In the browser, once a restore ran (finished or not), a reload is the
          // only way on: offered as an action, whatever the message says (R018).
          if (_restored &&
              (_files?.restoresChosenFile ?? false) &&
              _s.reloadPage != null) ...[
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              key: const ValueKey('reload-page'),
              onPressed: _s.reloadPage,
              icon: const Icon(Icons.refresh),
              label: WholeWordText(s.reloadPage),
            ),
          ],
          if (_message != null && _copyable != null) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const ValueKey('data-save-copy'),
              onPressed: _busy ? null : () => _saveCopy(s),
              icon: const Icon(Icons.save_alt),
              label: WholeWordText(s.saveCopy),
            ),
          ],
        ],
      ),
    ),
  ];

  /// Import measurements from a file (I001): offered wherever this
  /// session can write records; they go to the same store as typed ones.
  List<Widget> _importMeasurements(S s, TextTheme text) => [
    const SizedBox(height: 12),
    WholeWordText(
      s.fileImportMeasurementsExplain,
      textKey: const ValueKey('import-measurements-explain'),
      style: text.bodyMedium,
    ),
    const SizedBox(height: 8),
    OutlinedButton.icon(
      key: const ValueKey('import-measurements'),
      onPressed: _busy || _restored || !_s.heartbeat.repository.writable
          ? null
          : _openImport,
      icon: const Icon(Icons.upload_file_outlined),
      label: WholeWordText(s.fileImportTitle),
    ),
    const SizedBox(height: 12),
  ];

  /// The warning above the list in a development build (U060): it names
  /// only the rows marked not encrypted and, apart, the rows whose kind
  /// could not be read. Null when every row is encrypted.
  String? _copyWarning(S s) {
    final kinds = [for (final b in _backups) _kinds[b.name]];
    final plain = kinds.contains(_BackupKind.plain);
    final unknown = kinds.any((k) => k == null || k == _BackupKind.unknown);
    if (!plain && !unknown) return null;
    return [
      if (plain) s.backupsPlainWarning,
      if (unknown) s.backupsUnknownWarning,
    ].join(' ');
  }

  void _openImport() {
    final go = DestinationSwitch.maybeOf(context);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MeasurementImportScreen(
          services: _s,
          onOpenTimeline: go == null ? null : () => go(DestinationId.timeline),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    // A cover clears the answer and builds its lines alone (U059).
    return ClearOnCover(onCovered: _onCovered, child: _card(s, text));
  }

  Widget _card(S s, TextTheme text) {
    // Where a saved file can be copied out (phones, M002).
    final copies = saveCopyFor(_s) != null;
    final files = _files;
    final canWrite = files != null && _s.makeBackup != null && !_restored;
    final encrypted = _s.storage.encrypted;
    return Card(
      semanticContainer: false,
      key: const ValueKey('your-data-card'),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(s.yourData, style: text.titleMedium),
            ),
            const SizedBox(height: 8),
            if (files == null) ...[
              Text(
                s.dataNotAvailable,
                key: const ValueKey('data-not-available'),
                style: text.bodyMedium,
              ),
              ..._importMeasurements(s, text),
            ] else if (files.sessionOnly) ...[
              // Web builds that save nothing (G-32): no backups or exports,
              // but a chosen backup can be restored into this tab (G-29).
              Text(
                s.dataNotAvailable,
                key: const ValueKey('data-not-available'),
                style: text.bodyMedium,
              ),
              const SizedBox(height: 8),
              Text(
                s.sessionRestoreNotice,
                key: const ValueKey('session-restore-notice'),
                style: text.bodyMedium,
              ),
              const SizedBox(height: 8),
              _chosenFileButton(s),
              ..._status(s, text),
              ..._importMeasurements(s, text),
            ] else ...[
              encrypted
                  ? StatusChip(label: s.dataEncrypted, tone: StatusTone.ok)
                  : StatusChip(label: s.dataUnencrypted, tone: StatusTone.info),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    key: const ValueKey('create-backup'),
                    onPressed: _busy || !canWrite
                        ? null
                        : () => _run(_backup, s),
                    icon: const Icon(Icons.backup_outlined),
                    label: WholeWordText(s.createBackup),
                  ),
                  if (!encrypted)
                    OutlinedButton.icon(
                      key: const ValueKey('export-json'),
                      onPressed: _busy || !canWrite
                          ? null
                          : () => _run(_export, s),
                      icon: const Icon(Icons.file_download_outlined),
                      label: WholeWordText(s.exportJson),
                    )
                  else
                    OutlinedButton.icon(
                      key: const ValueKey('export-unencrypted'),
                      onPressed: _busy || !canWrite
                          ? null
                          : () => _exportEncrypted(s),
                      icon: const Icon(Icons.warning_amber_outlined),
                      label: WholeWordText(s.exportUnencrypted),
                    ),
                ],
              ),
              ..._status(s, text),
              const SizedBox(height: 12),
              if (files.restoresChosenFile) ...[
                Text(s.browserRestoreExplain, style: text.bodyMedium),
                const SizedBox(height: 8),
                _chosenFileButton(s),
              ] else if (files.canRestore) ...[
                if (encrypted &&
                    _s.stageDevelopmentImport != null &&
                    _s.planDevelopmentImport != null &&
                    !_restored) ...[
                  Text(
                    _vaultEmpty ? s.importExplain : s.importExplainMerge,
                    key: const ValueKey('import-explain'),
                    style: text.bodyMedium,
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: const ValueKey('import-development'),
                    onPressed: _busy ? null : () => _importDevelopment(s),
                    icon: const Icon(Icons.move_down_outlined),
                    label: WholeWordText(s.importFromDevelopment),
                  ),
                  const SizedBox(height: 12),
                ],
                Semantics(
                  header: true,
                  child: Text(s.backupsTitle, style: text.titleMedium),
                ),
                if (_backups.isEmpty)
                  Text(
                    s.noBackups,
                    key: const ValueKey('no-backups'),
                    style: text.bodyMedium,
                  )
                else if (copies && !encrypted && _copyWarning(s) != null)
                  // Only about the rows marked not encrypted, or whose kind
                  // could not be read (U060).
                  Text(
                    _copyWarning(s)!,
                    key: const ValueKey('backups-copy-warning'),
                    style: text.bodyMedium,
                  ),
                if (_restored && _backups.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  // Why Check and the rest are off (U060).
                  Text(
                    s.backupsOffAfterRestore,
                    key: const ValueKey('backups-off-after-restore'),
                    style: text.bodyMedium,
                  ),
                ],
                for (final b in _backups)
                  Padding(
                    key: ValueKey('backup-${b.name}'),
                    padding: const EdgeInsets.only(top: 6),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(b.name, style: text.bodyMedium),
                        // From its manifest; plain words, no colour (U060).
                        Text(
                          _kindWords(s, _kinds[b.name]),
                          key: ValueKey('kind-${b.name}'),
                          style: text.bodyMedium,
                        ),
                        // Not after a restore: its answer, the only words on
                        // where the previous data file is, stays (U060).
                        TextButton(
                          key: ValueKey('check-${b.name}'),
                          onPressed: _busy || _restored
                              ? null
                              : () => _run((s) => _check(b, s), s),
                          child: Text(s.checkBackup),
                        ),
                        TextButton(
                          key: ValueKey('restore-${b.name}'),
                          onPressed: _busy || _restored
                              ? null
                              : () => _restore(b, s),
                          child: Text(s.restoreBackup),
                        ),
                        // Phones (M002): the app's folder is private. Not
                        // after a restore, whose answer stays (U058 review).
                        if (copies)
                          TextButton(
                            key: ValueKey('copy-${b.name}'),
                            onPressed: _busy || _restored
                                ? null
                                : () => _copyBackup(b, s),
                            child: Text(s.saveCopy),
                          ),
                      ],
                    ),
                  ),
              ],
              // After backups and restore, which keep their place (I001).
              ..._importMeasurements(s, text),
            ],
          ],
        ),
      ),
    );
  }
}

/// What a listed backup's manifest says it is (U060).
enum _BackupKind { encrypted, plain, unknown }

/// A listed backup that is not encrypted (U059 review), or whose kind could
/// not be read (U060), asked to be copied out of a build that keeps data
/// only in the encrypted vault.
class _CopyRefused implements Exception {
  const _CopyRefused(this.kind);

  final _BackupKind kind;
}
