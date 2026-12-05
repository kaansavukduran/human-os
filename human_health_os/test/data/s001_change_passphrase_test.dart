// S001 (G-33 first slice): the passphrase of an open encrypted vault is
// changed after the current one is checked against the stored passphrase
// slot. The same data key is wrapped under the new passphrase; the recovery
// slot and every sealed line stay byte for byte (no key rotation). Line 1 is
// replaced atomically, so a crash leaves a file that opens with the old or
// the new passphrase. Synthetic data only; cheap Argon2id parameters.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:human_health_os/src/application/heartbeat_service.dart';
import 'package:human_health_os/src/core/ids.dart';
import 'package:human_health_os/src/data/crypto/vault_crypto.dart';
import 'package:human_health_os/src/data/local/encrypted_vault.dart';
import 'package:human_health_os/src/data/local/log_repository.dart';
import 'package:human_health_os/src/data/local/storage_io.dart';
import 'package:human_health_os/src/data/local/vault_envelope.dart';
import 'package:human_health_os/src/domain/ports/health_repository.dart';

import 'encrypted_vault_test.dart' show cheap, cryptoFailure, pass;

const recoveryKey = 'ABCD-EFGH-IJKL-MNOP-QRST-UVWX-YZ23-4567';
const next = 'Yeşil Bulut 4 Kapı Defter';

EncryptedVault vaultOn(LogSink raw, {IdGenerator? ids}) => EncryptedVault(
  raw: raw,
  location: 'test',
  durability: StorageDurability.localFile,
  newKdf: cheap,
  ids: ids,
);

/// The first id is [first] (the vault id), then random ones.
class FirstId implements IdGenerator {
  FirstId(this.first);

  final String first;
  final _rest = UuidV4Generator();
  var _used = false;

  @override
  String newId() {
    if (_used) return _rest.newId();
    _used = true;
    return first;
  }
}

/// A vault with one saved weight; returns the opened vault and the profile.
Future<(OpenedVault, String)> vaultWithRecord(EncryptedVault vault) async {
  final o = await vault.create(passphrase: pass, recoveryKey: recoveryKey);
  final svc = HeartbeatService(o.repository);
  final me = (await svc.ensureSelfProfile()).id;
  await svc.recordWeightKg(profileId: me, input: '71,4');
  return (o, me);
}

String firstLine(String text) => text.substring(0, text.indexOf('\n'));
String afterFirstLine(String text) => text.substring(text.indexOf('\n') + 1);

Map<String, Object?> slotJson(String text, String kind) {
  final h = (jsonDecode(firstLine(text)) as Map).cast<String, Object?>();
  return [
    for (final k in h['keys']! as List) (k as Map).cast<String, Object?>(),
  ].firstWhere((k) => k['kind'] == kind);
}

Matcher refused(String code) =>
    throwsA(isA<StorageWriteRefused>().having((e) => e.code, 'code', code));
Matcher changeRefused(String code) =>
    throwsA(isA<PassphraseChangeRefused>().having((e) => e.code, 'code', code));

/// Temporary files of [log] beside it (S003: each write names its own,
/// `<log>.<16 hex>.tmp`; builds before S003 used `<log>.tmp`).
List<File> tempsOf(File log) => [
  for (final e in log.parent.listSync())
    if (e is File && _looksTemp(log, e.uri.pathSegments.last)) e,
];

/// Any `<log>…tmp` beside [log], judged without the code under test (S003
/// review: asking `isTempName` let a broken name check hide a leftover).
bool _looksTemp(File log, String name) =>
    name.startsWith(log.uri.pathSegments.last) && name.endsWith('.tmp');

