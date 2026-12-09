/// Display preferences kept by builds with an encrypted vault (U018, G-62):
/// written only after the vault is open, sealed under the vault's key, so
/// nothing is written before the vault exists and nothing readable lands on
/// disk. Preferences hold no health data; they are sealed all the same,
/// because a language or font choice is still about the person.
library;

import 'dart:async';
import 'dart:convert';

import '../../domain/settings/appearance.dart';
import 'vault_envelope.dart' show EncryptedLogSink, KeyRotationRefused;

class SealedAppearanceStore implements AppearanceStore {
  SealedAppearanceStore({
    required this.sink,
    required this.read,
    required this.write,
    this.removeTemps,
  });

  final EncryptedLogSink sink;

  /// The stored text, or null when there is none.
  final Future<String?> Function() read;

  /// Replaces the stored text (atomically where the medium allows).
  final Future<void> Function(String text) write;

  /// Removes the temporary files earlier writes left beside the stored
  /// file (S006), except the ones this store's own writes have in flight;
  /// run once per store ([tidy]). None in memory.
  final Future<void> Function()? removeTemps;

  Future<void>? _tidying;

  /// Removes leftovers of earlier writes, once per store (one store per
  /// opened vault, so once per unlock, under the vault's lock). The vault
  /// starts it while it opens ([EncryptedVault]); a store used without
  /// that starts it with its first read or write. It runs beside the
  /// store's reads and writes, never in front of them (S007, S006 review
  /// F-4: the folder is listed off the UI isolate, and nothing waits for
  /// the listing), and never removes a temporary file of a write of this
  /// store still in flight. The returned future never fails.
  Future<void> tidy() => _tidying ??= () async {
    try {
      await removeTemps?.call();
    } catch (_) {
      // Left: never read; removed at a later open.
    }
  }();

  /// What [load] found: none stored, readable, or present but not usable
  /// (another vault's, damaged); an unusable file is left as it is.
  SealedPreferencesState state = SealedPreferencesState.unknown;

  /// Every read and write of this store runs one after another (S006, S005
  /// review F-3): a save started while a data-key rotation seals the
  /// preferences again waits until the rotation has ended, and then seals
  /// under the key in use at that time. So no choice is overwritten by the
  /// copy the rotation kept, and none is sealed under the old key.
  Future<void> _queue = Future<void>.value();

  /// Runs [op] after every read and write of this store started before it,
  /// and before any started after it.
  Future<T> _serial<T>(Future<T> Function() op) {
    tidy().ignore();
    final run = _queue.then((_) => op());
    _queue = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  @override
  bool get persistent => true;

  @override
  Future<AppearanceSettings> load() => _serial(_load);

  Future<AppearanceSettings> _load() async {
    final String? text;
    try {
      text = await read();
    } catch (_) {
      state = SealedPreferencesState.unusable;
      return const AppearanceSettings();
    }
    if (text == null || text.isEmpty) {
      state = SealedPreferencesState.none;
      return const AppearanceSettings();
    }
    final json = sink.openPreferences(text);
    if (json == null) {
      state = SealedPreferencesState.unusable;
      return const AppearanceSettings();
    }
    try {
      final s = AppearanceSettings.fromJson(jsonDecode(json));
      state = SealedPreferencesState.readable;
      return s;
    } catch (_) {
      state = SealedPreferencesState.unusable;
      return const AppearanceSettings();
    }
  }

  /// The stored preferences opened with the vault's key now, or null when
  /// none are stored or they cannot be read. Never throws.
  Future<String?> _openStored() async {
    try {
      final text = await read();
      if (text == null || text.isEmpty) return null;
      return sink.openPreferences(text);
    } catch (_) {
      return null;
    }
  }

  /// Runs [change], a data-key rotation of the vault, with the stored
  /// preferences opened before it and sealed again under the vault's key
  /// after it (S005), all in this store's queue (S006): no save runs in
  /// between. A failure of the second sealing is not passed on (the vault
  /// is rotated; the preferences then read as unusable and fall back to the
  /// defaults); a failure of [change] is, and nothing is sealed again.
  ///
  /// [wait] (S007, S006 review F-2): the longest time to wait for the reads
  /// and writes of this store started before. A preference write that
  /// hangs on the disk would otherwise hold the rotation, inside the
  /// vault's write queue, until the session stops saving; past [wait] the
  /// rotation is refused with [KeyRotationRefused]
  /// `PREFERENCES_NOT_RESPONDING` before [change] runs, so nothing is
  /// written, and it never runs later.
  Future<void> sealAgainAround(
    Future<void> Function() change, {
    Duration? wait,
  }) {
    final before = _queue;
    var gaveUp = false;
    final run = _serial(() async {
      if (gaveUp) return;
      final kept = await _openStored();
      await change();
      if (kept == null) return;
      try {
        await write(sink.sealPreferences(kept));
      } catch (_) {
        // The vault is rotated; preferences fall back to the defaults.
      }
    });
    if (wait == null) return run;
    return before
        .timeout(wait)
        .then(
          (_) => run,
          onError: (Object e) {
            if (e is! TimeoutException) return run;
            gaveUp = true;
            // The queued step does nothing when its turn comes.
            run.ignore();
            throw const KeyRotationRefused('PREFERENCES_NOT_RESPONDING');
          },
        );
  }

  /// Sealed in the queue, under the key in use when the save runs (S006).
  @override
  Future<void> save(AppearanceSettings settings) =>
      _serial(() => write(sink.sealPreferences(jsonEncode(settings.toJson()))));
}

enum SealedPreferencesState { unknown, none, readable, unusable }
