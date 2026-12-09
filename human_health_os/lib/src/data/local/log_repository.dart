/// HealthRepository implemented on top of the vault log, parameterised by a
/// tiny byte sink so the same logic serves memory, files and browser storage.
library;

import 'dart:async';

import '../../core/ids.dart';
import '../../domain/ports/health_repository.dart';
import '../../domain/profile/profile.dart';
import '../../domain/records/health_record.dart';
import 'vault_log.dart';

/// The `encryption` value of a log header kept inside the encrypted envelope
/// (vault_envelope.dart).
const String encryptionEnvelopeV1 = 'hhos-vault-enc-v1';

/// Where the log text lives.
abstract interface class LogSink {
  /// Whole log text, or null when no vault exists yet.
  Future<String?> read();

  /// Creates the log with exactly [text] plus a final newline, replacing
  /// anything stored, in one atomic step where the medium allows it.
  Future<void> create(String text);

  /// Appends one line durably.
  Future<void> appendLine(String line);
}

/// A [LogSink] that appends several lines in one write: all of them land,
/// or none (I002: the development browser store rewrites its whole text on
/// every write, so a batch is written once; I003: every store the app
/// writes to does this, so an import is saved all or nothing).
abstract interface class BatchLogSink {
  /// Appends [lines], each with its newline, in one write. When it throws
  /// [StorageWriteRefused], nothing of [lines] was stored.
  Future<void> appendLines(List<String> lines);
}

/// A store that reports its size cheaply (bytes for a file). The encrypted
/// sink compares it before each append, so lines another writer added (a
/// second window of the app) are noticed before a sequence number is used.
abstract interface class SizedLogStore {
  /// Null when nothing is stored.
  Future<int?> size();
}

/// A store that reads its first line cheaply, without the rest of the log
/// (S006, S005 review F-2). The encrypted sink compares it before each
/// append as well as the size: a data-key rotation in another window on a
/// file system without locks (G-40) keeps the file's size, but never its
/// line 1 (fresh salts and wrapped keys).
abstract interface class FirstLineReadable {
  /// Line 1 as stored (without its newline), decoded as the log reads it;
  /// null when nothing is stored.
  Future<String?> firstLine();
}

/// A [LogSink] that can replace its first line and keep every byte after
/// it exactly as stored (also bytes that do not decode as text).
abstract interface class FirstLineReplaceable {
  /// Atomically replaces line 1 with [line].
  Future<void> replaceFirstLine(String line);
}

/// A store whose whole content can be replaced by a new text in one atomic
/// step after the staged copy, as stored, was checked (S005 data-key
/// rotation, G-33): the new text goes to a temporary file of its own, is
/// read back and handed to `verify`, and replaces the log in one rename
/// only when `verify` returned and the log still holds exactly `expected`.
/// When it throws [StorageWriteRefused] the log is unchanged and the
/// staged copy was removed (where it could be).
abstract interface class VerifiedReplaceable {
  Future<void> replaceVerified({
    required String expected,
    required String text,
    required Future<void> Function(String staged) verify,
    void Function()? onReplaced,
  });
}

/// A store that can remove temporary files earlier writes left beside it
/// (S003, I003 review F-3). Called when the log is opened; never throws.
abstract interface class StaleTempStore {
  Future<void> removeStaleTemps();
}

/// After this long a write counts as slow, and the app says it is still
/// saving (S003, S002 review R-6).
const Duration storageSlowAfter = Duration(seconds: 2);

/// After this long the app stops waiting for a write: the caller gets
/// [StorageNotResponding] (outcome unknown) and the session saves nothing
/// more (S003). Generous: a whole import into a 100 MB vault took about
/// half a second on the I003 test host.
const Duration storageGiveUpAfter = Duration(seconds: 20);

/// How long closing a session (the app lock, the app closing) waits for a
/// write in flight before it closes anyway (S003): the decrypted state and
/// the key go, the gate is already showing.
const Duration storageCloseWait = Duration(seconds: 5);

