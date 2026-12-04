/// Browser storage adapter (SDK-only `dart:js_interop`, no extra package).
/// Browser storage can be evicted and is not an OS keychain; the UI says so.
library;

import 'dart:js_interop';

import '../../config/app_config.dart';
import '../../domain/ports/health_repository.dart';
import '../backup/data_files_web.dart';
import 'log_repository.dart';
import 'slot_log_sink.dart';
import 'storage_status.dart';

export 'storage_status.dart';

@JS('localStorage')
external BrowserStorage? get _localStorage;

typedef _Storage = BrowserStorage;

const String browserVaultKey = 'hhos.vault.v1';

/// [env] and [executablePath] exist for the native adapter's signature;
/// a browser has neither.
Future<StorageChoice> createPlatformRepository(
  AppConfig config, {
  Map<String, String>? env,
  String? executablePath,
}) async {
  final gated = profileGate(config);
  if (gated != null) return gated;
  _Storage? storage;
  try {
    storage = _localStorage;
    storage?.getItem('hhos.probe'.toJS);
  } catch (_) {
    storage = null;
  }
  if (storage == null) {
    return StorageChoice(
      inMemoryRepository(),
      reason: StorageReason.browserBlocked,
    );
  }
  return StorageChoice(
    LogRepository(
      // One write per batch (I002), one per line otherwise.
      sink: SlotLogSink(BrowserTextSlots(storage), browserVaultKey),
      durability: StorageDurability.browserStorage,
      location: 'browser storage ($browserVaultKey)',
    ),
    files: BrowserDataFiles(storage, browserVaultKey),
  );
}

/// The browser has no app folder; nothing to ask (M001).
Future<void> loadMobileAppDataDir() async {}
