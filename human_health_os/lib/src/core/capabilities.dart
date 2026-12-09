/// Runtime capability registry.
///
/// Reports what *this* runtime really offers. An integration is never shown as
/// working because another platform supports it, and nothing is claimed before
/// its adapter exists.
library;

import 'package:flutter/foundation.dart';

import '../domain/ports/health_repository.dart';
import '../domain/ports/storage_status.dart';

enum HostPlatform { android, ios, web, windows, macos, linux, other }

enum CapabilityStatus {
  /// Adapter implemented and usable on this runtime.
  available,

  /// The platform could support it, but the adapter is not built yet.
  notImplemented,

  /// The platform itself cannot provide it (e.g. HealthKit in a browser).
  unsupportedOnPlatform,

  /// Deliberately not used by this build (e.g. network for the offline core).
  notRequired,

  /// An adapter exists on this platform, but saving is off right now; the
  /// detail names the [StorageReason] the adapter reported.
  off,
}

class Capability {
  const Capability({
    required this.id,
    required this.label,
    required this.status,
    required this.detail,
  });

  final String id;
  final String label;
  final CapabilityStatus status;
  final String detail;
}

HostPlatform detectHostPlatform() {
  if (kIsWeb) return HostPlatform.web;
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      return HostPlatform.android;
    case TargetPlatform.iOS:
      return HostPlatform.ios;
    case TargetPlatform.windows:
      return HostPlatform.windows;
    case TargetPlatform.macOS:
      return HostPlatform.macos;
    case TargetPlatform.linux:
      return HostPlatform.linux;
    case TargetPlatform.fuchsia:
      return HostPlatform.other;
  }
}

class CapabilityRegistry {
  const CapabilityRegistry({
    required this.platform,
    required this.capabilities,
  });

  /// Only real adapters are reported as `available`. [storage] describes the
  /// repository actually opened at startup and [reason] why it does or does
  /// not save (both null before storage exists).
  factory CapabilityRegistry.forPlatform(
    HostPlatform platform, {
    StorageDescription? storage,
    StorageReason? reason,
  }) {
    final healthPlatform = switch (platform) {
      HostPlatform.android => const Capability(
        id: 'health_platform',
        label: 'Health Connect',
        status: CapabilityStatus.notImplemented,
        detail: 'Android connection planned for a later version.',
      ),
      HostPlatform.ios => const Capability(
        id: 'health_platform',
        label: 'Apple Health (HealthKit)',
        status: CapabilityStatus.notImplemented,
        detail: 'iOS connection planned for a later version.',
      ),
      _ => const Capability(
        id: 'health_platform',
        label: 'Health platform',
        status: CapabilityStatus.unsupportedOnPlatform,
        detail: 'No HealthKit or Health Connect on this platform. Typing entries works now; importing from other health apps is not built.',
      ),
    };
    final keyStore = switch (platform) {
      HostPlatform.web => const Capability(
        id: 'key_store',
        label: 'Key protection',
        status: CapabilityStatus.notImplemented,
        detail: 'Browser: no system key store, and encrypted browser storage is not built yet.',
      ),
      _ => const Capability(
        id: 'key_store',
        label: 'Key protection',
        status: CapabilityStatus.notImplemented,
        detail: 'Your passphrase protects the encrypted vault (staging, production and portable builds). The system key store is not used yet.',
      ),
    };
    final storageCap = _storageCapability(platform, storage, reason);
    return CapabilityRegistry(
      platform: platform,
      capabilities: [
        storageCap,
        keyStore,
        healthPlatform,
        const Capability(
          id: 'network',
          label: 'Network',
          status: CapabilityStatus.notRequired,
          detail: 'Not required. This build makes no network calls.',
        ),
      ],
    );
  }

  final HostPlatform platform;
  final List<Capability> capabilities;
}

Capability _storageCapability(
  HostPlatform platform,
  StorageDescription? storage,
  StorageReason? reason,
) {
  Capability cap(CapabilityStatus status, String detail) => Capability(
    id: 'local_storage',
    label: 'Local health records',
    status: status,
    detail: detail,
  );
  final mobile = switch (platform) {
    HostPlatform.android || HostPlatform.ios || HostPlatform.other => true,
    _ => false,
  };
  final saving =
      storage != null &&
      storage.durability != StorageDurability.memoryOnly &&
      (reason == null || reason == StorageReason.saving);
  if (saving) {
    if (storage.encrypted) {
      return cap(
        CapabilityStatus.available,
        'Saved in an encrypted vault on this device (Argon2id + ChaCha20-Poly1305). It opens only with your passphrase or recovery key.',
      );
    }
    return storage.durability == StorageDurability.localFile
        ? cap(
            CapabilityStatus.available,
            'Saved in a file on this device. Not encrypted (development build only).',
          )
        : cap(
            CapabilityStatus.available,
            'Saved in this browser. The browser may clear it; not encrypted yet (development build).',
          );
  }
  return switch (reason) {
    StorageReason.profilePolicy => cap(
      CapabilityStatus.off,
      'Not saved in this browser build: health data are never stored unencrypted, and encrypted browser storage is not built yet.',
    ),
    StorageReason.sessionOnly => cap(
      CapabilityStatus.off,
      'Not saved in this session: you chose not to save anything. The encrypted vault, if any, is untouched.',
    ),
    StorageReason.dataDirInvalid => cap(
      CapabilityStatus.off,
      'Not saved: the data folder setting is not an absolute path.',
    ),
    StorageReason.browserBlocked => cap(
      CapabilityStatus.off,
      'Not saved: this browser blocks local storage.',
    ),
    StorageReason.vaultUnreadable => cap(
      CapabilityStatus.off,
      'Not saved: the saved data could not be opened and was left untouched.',
    ),
    StorageReason.vaultReadOnly => cap(
      CapabilityStatus.off,
      'Saved data is shown read-only: its format needs an upgrade, which comes with backups in a later version.',
    ),
    StorageReason.platformNotBuilt => cap(
      CapabilityStatus.notImplemented,
      'Not saved on this platform yet: entries last only until Human OS closes.',
    ),
    StorageReason.saving || null =>
      mobile
          ? cap(
              CapabilityStatus.notImplemented,
              'Not saved on this platform yet: entries last only until Human OS closes.',
            )
          : cap(
              CapabilityStatus.off,
              'Not saved right now: entries last only until Human OS closes.',
            ),
  };
}