class LogRepository implements HealthRepository {
  LogRepository({
    required this.sink,
    required this.durability,
    required this.location,
    this.clock = const SystemClock(),
    IdGenerator? ids,
    this.migrations = vaultMigrations,
    this.targetVersion = vaultFormatVersion,
    this.encrypted = false,
    this.slowAfter = storageSlowAfter,
    this.giveUpAfter = storageGiveUpAfter,
    this.closeWait = storageCloseWait,
  }) : _ids = ids ?? UuidV4Generator();

  /// See [storageSlowAfter], [storageGiveUpAfter], [storageCloseWait];
  /// tests pass shorter ones.
  final Duration slowAfter;
  final Duration giveUpAfter;
  final Duration closeWait;

  /// Whether a write waits longer than usual or did not finish in time
  /// (S003); the app shows it on every page.
  final StorageWriteWatch writeWatch = StorageWriteWatch();

  /// Writes started and not yet finished or given up.
  int _waiting = 0;

  /// True once a write was given up ([giveUpAfter]): the session then
  /// refuses every later write with `STORAGE_STOPPED`.
  bool get stalled => _stalled;
  bool _stalled = false;

  final LogSink sink;
  final StorageDurability durability;
  final String location;
  final Clock clock;
  final IdGenerator _ids;

  /// The migration graph and the format this repository writes. Tests pass a
  /// synthetic graph; the app uses the production one.
  final List<VaultMigration> migrations;
  final int targetVersion;

  /// True when [sink] seals what it stores (the encrypted vault). Set by
  /// whoever wires the sink, never read from the stored header.
  final bool encrypted;

  /// Runs once, before the first record of a newer record schema is written
  /// to a store that holds records but none of that schema: an upgrade
  /// checkpoint (a backup of the store as it is), because older apps refuse
  /// a store as soon as it holds a newer record (master §35, D-018). If it
  /// throws, the write is refused (`CHECKPOINT_FAILED`) and nothing is
  /// written. Null where no checkpoint can be kept.
  Future<void> Function()? beforeSchemaUpgrade;

  /// Called after a record was written and is in memory (a screen that
  /// depends on whether the store holds records re-checks then). Never
  /// called for a refused write or an idempotent retry.
  void Function()? afterRecordAppended;
  VaultState? _state;
  bool _readOnly = false;
  String? _lockedCode;

  /// True when the stored text may end in an unfinished line (a torn last
  /// write found at open, or a write that failed in this session). The next
  /// write first ends that line, so the fragment stays a separate, skipped
  /// line and never swallows the new entry.
  bool _tailOpen = false;

  Future<void> _append(String line) async {
    if (_tailOpen) {
      await sink.appendLine('');
      _tailOpen = false;
    }
    try {
      await sink.appendLine(line);
    } on StorageWriteRefused {
      rethrow; // nothing was written, so no fragment to close
    } catch (_) {
      _tailOpen = true;
      rethrow;
    }
  }

  @override
  bool get writable => _state != null && !_readOnly && _lockedCode == null;

  /// Refuses every later write with [code] (e.g. after the vault file was
  /// replaced by a restore: this session's memory no longer matches it).
  void lock(String code) => _lockedCode = code;

  /// [lock], then waits for the writes already in flight (a save that
  /// passed its writable check before the lock) to finish: once this
  /// returns, nothing of this session writes to the store any more. Unlike
  /// [close], what is in memory stays readable (R026: the restore and
  /// import switch waits on this before the vault file is moved).
  ///
  /// A write that does not finish within [giveUpAfter] (S003) makes this
  /// throw [StorageNotResponding] instead of returning: something of this
  /// session may still reach the store, so nothing may move the file.
  ///
  /// Like the save waits, only disk work is counted (U052 review): while a
  /// key is derived ([outsideDiskBounds]) the wait is stopped, and it
  /// starts afresh after it, so a slow processor is never called a disk
  /// that stopped answering.
  Future<void> lockAndDrain(String code) async {
    _lockedCode ??= code;
    final inFlight = _recordWrites;
    if (inFlight == null) return;
    if (_stalled) throw const StorageNotResponding();
    final gaveUp = Completer<bool>();
    final bound = _DiskBound(
      done: () => gaveUp.isCompleted,
      slowAfter: giveUpAfter,
      giveUpAfter: giveUpAfter,
      onSlow: () {},
      onGiveUp: () {
        if (!gaveUp.isCompleted) gaveUp.complete(true);
      },
    );
    unawaited(
      inFlight.whenComplete(() {
        if (!gaveUp.isCompleted) gaveUp.complete(false);
      }),
    );
    _bounds.add(bound);
    if (_keyWork == 0) bound.arm();
    final timedOut = await gaveUp.future;
    bound.disarm();
    _bounds.remove(bound);
    if (timedOut) {
      _stall();
      throw const StorageNotResponding();
    }
  }

