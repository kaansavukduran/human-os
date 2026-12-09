// S006: follow-ups of the S005 data-key rotation (S005 review F-2, F-3, M8).
// A session never seals a line under a key the stored file no longer uses,
// even after another window's rotation kept the file's size; a preference
// save racing a rotation is neither lost nor refused; every preferences
// write has its own temporary file, and leftovers go when the vault opens;
// every temporary key copy a rotation makes is zeroed. Synthetic data only;
// cheap Argon2id parameters.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/app/appearance_scope.dart';
import 'package:human_health_os/src/application/heartbeat_service.dart';
import 'package:human_health_os/src/data/crypto/recovery_key.dart';
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/data/local/sealed_preferences.dart';
import 'package:human_health_os/src/data/local/storage_io.dart';
import 'package:human_health_os/src/data/local/vault_envelope.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';
import 'package:human_health_os/src/domain/settings/appearance.dart';

import 'encrypted_vault_test.dart' show cheap, pass;
import 's001_change_passphrase_test.dart'
    show tempsOf, vaultOn, vaultWithRecord;

final newKey = newRecoveryKey();

/// A second window of the app on the same vault, opened without the
/// single-instance lock (a file system without locks, G-40).
Future<EncryptedLogSink> secondWindow(LogSink raw) => EncryptedLogSink.unlock(
  raw,
  pass,
  kind: KeyKind.passphrase,
  derive: deriveInline,
);

Matcher refused(String code) =>
    throwsA(isA<StorageWriteRefused>().having((e) => e.code, 'code', code));

/// An encrypted vault on real files whose display preferences sit beside
/// it, as the app stores them.
EncryptedVault fileVault(File file) => EncryptedVault(
  raw: FileLogSink(file),
  location: file.path,
  durability: StorageDurability.localFile,
  newKdf: cheap,
  preferencesFor: (sink) => sealedPreferencesBeside(file, sink),
);