void main() {
  group('S001 change the passphrase while unlocked', () {
    test('after a change the old passphrase fails, the new one opens the '
        'same records, the recovery key still opens it, and only the '
        'passphrase slot changed', () async {
      final raw = MemoryLogSink();
      final vault = vaultOn(raw);
      final (o, me) = await vaultWithRecord(vault);
      final before = raw.text!;

      await o.changePassphrase!(current: pass, next: next);
      final after = raw.text!;

      expect(afterFirstLine(after), afterFirstLine(before), reason: 'lines');
      expect(
        slotJson(after, 'recovery'),
        slotJson(before, 'recovery'),
        reason: 'the recovery slot is kept byte for byte',
      );
      expect(
        slotJson(after, 'passphrase'),
        isNot(slotJson(before, 'passphrase')),
      );
      expect(after, isNot(contains(next)), reason: 'no secret in the file');
      expect(after, isNot(contains(pass)));

      await expectLater(vault.unlock(pass), cryptoFailure('NOT_AUTHENTIC'));
      final again = await vault.unlock(next);
      expect(await again.repository.records(me), hasLength(1));
      expect(again.report.warnings, isEmpty);
      expect(again.sink.vaultId, o.sink.vaultId);

      // The recovery key opens it (and sets yet another passphrase).
      final recovered = await vault.recover(
        recoveryKey: recoveryKey,
        newPassphrase: 'Üçüncü parola sözcükleri',
      );
      expect(await recovered.repository.records(me), hasLength(1));
    });

    test('the same session keeps saving after the change: numbering is '
        'learned again and nothing is reported missing', () async {
      final raw = MemoryLogSink();
      final vault = vaultOn(raw);
      final (o, me) = await vaultWithRecord(vault);
      await o.changePassphrase!(current: pass, next: next);
      await HeartbeatService(o.repository)
          .recordWeightKg(profileId: me, input: '71,0');
      final again = await vault.unlock(next);
      expect(await again.repository.records(me), hasLength(2));
      expect(again.report.warnings, isEmpty);
    });

    test('a wrong current passphrase is refused and the file is unchanged '
        'byte for byte (memory and a real file)', () async {
      final raw = MemoryLogSink();
      final (o, _) = await vaultWithRecord(vaultOn(raw));
      final before = raw.text;
      await expectLater(
        o.changePassphrase!(current: '$pass ', next: next),
        cryptoFailure('NOT_AUTHENTIC'),
      );
      expect(raw.text, before);

      final dir = await Directory.systemTemp.createTemp('s001-wrong');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/vault.hhosvault');
      final (fo, _) = await vaultWithRecord(vaultOn(FileLogSink(file)));
      final bytes = await file.readAsBytes();
      final modified = await file.lastModified();
      await expectLater(
        fo.changePassphrase!(current: 'not the passphrase', next: next),
        cryptoFailure('NOT_AUTHENTIC'),
      );
      expect(await file.readAsBytes(), bytes);
      expect(await file.lastModified(), modified);
      expect(tempsOf(file), isEmpty);
    });

    test('the rule of first setup and recovery applies; a new passphrase '
        'equal to the current one is refused; nothing is written', () async {
      final raw = MemoryLogSink();
      final (o, _) = await vaultWithRecord(vaultOn(raw));
      final before = raw.text;
      final short = 'a' * (minPassphraseLength - 1);
      expect(passphraseLongEnough(short), isFalse);
      await expectLater(
        o.changePassphrase!(current: pass, next: short),
        changeRefused('PASSPHRASE_TOO_SHORT'),
      );
      // Twelve code points, as in setup: accepted.
      expect(passphraseLongEnough('ğ' * minPassphraseLength), isTrue);
      await expectLater(
        o.changePassphrase!(current: pass, next: pass),
        changeRefused('PASSPHRASE_UNCHANGED'),
      );
      expect(raw.text, before);
    });

    test('crash before the rename: the vault is untouched and opens with '
        'the old passphrase; the complete temp file opens with the new one; '
        'a later try succeeds', () async {
      final dir = await Directory.systemTemp.createTemp('s001-crash');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/vault.hhosvault');
      var crash = true;
      final sink = FileLogSink(
        file,
        rename: (tmp, to) async {
          if (crash) throw const FileSystemException('simulated crash');
          await tmp.rename(to);
        },
      );
      final vault = vaultOn(sink);
      final (o, me) = await vaultWithRecord(vault);
      final bytes = await file.readAsBytes();

      await expectLater(
        o.changePassphrase!(current: pass, next: next),
        throwsA(isA<FileSystemException>()),
      );
      expect(await file.readAsBytes(), bytes, reason: 'vault untouched');
      // What the rename would have put in place: a temp file of this write's
      // own (S003); opening the vault again removes it.
      final stagedBytes = tempsOf(file).single.readAsBytesSync();
      final reopen = vaultOn(FileLogSink(file));
      expect(
        await (await reopen.unlock(pass)).repository.records(me),
        hasLength(1),
      );
      await expectLater(reopen.unlock(next), cryptoFailure('NOT_AUTHENTIC'));

      expect(tempsOf(file), isEmpty, reason: 'removed when it opened');

      // What the rename would have put in place is complete and opens with
      // the new passphrase only: either state of the file opens.
      final tmp = File('${file.path}.0123456789abcdef.tmp')
        ..writeAsBytesSync(stagedBytes);
      final staged = vaultOn(
        FileLogSink(
          File('${dir.path}/staged.hhosvault')..writeAsBytesSync(stagedBytes),
        ),
      );
      expect(
        await (await staged.unlock(next)).repository.records(me),
        hasLength(1),
      );
      await expectLater(staged.unlock(pass), cryptoFailure('NOT_AUTHENTIC'));

      // A torn temp file from an earlier crash is never read as the vault
      // and never renamed over it: the next try writes a temp file of its
      // own (S003, I003 review F-3); the leftover goes when the vault opens.
      await tmp.writeAsBytes((await tmp.readAsBytes()).sublist(0, 40));
      final torn = await tmp.readAsBytes();
      expect(await file.readAsBytes(), bytes);
      crash = false;
      await o.changePassphrase!(current: pass, next: next);
      expect(await tmp.readAsBytes(), torn, reason: 'left as it was');
      expect(
        await (await vaultOn(FileLogSink(file)).unlock(next)).repository
            .records(me),
        hasLength(1),
      );
      expect(tempsOf(file), isEmpty, reason: 'removed when it opened');
    });

    test('crash after the new line 1 was stored (outcome unknown): the file '
        'opens with the new passphrase; the session reads it again before '
        'its next save', () async {
      final inner = MemoryLogSink();
      final raw = _FailAfterReplace(inner);
      final vault = vaultOn(raw);
      final (o, me) = await vaultWithRecord(vault);
      raw.fail = true;
      await expectLater(
        o.changePassphrase!(current: pass, next: next),
        throwsA(isA<FileSystemException>()),
      );
      raw.fail = false;
      final again = await vault.unlock(next);
      expect(await again.repository.records(me), hasLength(1));
      await expectLater(vault.unlock(pass), cryptoFailure('NOT_AUTHENTIC'));
      // The session still saves; the new line follows the stored ones.
      await HeartbeatService(o.repository)
          .recordWeightKg(profileId: me, input: '70,8');
      final last = await vault.unlock(next);
      expect(await last.repository.records(me), hasLength(2));
      expect(last.report.warnings, isEmpty);
    });

    test('the new slot has a fresh salt and nonce and the key-derivation '
        'cost of first setup (S001 independent review)', () async {
      final raw = MemoryLogSink();
      final (o, _) = await vaultWithRecord(vaultOn(raw));
      final before = raw.text!;
      await o.changePassphrase!(current: pass, next: next);
      final after = raw.text!;
      Map<String, Object?> kdf(String text, String kind) =>
          (slotJson(text, kind)['kdf']! as Map).cast<String, Object?>();
      Map<String, Object?> cost(Map<String, Object?> k) =>
          Map.of(k)..remove('salt');
      final old = slotJson(before, 'passphrase');
      final now = slotJson(after, 'passphrase');
      expect(
        kdf(after, 'passphrase')['salt'],
        isNot(kdf(before, 'passphrase')['salt']),
      );
      expect(now['nonce'], isNot(old['nonce']));
      expect(now['wrapped'], isNot(old['wrapped']));
      // The same parameters as at first setup (both slots came from it).
      expect(cost(kdf(after, 'passphrase')), cost(kdf(before, 'passphrase')));
      expect(cost(kdf(after, 'passphrase')), cost(kdf(before, 'recovery')));
      expect(cost(kdf(after, 'passphrase')), cost(cheap().toJson()));
    });

    test('every wrapping key derived for the change is overwritten with '
        'zeros once used (S001 independent review)', () async {
      final derived = <Uint8List>[];
      Future<Uint8List> recording(String secret, KdfParams p) async {
        final k = deriveKey(secret, p);
        derived.add(k);
        return k;
      }

      final raw = MemoryLogSink();
      final vault = EncryptedVault(
        raw: raw,
        location: 'test',
        newKdf: cheap,
        derive: recording,
      );
      final (o, me) = await vaultWithRecord(vault);
      derived.clear();
      await expectLater(
        o.changePassphrase!(current: 'not the passphrase', next: next),
        cryptoFailure('NOT_AUTHENTIC'),
      );
      await o.changePassphrase!(current: pass, next: next);
      expect(derived, hasLength(3), reason: 'wrong, current, new');
      for (final k in derived) {
        expect(k, everyElement(0));
      }
      final again = await vault.unlock(next);
      expect(await again.repository.records(me), hasLength(1));
    });

    test('the new slot is bound to the vault id, as before', () async {
      final raw = MemoryLogSink();
      final (o, _) = await vaultWithRecord(vaultOn(raw));
      await o.changePassphrase!(current: pass, next: next);
      final header = EnvelopeHeader.parse(firstLine(raw.text!));
      final slot = header.slot(KeyKind.passphrase)!;
      expect(
        await slot.unwrap(next, header.vaultId, deriveInline),
        hasLength(32),
      );
      await expectLater(
        slot.unwrap(next, 'another-vault-id', deriveInline),
        cryptoFailure('NOT_AUTHENTIC'),
      );
      // Moved into another vault's header (other id): refused.
      final moved = (jsonDecode(firstLine(raw.text!)) as Map)
        ..['vault_id'] = 'another-vault-id';
      final copy = MemoryLogSink()
        ..text = '${jsonEncode(moved)}\n${afterFirstLine(raw.text!)}';
      await expectLater(
        vaultOn(copy).unlock(next),
        cryptoFailure('NOT_AUTHENTIC'),
      );
    });

    test('a passphrase slot that holds another key (same vault id) is never '
        'replaced: VAULT_CHANGED, nothing written', () async {
      final a = MemoryLogSink();
      final b = MemoryLogSink();
      final (oa, _) = await vaultWithRecord(
        vaultOn(a, ids: FirstId('same-id')),
      );
      await vaultWithRecord(vaultOn(b, ids: FirstId('same-id')));
      // Someone with write access puts vault B's key slots on A's file.
      a.text = '${firstLine(b.text!)}\n${afterFirstLine(a.text!)}';
      final before = a.text;
      await expectLater(
        oa.changePassphrase!(current: pass, next: next),
        refused('VAULT_CHANGED'),
      );
      expect(a.text, before);
    });

    test('refused once the session stopped writing (a restore replaced the '
        'file, or the app lock closed the vault); nothing written', () async {
      final raw = MemoryLogSink();
      final (o, _) = await vaultWithRecord(vaultOn(raw));
      final before = raw.text;
      o.repository.lock('VAULT_REPLACED');
      await expectLater(
        o.changePassphrase!(current: pass, next: next),
        refused('VAULT_REPLACED'),
      );
      expect(raw.text, before);

      final raw2 = MemoryLogSink();
      final (o2, _) = await vaultWithRecord(vaultOn(raw2));
      final before2 = raw2.text;
      await o2.repository.close();
      o2.sink.close();
      await expectLater(
        o2.changePassphrase!(current: pass, next: next),
        refused('VAULT_LOCKED'),
      );
      expect(raw2.text, before2);
    });

    test('a save in flight and a change run one after the other: both land '
        'and the file opens with the new passphrase', () async {
      final raw = MemoryLogSink();
      final vault = vaultOn(raw);
      final (o, me) = await vaultWithRecord(vault);
      final svc = HeartbeatService(o.repository);
      final saving = svc.recordWeightKg(profileId: me, input: '72,2');
      final changing = o.changePassphrase!(current: pass, next: next);
      final saving2 = svc.recordWeightKg(profileId: me, input: '72,3');
      await Future.wait([saving, changing, saving2]);
      final again = await vault.unlock(next);
      expect(await again.repository.records(me), hasLength(3));
      expect(again.report.warnings, isEmpty);
    });

    test('opening a vault offers the change; the data key in memory is '
        'unchanged by it', () async {
      final raw = MemoryLogSink();
      final vault = vaultOn(raw);
      final (o, _) = await vaultWithRecord(vault);
      expect(o.changePassphrase, isNotNull);
      final prefs = o.sink.sealPreferences('{"language":"tr"}');
      await o.changePassphrase!(current: pass, next: next);
      final again = await vault.unlock(next);
      expect(
        again.sink.openPreferences(prefs),
        '{"language":"tr"}',
        reason: 'same data key: sealed preferences still open',
      );
      expect((await vault.unlock(next)).changePassphrase, isNotNull);
    });
  });
}

/// Stores the new line 1, then fails as if the process died before it
/// could report success.
class _FailAfterReplace implements LogSink, FirstLineReplaceable {
  _FailAfterReplace(this.inner);

  final MemoryLogSink inner;
  bool fail = false;

  @override
  Future<String?> read() => inner.read();

  @override
  Future<void> create(String text) => inner.create(text);

  @override
  Future<void> appendLine(String line) => inner.appendLine(line);

  @override
  Future<void> replaceFirstLine(String line) async {
    await inner.replaceFirstLine(line);
    if (fail) throw const FileSystemException('simulated crash');
  }
}