  /// True once [close] ran.
  bool get isClosed => _closed;
  bool _closed = false;

  /// Ends this session's use of the store (the app lock, G-36, D-046):
  /// every later write is refused with [code], a record write already in
  /// flight may finish first (a saved record is never cut short), then the
  /// decrypted state is dropped. Writes nothing; reads return nothing.
  ///
  /// The wait is bounded (S003): at most [closeWait], and none once a
  /// write was given up. A write still hanging then is left to finish or
  /// fail on its own; whatever it stores is a complete line or a complete
  /// rename (the log's own rules), shown at the next unlock, and nothing of
  /// it reaches the closed session's memory.
  Future<void> close([String code = 'VAULT_LOCKED']) async {
    _lockedCode ??= code;
    final inFlight = _recordWrites;
    if (inFlight != null && !_stalled) {
      try {
        await inFlight.timeout(closeWait);
      } on TimeoutException {
        // Closed anyway: the key and the decrypted state go now. Saves
        // queued behind the one that hangs will never run: said now.
        _refuseQueued();
      }
    }
    _closed = true;
    _state = null;
  }

  /// Gives up on the writes in flight (S003): later writes are refused
  /// with `STORAGE_STOPPED`, and the app says so.
  void _stall() {
    _stalled = true;
    _lockedCode ??= 'STORAGE_STOPPED';
    writeWatch.value = StorageWriteState.notResponding;
    _refuseQueued();
  }

  /// Callers of writes still queued behind another one (not started).
  final Set<void Function(String code)> _queued = {};

  /// Tells the callers of queued writes, at once, that nothing of theirs
  /// was written (S003 review): once the session stopped writing, a queued
  /// write is refused by its own first check when its turn comes, so "may
  /// or may not be saved" would be wrong for it.
  void _refuseQueued() {
    final code = _lockedCode;
    if (code == null) return;
    for (final refuse in List.of(_queued)) {
      refuse(code);
    }
  }

  /// [run], a write of the queue, as its caller sees it (S003, S002 review
  /// R-6): after [slowAfter] the watch says "slow"; after [giveUpAfter]
  /// the caller gets [StorageNotResponding] and the session stops writing
  /// ([_stall]). The write itself is not cancelled (dart:io cannot cancel
  /// a write); its late outcome only updates memory, never the caller.
  ///
  /// Only disk work is counted (U052, S003 review L-4): while a key is
  /// derived ([outsideDiskBounds]) the two waits are stopped.
  ///
  /// While [started] is false (the write waits behind another one) the
  /// caller is refused at once when the session stops writing
  /// ([_refuseQueued]).
  Future<void> _bounded(Future<void> run, bool Function() started) {
    final caller = Completer<void>();
    _waiting++;
    void refuse(String code) {
      if (caller.isCompleted || started()) return;
      caller.completeError(StorageWriteRefused(code));
    }

    _queued.add(refuse);
    late final _DiskBound bound;
    bound = _DiskBound(
      done: () => caller.isCompleted,
      slowAfter: slowAfter,
      giveUpAfter: giveUpAfter,
      onSlow: () {
        if (!caller.isCompleted && !_stalled) {
          writeWatch.value = StorageWriteState.slow;
        }
      },
      onGiveUp: () {
        bound.disarm();
        _bounds.remove(bound);
        if (caller.isCompleted) return;
        _stall();
        caller.completeError(const StorageNotResponding());
      },
    );
    _bounds.add(bound);
    if (_keyWork == 0) bound.arm();
    run
        .then<void>(
          (_) {
            if (!caller.isCompleted) caller.complete();
          },
          onError: (Object e, StackTrace st) {
            if (!caller.isCompleted) caller.completeError(e, st);
          },
        )
        .whenComplete(() {
          bound.disarm();
          _bounds.remove(bound);
          _queued.remove(refuse);
          _waiting--;
          if (_waiting == 0 && !_stalled) {
            writeWatch.value = StorageWriteState.idle;
          }
        });
    return caller.future;
  }

