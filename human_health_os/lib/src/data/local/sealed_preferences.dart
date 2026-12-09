/// Display preferences kept by builds with an encrypted vault (U018, G-62):
/// written only after the vault is open, sealed under the vault's key, so
/// nothing is written before the vault exists and nothing readable lands on
/// disk. Preferences hold no health data; they are sealed all the same,
/// because a language or font choice is still about the person.
library;

import 'dart:convert';

import '../../domain/settings/appearance.dart';
import 'vault_envelope.dart' show EncryptedLogSink;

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
  /// file (S006); run once, before the first read or write of this store.
  /// None in memory.
  final Future<void> Function()? removeTemps;

  bool _tidied = false;

  /// Removes leftovers of earlier writes, once per store (one store per
  /// opened vault, so once per unlock, under the vault's lock): before the
  /// first read, which is the adoption right after the vault opens. Never
  /// throws.
  Future<void> _tidy() async {
    if (_tidied) return;
    _tidied = true;
    try {
      await removeTemps?.call();
    } catch (_) {
      // Left: never read; removed at a later open.
    }
  }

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
    final run = _queue.then((_) async {
      await _tidy();
      return op();
    });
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
  Future<void> sealAgainAround(Future<void> Function() change) =>
      _serial(() async {
        final kept = await _openStored();
        await change();
        if (kept == null) return;
        try {
          await write(sink.sealPreferences(kept));
        } catch (_) {
          // The vault is rotated; preferences fall back to the defaults.
        }
      });

  /// Sealed in the queue, under the key in use when the save runs (S006).
  @override
  Future<void> save(AppearanceSettings settings) =>
      _serial(() => write(sink.sealPreferences(jsonEncode(settings.toJson()))));
}

enum SealedPreferencesState { unknown, none, readable, unusable }
