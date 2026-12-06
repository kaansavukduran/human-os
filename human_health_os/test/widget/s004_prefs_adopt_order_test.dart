// S004@v0.32: adopting a vault's preferences and saving them never overlap
// (W001 review F-6). A save that starts while the file is read would, on
// Windows, rename over a file the read still holds open and fail, so the
// Settings page said "may not be saved" right after unlock. The fake file
// below refuses a write while a read holds it, as Windows does. Data is
// SYNTHETIC.
import 'dart:async' show Completer;

import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/data/local/sealed_preferences.dart';
import 'package:human_health_os/src/data/local/vault_envelope.dart'
    show EncryptedLogSink;
import 'package:human_health_os/src/data/crypto/recovery_key.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';

import '../data/encrypted_vault_test.dart' show vaultOn;

/// One preferences file whose reads and writes can be held open; a write
/// while a read is open fails (Windows sharing), and the reverse is
/// recorded.
class HeldFile {
  String? stored;
  var readsOpen = 0;
  var writesOpen = 0;
  var overlapped = false;
  final events = <String>[];
  Completer<void>? holdRead;
  Completer<void>? holdWrite;

  SealedAppearanceStore storeFor(EncryptedLogSink sink) =>
      SealedAppearanceStore(sink: sink, read: _read, write: _write);

  Future<String?> _read() async {
    if (writesOpen > 0) overlapped = true;
    readsOpen++;
    events.add('read start');
    final then = stored;
    try {
      await holdRead?.future;
      return then;
    } finally {
      readsOpen--;
      events.add('read end');
    }
  }

  Future<void> _write(String text) async {
    if (readsOpen > 0) {
      overlapped = true;
      throw StateError('the file is in use by a read (sharing violation)');
    }
    writesOpen++;
    events.add('write start');
    try {
      await holdWrite?.future;
      stored = text;
    } finally {
      writesOpen--;
      events.add('write end');
    }
  }
}

Future<EncryptedLogSink> newSink() async =>
    (await vaultOn(MemoryLogSink()).create(
      passphrase: 'Mavi-Kedi 7 Ağaç Lamba!',
      recoveryKey: newRecoveryKey(),
    )).sink;

/// Lets every queued microtask and zero-delay timer run.
Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  test('a change made while the file is read is written only after the read '
      'ends, and the last change wins', () async {
    final sink = await newSink();
    final file = HeldFile()
      ..stored = sink.sealPreferences('{"language":"en","theme":"light"}')
      ..holdRead = Completer<void>();
    final c = AppearanceController(MemoryAppearanceStore());
    final adopting = c.adopt(file.storeFor(sink));
    await settle();
    expect(file.readsOpen, 1);

    final first = c.update(const AppearanceSettings(theme: ThemeChoice.system));
    final second = c.update(
      const AppearanceSettings(
        theme: ThemeChoice.system,
        language: LanguageChoice.tr,
      ),
    );
    await settle();
    // Nothing is written while the read holds the file.
    expect(file.events, ['read start']);

    file.holdRead!.complete();
    await Future.wait([adopting, first, second]);
    await c.pendingSaves;

    expect(file.overlapped, isFalse);
    expect(file.events.take(2), ['read start', 'read end']);
    expect(c.saveFailed, isFalse);
    expect(c.value.language, LanguageChoice.tr);
    expect(c.value.theme, ThemeChoice.system);
    final kept = sink.openPreferences(file.stored!)!;
    expect(kept, contains('"tr"'));
    expect(kept, contains('"system"'));
  });

  test('a read waits for a save still going to the same file '
      '(a store adopted again after the app lock)', () async {
    final sink = await newSink();
    final file = HeldFile()..stored = sink.sealPreferences('{"language":"en"}');
    final c = AppearanceController(file.storeFor(sink));
    file.holdWrite = Completer<void>();
    final saving = c.update(
      const AppearanceSettings(language: LanguageChoice.tr),
    );
    await settle();
    expect(file.writesOpen, 1);

    final adopting = c.adopt(file.storeFor(sink));
    await settle();
    // The read does not open the file while the save may still rename it.
    expect(file.events, ['write start']);

    file.holdWrite!.complete();
    await Future.wait([saving, adopting]);
    await c.pendingSaves;
    expect(file.overlapped, isFalse);
    expect(file.events.take(3), ['write start', 'write end', 'read start']);
    // The read saw the new file, not the one from before the save.
    expect(c.value.language, LanguageChoice.tr);
    expect(c.saveFailed, isFalse);
  });

  test('a save to the closed vault still fails honestly (VAULT_LOCKED), and '
      'the read waits for it', () async {
    final oldSink = await newSink();
    final oldFile = HeldFile()..holdWrite = Completer<void>();
    final c = AppearanceController(oldFile.storeFor(oldSink));
    final a = c.update(const AppearanceSettings(theme: ThemeChoice.light));
    final b = c.update(const AppearanceSettings(theme: ThemeChoice.system));
    await settle();
    // The app lock: later changes stay for this session; the vault closes
    // while the second save still waits in the queue.
    c.detachStore();
    oldSink.close();

    final newSinkOpen = await newSink();
    final newFile = HeldFile()
      ..stored = newSinkOpen.sealPreferences('{"language":"tr"}');
    final adopting = c.adopt(newFile.storeFor(newSinkOpen));
    await settle();
    expect(newFile.events, isEmpty);

    oldFile.holdWrite!.complete();
    await Future.wait([a, b, adopting]);
    await c.pendingSaves;
    // The second save met the closed sink: it is said, not hidden.
    expect(c.saveFailed, isTrue);
    expect(newFile.events, ['read start', 'read end']);
    expect(c.value.language, LanguageChoice.tr);

    // The next change goes to the adopted vault and clears the flag.
    await c.update(c.value.copyWith(theme: ThemeChoice.light));
    expect(c.saveFailed, isFalse);
    expect(newSinkOpen.openPreferences(newFile.stored!), contains('"light"'));
    expect(newFile.overlapped, isFalse);
  });

  test('a stale adopt whose read waited behind a hung save writes nothing '
      'into the next vault', () async {
    // A save to an earlier vault hangs past the app lock's wait.
    final oldSink = await newSink();
    final oldFile = HeldFile()..holdWrite = Completer<void>();
    final c = AppearanceController(oldFile.storeFor(oldSink));
    final hung = c.update(const AppearanceSettings(theme: ThemeChoice.light));
    await settle();
    expect(oldFile.writesOpen, 1);

    // Adopt #1: vault 1 has no preferences yet; its read waits behind the
    // hung save.
    final sink1 = await newSink();
    final file1 = HeldFile();
    final adopting1 = c.adopt(file1.storeFor(sink1));
    await settle();
    expect(file1.events, isEmpty);

    // The app lock: detach, the wait times out, vault 1 closes.
    c.detachStore();
    sink1.close();

    // Adopt #2: vault 2 holds "tr".
    final sink2 = await newSink();
    final file2 = HeldFile()
      ..stored = sink2.sealPreferences('{"language":"tr"}');
    final adopting2 = c.adopt(file2.storeFor(sink2));
    await settle();

    oldFile.holdWrite!.complete();
    await Future.wait([hung, adopting1, adopting2]);
    await c.pendingSaves;

    // Read #1 was stale: it saved nothing into vault 2's file.
    expect(sink2.openPreferences(file2.stored!), contains('"tr"'));
    expect(file2.events.where((e) => e == 'write start'), isEmpty);
    expect(file1.events.where((e) => e == 'write start'), isEmpty);
    expect(c.value.language, LanguageChoice.tr);
    expect(file2.overlapped, isFalse);
  });
}