  /// The waits of the writes not yet finished or given up ([_bounded]).
  final Set<_DiskBound> _bounds = {};

  /// Key derivations running inside a write ([outsideDiskBounds]).
  int _keyWork = 0;

  /// Runs [work], processor work inside a write of the queue (Argon2id
  /// while the passphrase changes), outside the disk bounds (U052, S003
  /// review L-4): a slow processor is not a slow disk. While it runs, no
  /// "slow" or give-up wait counts and the watch says
  /// [StorageWriteState.preparingKey]; once it ends, each write still
  /// waiting gets its full waits again for the disk work left (the disk
  /// wait before a derivation is not added to the one after it, so a
  /// passphrase change, with disk work before and after its derivations,
  /// stops at the latest after twice [giveUpAfter] of disk work).
  Future<T> outsideDiskBounds<T>(Future<T> Function() work) async {
    if (++_keyWork == 1) {
      for (final b in _bounds) {
        b.disarm();
      }
      if (!_stalled) writeWatch.value = StorageWriteState.preparingKey;
    }
    try {
      return await work();
    } finally {
      if (--_keyWork == 0) {
        if (!_stalled) writeWatch.value = StorageWriteState.idle;
        for (final b in List.of(_bounds)) {
          b.arm();
        }
      }
    }
  }

  /// Runs [task], a change to the store outside the log itself (S001: a
  /// new passphrase slot on line 1), after the writes already in flight
  /// and before any later one, so no append lands while it rewrites the
  /// file. Refused with the lock's code once this session stopped writing
  /// ([lock], [lockAndDrain], [close]). A vault opened read-only (through
  /// a migration) still allows it: its log is not touched.
  Future<void> exclusive(Future<void> Function() task) => _serial(() async {
    final locked = _lockedCode;
    if (locked != null) throw StorageWriteRefused(locked);
    await task();
  });

  void _checkWritable() {
    final locked = _lockedCode;
    if (locked != null) throw StorageWriteRefused(locked);
    if (_readOnly) throw const StorageWriteRefused('VAULT_READ_ONLY');
  }

  VaultState get _s {
    final s = _state;
    if (s == null) throw StateError('Repository not opened');
    return s;
  }

  @override
  StorageDescription get description => StorageDescription(
    durability: durability,
    encrypted: encrypted,
    location: location,
    vaultId: _state?.header.vaultId ?? '',
  );

  @override
  Future<LoadReport> open() async {
    // Temporary files of earlier writes go first (S003, I003 review F-3):
    // none is ever read as the log or renamed over it.
    if (sink case final StaleTempStore store) await store.removeStaleTemps();
    final text = await sink.read();
    if (text == null || text.trim().isEmpty) {
      final header = VaultHeader(
        vaultId: _ids.newId(),
        createdAt: clock.nowUtc(),
        formatVersion: targetVersion,
        encryption: encrypted ? encryptionEnvelopeV1 : encryptionNoneDevOnly,
      );
      await sink.create(header.encode());
      _state = VaultState(header);
      _readOnly = false;
      _tailOpen = false;
      return const LoadReport(warnings: []);
    }
    _tailOpen = !text.endsWith('\n');
    _state = parseVaultLog(
      text,
      migrations: migrations,
      targetVersion: targetVersion,
      now: clock.nowUtc,
    );
    // A vault read through a migration is not appended to in the old format;
    // it stays read-only until an upgrade with a checkpoint exists (D-014).
    _readOnly = _s.migrations.isNotEmpty;
    return LoadReport(
      warnings: List.unmodifiable(_s.warnings),
      migrations: List.unmodifiable(_s.migrations),
      readOnly: _readOnly,
    );
  }

  @override
  Future<List<Profile>> profiles() async =>
      _closed ? const [] : _s.profiles.values.toList();

  @override
  Future<void> putProfile(Profile profile) => _serial(() async {
    _checkWritable();
    final line = encodeOp('profile.put', profile.toJson());
    await _append(line);
    _state?.apply('profile.put', profile.toJson());
  });