void main() {
  group('S006 F-2: a rotation elsewhere that keeps the file size', () {
    for (final onFiles in [true, false]) {
      test('${onFiles ? 'real files' : 'memory'}: another window rotates the '
          'key (same size); the next save of the first session is refused '
          'with VAULT_CHANGED, nothing sealed under the stale key', () async {
        final LogSink raw;
        File? file;
        if (onFiles) {
          final dir = await Directory.systemTemp.createTemp('s006-f2-');
          addTearDown(() => dir.delete(recursive: true));
          file = File('${dir.path}/vault.hhosvault');
          raw = FileLogSink(file);
        } else {
          raw = MemoryLogSink();
        }
        final (o, me) = await vaultWithRecord(vaultOn(raw));
        final size = await (raw as SizedLogStore).size();

        final other = await secondWindow(onFiles ? FileLogSink(file!) : raw);
        await other.rotateDataKey(
          current: pass,
          recoveryKey: newKey,
          newKdf: cheap,
        );
        final rotated = (await raw.read())!;
        expect(
          await (raw as SizedLogStore).size(),
          size,
          reason: 'the premise: a rotation keeps the size exactly',
        );

        await expectLater(
          HeartbeatService(o.repository)
              .recordWeightKg(profileId: me, input: '69,0'),
          refused('VAULT_CHANGED'),
        );
        expect(await raw.read(), rotated, reason: 'nothing appended');

        // After a restart every line opens with the key the file uses.
        final again = await vaultOn(raw).unlock(pass);
        expect(again.sink.open((await raw.read())!).unknown, 0);
        expect(await again.repository.records(me), hasLength(1));
        expect(again.report.warnings, isEmpty);
      });
    }

    test('another window changes the passphrase (line 1 changes, same size, '
        'same key): the first session reads the file again and saves; '
        'every line opens with the new passphrase', () async {
      final raw = MemoryLogSink();
      final (o, me) = await vaultWithRecord(vaultOn(raw));
      final size = raw.text!.length;
      final other = await secondWindow(raw);
      const next = 'Yeni ve uzun bir parola 42';
      await other.replacePassphrase(current: pass, next: next, newKdf: cheap);
      expect(raw.text!.length, size);

      await HeartbeatService(o.repository)
          .recordWeightKg(profileId: me, input: '69,0');
      final again = await vaultOn(raw).unlock(next);
      expect(again.sink.open(raw.text!).unknown, 0);
      expect(await again.repository.records(me), hasLength(2));
    });
  });

  group('S006 F-3: preferences and a rotation', () {
    test('a preference save started while the rotation runs is kept: it '
        'waits for the rotation and is sealed under the new key', () async {
      final raw = MemoryLogSink();
      String? prefs;
      AppearanceController? controller;
      var rotating = false;
      Future<void>? racing;
      final vault = EncryptedVault(
        raw: raw,
        location: 'test',
        durability: StorageDurability.localFile,
        newKdf: cheap,
        preferencesFor: (sink) => SealedAppearanceStore(
          sink: sink,
          read: () async {
            // The rotation reads the stored preferences first: the person
            // changes the language right then.
            if (rotating && racing == null) {
              racing = controller!.update(
                controller.value.copyWith(language: LanguageChoice.tr),
              );
            }
            return prefs;
          },
          write: (t) async => prefs = t,
        ),
      );
      final (o, _) = await vaultWithRecord(vault);
      controller = AppearanceController(MemoryAppearanceStore());
      await controller.adopt(o.preferences!);
      await controller.update(
        controller.value.copyWith(language: LanguageChoice.en),
      );
      expect(controller.saveFailed, isFalse);

      rotating = true;
      await o.rotateKey!.rotate(current: pass, recoveryKey: newKey);
      rotating = false;
      expect(racing, isNotNull, reason: 'the save raced the rotation');
      await racing;
      await controller.pendingSaves;
      expect(controller.saveFailed, isFalse);

      o.sink.close();
      final again = await vault.unlock(pass);
      final loaded = await again.preferences!.load();
      expect(again.preferences!.state, SealedPreferencesState.readable);
      expect(loaded.language, LanguageChoice.tr, reason: 'no lost choice');
    });

    test('real files: saves from two stores of the same preferences file at '
        'the same time (a rotation\'s second sealing and a save, or two '
        'windows) are never refused, and leave no temporary file', () async {
      final dir = await Directory.systemTemp.createTemp('s006-f3-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/vault.hhosvault');
      final o = await fileVault(file)
          .create(passphrase: pass, recoveryKey: newRecoveryKey());
      final a = sealedPreferencesBeside(file, o.sink);
      final b = sealedPreferencesBeside(file, o.sink);
      // Each store has read once and its leftover clean-up is done (S007:
      // the clean-up runs beside the reads; [tidy] is its end).
      await a.load();
      await b.load();
      await a.tidy();
      await b.tidy();
      final writes = [
        for (var i = 0; i < 24; i++)
          (i.isEven ? a : b).save(
            AppearanceSettings(
              language: i.isEven ? LanguageChoice.en : LanguageChoice.tr,
            ),
          ),
      ];
      final failures = <Object>[];
      for (final w in writes) {
        try {
          await w;
        } catch (e) {
          failures.add(e);
        }
      }
      expect(failures, isEmpty, reason: 'no refused rename');
      expect(tempsOf(file), isEmpty);
      await a.load();
      expect(a.state, SealedPreferencesState.readable);
      o.sink.close();
    });

    test('real files: a preference save racing a rotation is kept and '
        'readable under the new key; no temporary file is left', () async {
      final dir = await Directory.systemTemp.createTemp('s006-f3r-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/vault.hhosvault');
      final vault = fileVault(file);
      final (o, me) = await vaultWithRecord(vault);
      final c = AppearanceController(MemoryAppearanceStore());
      await c.adopt(o.preferences!);
      await c.update(c.value.copyWith(language: LanguageChoice.en));

      final rotation = o.rotateKey!.rotate(current: pass, recoveryKey: newKey);
      final save = c.update(c.value.copyWith(language: LanguageChoice.tr));
      await rotation;
      await save;
      await c.pendingSaves;
      expect(c.saveFailed, isFalse);
      expect(tempsOf(file), isEmpty);

      o.sink.close();
      final again = await vault.unlock(pass);
      expect((await again.preferences!.load()).language, LanguageChoice.tr);
      expect(await again.repository.records(me), hasLength(1));
      again.sink.close();
    });

    test('leftover temporary files of the preferences (this build\'s and the '
        'older fixed name) are removed when the vault opens; other files '
        'stay', () async {
      final dir = await Directory.systemTemp.createTemp('s006-f3t-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/vault.hhosvault');
      final vault = fileVault(file);
      final (o, _) = await vaultWithRecord(vault);
      await o.preferences!.save(
        const AppearanceSettings(language: LanguageChoice.tr),
      );
      o.sink.close();
      final leftovers = [
        File('${file.path}.prefs.0123456789abcdef.tmp'),
        File('${file.path}.prefs.tmp'),
      ];
      for (final f in leftovers) {
        f.writeAsStringSync('{"format":"sealed leftover"}');
      }
      final other = File('${dir.path}/notes.prefs.tmp')
        ..writeAsStringSync('not ours');

      final again = await vault.unlock(pass);
      // The vault starts the clean-up while it opens (S007: in the
      // background, listed off the UI isolate); [tidy] is its end.
      await again.preferences!.tidy();
      expect((await again.preferences!.load()).language, LanguageChoice.tr);
      for (final f in leftovers) {
        expect(f.existsSync(), isFalse, reason: f.path);
      }
      expect(other.existsSync(), isTrue);
      again.sink.close();
    });
  });

  group('S006: temporary key copies of a rotation are zeroed', () {
    test('after a rotation that succeeds: every copy (the key unwrapped to '
        'check the passphrase, the new key, the keys unwrapped while '
        'checking the new file) is all zeros; the session keeps the new '
        'key', () async {
      final raw = MemoryLogSink();
      final (o, _) = await vaultWithRecord(vaultOn(raw));
      final copies = <Uint8List>[];
      o.sink.debugKeyCopy = copies.add;
      await o.sink.rotateDataKey(
        current: pass,
        recoveryKey: newKey,
        newKdf: cheap,
      );
      expect(copies, hasLength(4), reason: 'check, new key, two slots');
      for (final c in copies) {
        expect(c, hasLength(32));
        expect(c.every((b) => b == 0), isTrue, reason: 'zeroed');
      }
      expect(o.sink.keyWiped, isFalse, reason: 'the session key stays');
    });

    test('after a rotation refused once the new file was checked '
        '(VAULT_CHANGED before the rename): every copy is zeroed, the old '
        'key stays', () async {
      final raw = _ChangedBeforeRename();
      final (o, _) = await vaultWithRecord(vaultOn(raw));
      final before = raw.text;
      final copies = <Uint8List>[];
      o.sink.debugKeyCopy = copies.add;
      await expectLater(
        o.sink.rotateDataKey(current: pass, recoveryKey: newKey, newKdf: cheap),
        refused('VAULT_CHANGED'),
      );
      expect(raw.text, before);
      expect(copies, hasLength(4));
      for (final c in copies) {
        expect(c.every((b) => b == 0), isTrue, reason: 'zeroed');
      }
      expect(o.sink.keyWiped, isFalse);
    });
  });
}

/// A store whose log changes after the staged copy was checked: the
/// rename is refused (`VAULT_CHANGED`), the log stays as it was.
class _ChangedBeforeRename extends MemoryLogSink {
  @override
  Future<void> replaceVerified({
    required String expected,
    required String text,
    required Future<void> Function(String staged) verify,
    void Function()? onReplaced,
  }) async {
    await verify(text);
    throw const StorageWriteRefused('VAULT_CHANGED');
  }
}