  /// The end of the writes in flight: check, checkpoint and append of one
  /// record (or profile) finish before the next starts, so two first measurements
  /// cannot both run the checkpoint.
  /// Null while nothing is in flight (set back to null when the last write
  /// ends): no future is created ahead of use, so
  /// a repository built in one zone (a test's fake clock) never makes a write
  /// in another wait on it.
  Future<void>? _recordWrites;

  @override
  Future<void> appendRecord(HealthRecord record) =>
      _serial(() => _appendRecord(record));

  /// Runs [write] after the writes already in flight (records and profiles
  /// alike), so [close] waits for it and a write that starts after a close
  /// began is refused with the close's code, never cut short.
  ///
  /// Once this session stopped writing ([lock], [close], a write given
  /// up) a new write is refused at once with that code, never queued
  /// behind a write that may hang (S003). Each caller waits a bounded time
  /// ([_bounded]).
  Future<void> _serial(Future<void> Function() write) {
    final locked = _lockedCode;
    if (locked != null) return Future.error(StorageWriteRefused(locked));
    final previous = _recordWrites;
    final done = Completer<void>();
    final mine = done.future;
    _recordWrites = mine;
    // With nothing in flight the write starts now, so its checks see the
    // repository as it is at the call.
    // Every write checks first that the session still writes, so one that
    // has not started when it stopped never reaches the store.
    var started = previous == null;
    final run = previous == null
        ? write()
        : previous.then((_) {
            started = true;
            return write();
          });
    return _bounded(
      run.whenComplete(() {
        if (identical(_recordWrites, mine)) _recordWrites = null;
        done.complete();
      }),
      () => started,
    );
  }

  Future<void> _appendRecord(HealthRecord record) async {
    _checkWritable();
    // Every rule is checked before the write, so the file never receives a
    // line that replay would skip.
    _s.check(record);
    final existing = _s.records[record.id];
    if (existing != null) {
      // Idempotent retry of the same write is fine; a different payload is not.
      _s.apply('record.append', record.toJson());
      return;
    }
    await _checkpointBefore(record);
    // Write first, then update memory: memory never shows unsaved data.
    await _append(encodeOp('record.append', record.toJson()));
    _state?.apply('record.append', record.toJson());
    afterRecordAppended?.call();
  }

  @override
  Future<void> appendRecords(List<HealthRecord> records) =>
      _serial(() => _appendRecords(records));

  Future<void> _appendRecords(List<HealthRecord> records) async {
    _checkWritable();
    if (records.isEmpty) return;
    final ids = <String>{};
    HealthRecord? newest;
    for (final r in records) {
      if (!ids.add(r.id) || _s.records.containsKey(r.id)) {
        throw const RecordValidationError(
          'BATCH_ID_REUSED',
          'A batch holds new records only, each id once',
        );
      }
      // Each record stands alone (no record of a batch amends another), so
      // checking them against the stored state checks the whole batch.
      _s.check(r);
      if (newest == null || r.schemaVersion > newest.schemaVersion) newest = r;
    }
    // One checkpoint for the batch, before its first line, decided by its
    // newest record schema (D-018).
    await _checkpointBefore(newest!);
    // Every store the app writes to batches (I003): the development browser
    // store, the development file, the encrypted vault and memory. The
    // line-by-line path below is left for a sink that cannot (test doubles).
    if (sink case final BatchLogSink batchSink) {
      // One write for the whole batch (I002, I003): it lands whole or not at
      // all, and memory changes only after it landed.
      final jsons = [for (final r in records) r.toJson()];
      await batchSink.appendLines([
        // Closes a line left open by an earlier failed write, as [_append].
        if (_tailOpen) '',
        for (final j in jsons) encodeOp('record.append', j),
      ]);
      _tailOpen = false;
      for (final j in jsons) {
        _state?.apply('record.append', j);
      }
      afterRecordAppended?.call();
      return;
    }
    var written = 0;
    try {
      for (final r in records) {
        final json = r.toJson();
        await _append(encodeOp('record.append', json));
        _state?.apply('record.append', json);
        written++;
      }
    } finally {
      // Once per batch, and only when a line landed.
      if (written > 0) afterRecordAppended?.call();
    }
  }

  Future<void> _checkpointBefore(HealthRecord record) async {
    final checkpoint = beforeSchemaUpgrade;
    if (checkpoint == null || _s.records.isEmpty) return;
    var stored = 0;
    for (final r in _s.records.values) {
      if (r.schemaVersion > stored) stored = r.schemaVersion;
    }
    // Only a record older apps cannot read is worth a checkpoint: a weight
    // or a lab result is still written at the schema they read (D-018), also
    // in a store whose records are older still.
    if (record.schemaVersion <= HealthRecord.defaultWriteSchema ||
        record.schemaVersion <= stored) {
      return;
    }
    try {
      await checkpoint();
    } catch (_) {
      throw const StorageWriteRefused('CHECKPOINT_FAILED');
    }
  }

  @override
  Future<List<HealthRecord>> records(
    String profileId, {
    RecordKind? kind,
  }) async => _closed
      ? const []
      : [
          for (final id in _s.order)
            if (_s.records[id]!.profileId == profileId &&
                (kind == null || _s.records[id]!.kind == kind))
              _s.records[id]!,
        ];
}

/// Memory-only sink (tests and platforms without a persistent adapter yet).
class MemoryLogSink
    implements
        LogSink,
        BatchLogSink,
        FirstLineReplaceable,
        SizedLogStore,
        FirstLineReadable,
        VerifiedReplaceable {
  /// Exposed for tests that simulate restarts or crashes.
  String? text;

  @override
  Future<String?> read() async => text;

  @override
  Future<void> create(String header) async => text = '$header\n';

  @override
  Future<void> appendLine(String line) async => text = '${text ?? ''}$line\n';

  /// One [appendLine] call for the whole batch, so a subclass that fails a
  /// write (a test's full disk) fails the batch as one write (I003).
  @override
  Future<void> appendLines(List<String> lines) async {
    if (lines.isEmpty) return;
    await appendLine(lines.join('\n'));
  }

  @override
  Future<int?> size() async => text?.length;

  @override
  Future<String?> firstLine() async {
    final t = text;
    if (t == null) return null;
    final cut = t.indexOf('\n');
    return cut < 0 ? t : t.substring(0, cut);
  }

  @override
  Future<void> replaceFirstLine(String line) async {
    final t = text ?? '';
    final cut = t.indexOf('\n');
    text = cut < 0 ? '$line\n' : '$line${t.substring(cut)}';
  }

  /// One assignment: memory has no half-written state (S005 rotation).
  @override
  Future<void> replaceVerified({
    required String expected,
    required String text,
    required Future<void> Function(String staged) verify,
    void Function()? onReplaced,
  }) async {
    if (this.text == null) throw const StorageWriteRefused('VAULT_MISSING');
    await verify(text);
    if (this.text != expected) {
      throw const StorageWriteRefused('VAULT_CHANGED');
    }
    this.text = text;
    onReplaced?.call();
  }
}

LogRepository inMemoryRepository({
  Clock clock = const SystemClock(),
  IdGenerator? ids,
}) => LogRepository(
  sink: MemoryLogSink(),
  durability: StorageDurability.memoryOnly,
  location: 'memory (not saved)',
  clock: clock,
  ids: ids,
);

/// The two waits of one write ([LogRepository._bounded]), stopped while a
/// key is derived and started afresh after it (U052).
class _DiskBound {
  _DiskBound({
    required this.done,
    required this.slowAfter,
    required this.giveUpAfter,
    required this.onSlow,
    required this.onGiveUp,
  });

  /// True once the caller has its answer: nothing left to wait for.
  final bool Function() done;
  final Duration slowAfter;
  final Duration giveUpAfter;
  final void Function() onSlow;
  final void Function() onGiveUp;
  Timer? _slow;
  Timer? _giveUp;

  void arm() {
    disarm();
    if (done()) return;
    _slow = Timer(slowAfter, onSlow);
    _giveUp = Timer(giveUpAfter, onGiveUp);
  }

  void disarm() {
    _slow?.cancel();
    _giveUp?.cancel();
    _slow = _giveUp = null;
  }
}
