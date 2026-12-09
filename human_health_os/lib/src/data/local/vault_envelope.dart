/// Encrypted vault envelope `hhos-vault-enc` v1 (F006, D-016), v2 (D-064).
///
/// The logical vault log (vault_log.dart, format 1) does not change: each
/// of its lines, header included, is sealed on its own and stored as one
/// envelope line, so decrypting an envelope gives back exactly the log a
/// development build would have written in plaintext.
///
///     line 1   {"format":"hhos-vault-enc","envelope_version":2,
///               "vault_id":…,"aead":"chacha20-poly1305","keys":[…],
///               "mac":…}
///     line 2…  {"s":<sequence>,"n":<nonce>,"c":<sealed log line>}
///
/// Envelope version 2 (S007, G-39, D-064) adds `mac` to line 1: an
/// HMAC-SHA-256 over the version, the vault id, the cipher and every key
/// slot in order, under a subkey of the data key (HKDF-SHA-256, its own
/// label, never used to seal). Key slots are thereby authenticated as a
/// set: a removed, added, replaced, reordered or edited slot is refused
/// (`KEY_SLOTS_CHANGED`) at every unlock, recovery, passphrase change,
/// rotation and re-read of line 1. A slot wrapped by a version-2 app is also
/// bound to that version in its own associated data, so it never opens in
/// a line 1 without the MAC (no downgrade). Version-1 lines (no MAC) still
/// open; the MAC is added at the first unlock that can write it. Sealed
/// entries and their associated data are the same in both versions.
///
/// Sequence 0 is the log header. A random 256-bit data key seals the lines;
/// the file holds it only wrapped by a key derived (Argon2id) from the
/// passphrase and by one derived from the recovery key. Associated data
/// binds every sealed line to its vault and sequence number, so a line that
/// is changed, moved, copied in from another vault or removed from the
/// middle is detected and skipped with a visible warning, never applied.
/// Lines removed from the end cannot be detected without an outside counter
/// (gap G-35).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' show max;
import 'dart:typed_data';

import '../../domain/errors.dart';
import '../../domain/ports/health_repository.dart' show StorageWriteRefused;
import '../crypto/recovery_key.dart';
import '../crypto/vault_crypto.dart';
import 'log_repository.dart'
    show
        BatchLogSink,
        FirstLineReadable,
        FirstLineReplaceable,
        LogSink,
        SizedLogStore,
        StaleTempStore,
        VerifiedReplaceable;
import 'vault_lock.dart' show HeldVaultLock;

export 'log_repository.dart' show encryptionEnvelopeV1;
import 'vault_log.dart'
    show
        missingEntryMarker,
        tornEntryMarker,
        unreadableEntryMarker,
        vaultFormat;

const String envelopeFormat = 'hhos-vault-enc';

/// The envelope version this app writes (S007: line 1 carries a MAC over
/// its key slots). Version 1 (no MAC) is still read.
const int envelopeVersion = 2;

/// The version whose associated data the sealed entries and the display
/// preferences use: unchanged by version 2, which changes line 1 only.
const int _sealedLinesVersion = 1;
const String envelopeAead = 'chacha20-poly1305';

/// Derives a key from a secret. The native adapter runs Argon2id in an
/// isolate so the UI never freezes; tests and the fallback run it inline.
typedef KeyDeriver = Future<Uint8List> Function(
  String secret,
  KdfParams params,
);

Future<Uint8List> deriveInline(String secret, KdfParams params) async =>
    deriveKey(secret, params);

/// Runs a key derivation inside a write; the save queue passes
/// `LogRepository.outsideDiskBounds` so the derivation is not counted as
/// a wait for the disk (U052, S003 review L-4).
typedef KeyWork = Future<T> Function<T>(Future<T> Function() work);

Future<T> _keyWorkInline<T>(Future<T> Function() work) => work();

/// Line 1's key slots are not proven as a set (S007, G-39): a slot was
/// removed, added, put back from an older copy, edited or reordered, or the
/// MAC was dropped from a vault that had it. Nothing is opened or written.
const String keySlotsChanged = 'KEY_SLOTS_CHANGED';

/// The secret that wraps a copy of the data key.
enum KeyKind { passphrase, recovery }

/// The stored envelope cannot be used. The file is never changed.
class VaultEnvelopeError implements Exception, CodedError {
  const VaultEnvelopeError(this.code);

  /// `ENVELOPE_UNREADABLE` (damaged or not an envelope) · `ENVELOPE_NEWER`
  /// (written by a newer app) · `ENVELOPE_UNSUPPORTED` (cipher or key
  /// parameters this app does not accept) · `NOT_ENCRYPTED` (a plaintext
  /// log where an envelope belongs) · `NO_VAULT` · `VAULT_EXISTS` ·
  /// `NO_SUCH_KEY` (the envelope has no slot for that kind of secret).
  @override
  final String code;

  @override
  String toString() => 'VaultEnvelopeError($code)';
}

/// A data-key rotation refused before anything was written (S005, G-33).
class KeyRotationRefused implements Exception, CodedError {
  const KeyRotationRefused(this.code);

  /// `KEY_ROTATION_RUNNING` (another rotation of this vault has not ended)
  /// · `VAULT_NOT_WHOLE` (an entry cannot be read or is missing: it cannot
  /// be sealed again without being lost) · `KEY_ROTATION_UNSUPPORTED` (the
  /// store cannot replace the file in one step) · `ROTATION_NOT_VERIFIED`
  /// (the new file, read back, did not give the same entries; it was not
  /// put in place).
  @override
  final String code;

  @override
  String toString() => 'KeyRotationRefused($code)';
}

/// Where a data-key rotation is (S005); tests stop there to stand in for a
/// crash ([EncryptedLogSink.rotateDataKey]).
enum KeyRotationStep {
  /// The current passphrase was checked and the new file is sealed in
  /// memory; nothing is written yet.
  beforeWrite,

  /// The new file is written beside the log, not yet read back.
  afterWrite,

  /// The new file was read back and checked; the log is not replaced yet.
  afterVerify,

  /// The new file replaced the log.
  afterRename,
}

Uint8List _utf8(String s) => Uint8List.fromList(utf8.encode(s));

/// Associated data of a wrapped key. [bound] (S007): wrapped by an app
/// that writes the line-1 MAC; such a slot never opens as an unbound one,
/// so it cannot be carried into a line 1 without the MAC.
Uint8List _keyAad(String vaultId, KeyKind kind, {required bool bound}) => bound
    ? _utf8('$envelopeFormat/2|$vaultId|key:${kind.name}|in-mac-set')
    : _utf8('$envelopeFormat/1|$vaultId|key:${kind.name}');

Uint8List _prefsAad(String vaultId) =>
    _utf8('$envelopeFormat/$_sealedLinesVersion|$vaultId|display-preferences');

const String preferencesFormat = 'hhos-display-preferences';

Uint8List _entryAad(String vaultId, int seq) =>
    _utf8('$envelopeFormat/$_sealedLinesVersion|$vaultId|entry:$seq');

/// The label of the line-1 MAC key (S007): HKDF-SHA-256 of the data key
/// with this label gives a key used for nothing else; the data key itself
/// seals the entries and is never a MAC key.
final Uint8List _slotsMacLabel = _utf8(
  '$envelopeFormat line-1 key-slot set MAC v2',
);

/// The MAC over a line 1 of [version] (S007): every field that decides who
/// can open the vault, each one framed by its length, slots in order.
Uint8List _slotsMac(
  Uint8List dataKey,
  int version,
  String vaultId,
  List<KeySlot> slots,
) {
  final data = BytesBuilder(copy: false);
  void field(String v) {
    final b = utf8.encode(v);
    data
      ..add((ByteData(4)..setUint32(0, b.length)).buffer.asUint8List())
      ..add(b);
  }

  field(envelopeFormat);
  field('$version');
  field(vaultId);
  field(envelopeAead);
  field('${slots.length}');
  for (final s in slots) {
    field(s.kind.name);
    final kdf = s.kdf.toJson();
    for (final k in const [
      'alg',
      'version',
      'memory_kib',
      'iterations',
      'parallelism',
      'salt',
    ]) {
      field('${kdf[k]}');
    }
    field(base64Encode(s.nonce));
    field(base64Encode(s.wrapped));
  }
  final key = hkdfSha256(dataKey, _slotsMacLabel);
  try {
    return hmacSha256(key, data.takeBytes());
  } finally {
    key.fillRange(0, key.length, 0);
  }
}

/// The canonical text a secret is derived from: a passphrase as typed, a
/// recovery key upper-cased and grouped (throws `RECOVERY_KEY_FORMAT`).
String canonicalSecret(KeyKind kind, String secret) =>
    kind == KeyKind.recovery ? normalizeRecoveryKey(secret) : secret;

/// One wrapped copy of the data key.
class KeySlot {
  const KeySlot({
    required this.kind,
    required this.kdf,
    required this.nonce,
    required this.wrapped,
  });

  final KeyKind kind;
  final KdfParams kdf;
  final Uint8List nonce;
  final Uint8List wrapped;

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'kdf': kdf.toJson(),
    'nonce': base64Encode(nonce),
    'wrapped': base64Encode(wrapped),
  };

  /// Throws [CryptoFailure] `KDF_UNSUPPORTED`, or [FormatException]/
  /// [TypeError] for a damaged slot.
  static KeySlot fromJson(Map<String, Object?> j) => KeySlot(
    kind: KeyKind.values.byName(j['kind']! as String),
    kdf: KdfParams.fromJson((j['kdf']! as Map).cast<String, Object?>()),
    nonce: base64Decode(j['nonce']! as String),
    wrapped: base64Decode(j['wrapped']! as String),
  );

  static Future<KeySlot> wrap(
    KeyKind kind,
    String secret,
    Uint8List dataKey,
    String vaultId, {
    required KeyDeriver derive,
    required KdfParams kdf,
  }) async {
    final kek = await derive(canonicalSecret(kind, secret), kdf);
    try {
      // Every slot this app wraps is bound to the MAC'd line 1 (S007).
      final s = seal(kek, dataKey, _keyAad(vaultId, kind, bound: true));
      return KeySlot(kind: kind, kdf: kdf, nonce: s.nonce, wrapped: s.sealed);
    } finally {
      // The wrapping key is needed only for this one seal.
      kek.fillRange(0, kek.length, 0);
    }
  }

  /// The data key, or [CryptoFailure] `NOT_AUTHENTIC` when [secret] does
  /// not open this slot (or the slot or vault id was changed). Says nothing
  /// about the other slots: callers check the set ([EnvelopeHeader.proves]).
  Future<Uint8List> unwrap(
    String secret,
    String vaultId,
    KeyDeriver derive,
  ) async => (await openSlot(secret, vaultId, derive)).key;

  /// The data key and whether this slot was wrapped bound to a line 1 with
  /// the MAC (S007; [bound] false: a slot of an older app). Throws
  /// [CryptoFailure] `NOT_AUTHENTIC` as [unwrap] does. One key derivation:
  /// the two kinds of associated data are tried with the same wrapping key.
  ///
  /// [rebind] (S008, D-064): when the slot opened as an unbound one, also
  /// gives [rebound]: the same data key wrapped again under the same
  /// wrapping key (same key cost and salt, a fresh nonce) with the
  /// associated data of a slot bound to the MAC'd line 1. No second key
  /// derivation; it holds no secret and is stored only by a line-1 write.
  Future<({Uint8List key, bool bound, KeySlot? rebound})> openSlot(
    String secret,
    String vaultId,
    KeyDeriver derive, {
    bool rebind = false,
  }) async {
    final kek = await derive(canonicalSecret(kind, secret), kdf);
    Uint8List? key;
    var bound = true;
    KeySlot? rebound;
    try {
      for (final b in const [true, false]) {
        try {
          key = openSealed(
            kek,
            nonce,
            wrapped,
            _keyAad(vaultId, kind, bound: b),
          );
          bound = b;
          break;
        } on CryptoFailure {
          // Tried with the other associated data, then refused.
        }
      }
      final k = key;
      if (rebind && !bound && k != null && k.length == 32) {
        final s = seal(kek, k, _keyAad(vaultId, kind, bound: true));
        rebound = KeySlot(
          kind: kind,
          kdf: kdf,
          nonce: s.nonce,
          wrapped: s.sealed,
        );
      }
    } finally {
      // The wrapping key is needed only to open this slot.
      kek.fillRange(0, kek.length, 0);
    }
    final k = key;
    if (k == null) throw const CryptoFailure('NOT_AUTHENTIC');
    if (k.length != 32) {
      k.fillRange(0, k.length, 0);
      throw const CryptoFailure('NOT_AUTHENTIC');
    }
    return (key: k, bound: bound, rebound: rebound);
  }
}

/// Line 1 of an envelope. Holds no secret: only wrapped keys and the cost
/// parameters needed to unwrap them.
class EnvelopeHeader {
  /// A line 1 of [version] 1 (no MAC) unless [mac] is given; use
  /// [EnvelopeHeader.sealed] for a line 1 this app writes.
  const EnvelopeHeader({
    required this.vaultId,
    required this.slots,
    this.version = 1,
    this.mac,
  });

  /// A version-2 line 1 whose MAC under [dataKey] covers [slots] as a set
  /// (S007, G-39).
  factory EnvelopeHeader.sealed({
    required String vaultId,
    required List<KeySlot> slots,
    required Uint8List dataKey,
  }) => EnvelopeHeader(
    vaultId: vaultId,
    slots: List.unmodifiable(slots),
    version: envelopeVersion,
    mac: _slotsMac(dataKey, envelopeVersion, vaultId, slots),
  );

  final String vaultId;
  final List<KeySlot> slots;

  /// `envelope_version` as stored: 1 (no MAC, before S007) or 2.
  final int version;

  /// The MAC over the key slots (version 2); null in version 1, or when a
  /// version-2 line 1 lost it (then nothing proves the set).
  final Uint8List? mac;

  /// True for a line 1 of the version that carries the key-slot MAC (S007).
  bool get hasMac => version >= 2;

  KeySlot? slot(KeyKind kind) {
    for (final s in slots) {
      if (s.kind == kind) return s;
    }
    return null;
  }

  /// One passphrase slot and one recovery slot, the only shape any version
  /// of the app writes (S007: a version-1 line 1 of another shape is never
  /// given the MAC without the person's say).
  bool get usualShape =>
      slots.length == 2 &&
      slot(KeyKind.passphrase) != null &&
      slot(KeyKind.recovery) != null;

  /// Whether [dataKey], opened from one of these slots ([bound]: the slot
  /// was wrapped for a line 1 with the MAC, [KeySlot.openSlot]), proves
  /// this set of slots (S007, G-39). A version-2 line 1 needs its MAC to
  /// match; a version-1 line 1 has none to check, but never holds a bound
  /// slot: one found there was carried out of a line 1 with the MAC (a
  /// downgrade).
  bool proves(Uint8List dataKey, {required bool bound}) {
    if (!hasMac) return !bound;
    final m = mac;
    return m != null &&
        _sameBytes(m, _slotsMac(dataKey, version, vaultId, slots));
  }

  /// Replaces the slot of [replacement]'s kind, or adds it when the header
  /// has none; the result is sealed with a MAC under [dataKey] (S007).
  EnvelopeHeader withSlot(KeySlot replacement, Uint8List dataKey) =>
      EnvelopeHeader.sealed(
        vaultId: vaultId,
        slots: [
          for (final s in slots)
            if (s.kind == replacement.kind) replacement else s,
          if (slot(replacement.kind) == null) replacement,
        ],
        dataKey: dataKey,
      );

  /// These slots with the first slot of [rebound]'s kind replaced by
  /// [rebound] (S008, [KeySlot.openSlot] with `rebind`), every other slot
  /// as it is and the MAC field unchanged (seal the result before writing
  /// it). Null when no slot of that kind has the very key cost and salt
  /// [rebound] was made with: it then belongs to another slot.
  EnvelopeHeader? withRebound(KeySlot rebound) {
    final at = slots.indexWhere((s) => s.kind == rebound.kind);
    if (at < 0) return null;
    if (jsonEncode(slots[at].kdf.toJson()) !=
        jsonEncode(rebound.kdf.toJson())) {
      return null;
    }
    return EnvelopeHeader(
      vaultId: vaultId,
      slots: List.unmodifiable([
        for (var i = 0; i < slots.length; i++) i == at ? rebound : slots[i],
      ]),
      version: version,
      mac: mac,
    );
  }

  /// The same slots, byte for byte, under a MAC made with [dataKey]: an
  /// older line 1 gaining the MAC (S007 migration).
  EnvelopeHeader sealedWith(Uint8List dataKey) =>
      EnvelopeHeader.sealed(vaultId: vaultId, slots: slots, dataKey: dataKey);

  String encode() => jsonEncode({
    'format': envelopeFormat,
    'envelope_version': version,
    'vault_id': vaultId,
    'aead': envelopeAead,
    'keys': [for (final s in slots) s.toJson()],
    if (hasMac && mac != null) 'mac': base64Encode(mac!),
  });

  /// Throws [VaultEnvelopeError] for a header this app cannot use.
  static EnvelopeHeader parse(String line) {
    final Map<String, Object?> h;
    try {
      h = (jsonDecode(line) as Map).cast<String, Object?>();
    } catch (_) {
      throw const VaultEnvelopeError('ENVELOPE_UNREADABLE');
    }
    if (h['format'] != envelopeFormat) {
      throw const VaultEnvelopeError('ENVELOPE_UNREADABLE');
    }
    final v = h['envelope_version'];
    if (v is! int || v < 1) {
      throw const VaultEnvelopeError('ENVELOPE_UNREADABLE');
    }
    if (v > envelopeVersion) throw const VaultEnvelopeError('ENVELOPE_NEWER');
    if (h['aead'] != envelopeAead) {
      throw const VaultEnvelopeError('ENVELOPE_UNSUPPORTED');
    }
    try {
      final id = h['vault_id']! as String;
      if (id.isEmpty) throw const FormatException();
      final mac = h['mac'];
      return EnvelopeHeader(
        vaultId: id,
        slots: List.unmodifiable([
          for (final k in h['keys']! as List)
            KeySlot.fromJson((k as Map).cast<String, Object?>()),
        ]),
        version: v,
        // Read only in version 2; a version-2 line 1 without it (or with a
        // damaged one) proves nothing ([proves]).
        mac: v >= 2 && mac is String ? _macOrNull(mac) : null,
      );
    } on CryptoFailure {
      throw const VaultEnvelopeError('ENVELOPE_UNSUPPORTED');
    } catch (_) {
      throw const VaultEnvelopeError('ENVELOPE_UNREADABLE');
    }
  }
}

Uint8List? _macOrNull(String b64) {
  try {
    return base64Decode(b64);
  } on FormatException {
    return null;
  }
}

/// What a stored vault text is, judged by its first line only.
enum StoredVaultKind { none, plaintext, encrypted, unknown }

StoredVaultKind detectStoredVault(String? text) {
  if (text == null || text.trim().isEmpty) return StoredVaultKind.none;
  final first = text.split('\n').firstWhere((l) => l.trim().isNotEmpty);
  try {
    final format = (jsonDecode(first) as Map)['format'];
    if (format == envelopeFormat) return StoredVaultKind.encrypted;
    if (format == vaultFormat) return StoredVaultKind.plaintext;
  } catch (_) {
    // Falls through: not JSON, or not a map.
  }
  return StoredVaultKind.unknown;
}

/// An envelope opened with its data key.
class OpenedEnvelope {
  const OpenedEnvelope({
    required this.inner,
    required this.nextSeq,
    required this.unreadable,
    required this.missing,
  });

  /// The logical log. A line that could not be used is replaced by a marker
  /// the log parser reports as a warning; the envelope itself is untouched.
  final String inner;

  /// The sequence number the next sealed line gets.
  final int nextSeq;

  /// Lines that did not parse, did not authenticate, or repeat an earlier
  /// sequence number.
  final int unreadable;

  /// Sequence numbers absent between readable lines (removed entries).
  final int missing;

  /// Lines whose content is unknown: they may hold records.
  int get unknown => unreadable + missing;
}

/// Opens every sealed line of [text], an envelope of [vaultId] whose data
/// key is [dataKey]. Never throws for a damaged line: it becomes a marker.
OpenedEnvelope openEnvelopeText(
  String text,
  Uint8List dataKey,
  String vaultId,
) {
  final closed = text.endsWith('\n');
  final all = text.split('\n');
  final lines = (closed ? all.sublist(0, all.length - 1) : all)
      .skip(1)
      .where((l) => l.trim().isNotEmpty)
      .toList();
  final out = <String>[];
  var expected = 0, unreadable = 0, missing = 0;
  // Unusable lines since the last good one: they may be the entries whose
  // sequence numbers are absent, so they are not counted twice.
  var pending = 0;
  for (var i = 0; i < lines.length; i++) {
    final l = lines[i];
    int? seq;
    String? plain;
    try {
      final m = (jsonDecode(l) as Map).cast<String, Object?>();
      final s = m['s'];
      if (s is int && s >= 0) {
        final bytes = openSealed(
          dataKey,
          base64Decode(m['n']! as String),
          base64Decode(m['c']! as String),
          _entryAad(vaultId, s),
        );
        final line = utf8.decode(bytes);
        if (!line.contains('\n')) {
          seq = s;
          plain = line;
        }
      }
    } catch (_) {
      // Unparseable or not authentic: its sequence number is not trusted.
    }
    if (seq != null && plain != null && seq >= expected) {
      final gap = seq - expected - pending;
      for (var i = 0; i < gap; i++) {
        out.add(missingEntryMarker);
        missing++;
      }
      out.add(plain);
      expected = seq + 1;
      pending = 0;
    } else {
      // Only a last line without its newline is an interrupted write.
      final torn = !closed && i == lines.length - 1;
      out.add(torn ? tornEntryMarker : unreadableEntryMarker);
      unreadable++;
      // An authentic line with an old sequence number is a copy, not one
      // of the absent entries.
      if (plain == null) pending++;
    }
  }
  if (out.isEmpty) {
    // An envelope is always created with its log header (sequence 0) in the
    // same write, so one without any entry is damaged. Reported as a missing
    // header, it is never mistaken for a new, empty vault.
    out.add(missingEntryMarker);
    missing++;
  }
  final inner = out.join('\n');
  return OpenedEnvelope(
    inner: closed ? '$inner\n' : inner,
    nextSeq: expected,
    unreadable: unreadable,
    missing: missing,
  );
}

String _firstLine(String text) =>
    text.split('\n').firstWhere((l) => l.trim().isNotEmpty);

/// A [LogSink] that seals every line before it reaches [raw] and opens them
/// on read. Plaintext exists only in memory.
class EncryptedLogSink implements LogSink, BatchLogSink, StaleTempStore {
  EncryptedLogSink._(this.raw, this._dataKey, this._header, this._derive);

  /// A sink for a vault that does not exist yet. Both keys are wrapped when
  /// the repository writes the log header (the vault id is known only then);
  /// the secrets are dropped right after.
  factory EncryptedLogSink.forNewVault(
    LogSink raw, {
    required String passphrase,
    required String recoveryKey,
    required KeyDeriver derive,
    required KdfParams Function() newKdf,
  }) {
    final sink = EncryptedLogSink._(raw, randomBytes(32), null, derive)
      .._pending = (
        passphrase: passphrase,
        recovery: canonicalSecret(KeyKind.recovery, recoveryKey),
        newKdf: newKdf,
      );
    return sink;
  }

  /// Opens an existing envelope with a passphrase or the recovery key.
  /// Throws [VaultEnvelopeError], [RecoveryKeyFormatError] or
  /// [CryptoFailure] `NOT_AUTHENTIC` (wrong secret). Never falls back to
  /// plaintext and never writes.
  ///
  /// The key slots are checked as a set (S007, G-39): a line 1 with the
  /// MAC must prove its slots under the key [secret] opens, and a line 1
  /// without it must not hold a slot wrapped for one with it (a downgrade);
  /// otherwise `KEY_SLOTS_CHANGED`, with the key dropped. Only a recovery
  /// that will rebuild the slot list with the person's say passes
  /// [acceptChangedSlots] ([EncryptedVault.recover]); the sink then
  /// reports [slotsChanged].
  static Future<EncryptedLogSink> unlock(
    LogSink raw,
    String secret, {
    required KeyKind kind,
    required KeyDeriver derive,
    bool acceptChangedSlots = false,
  }) async {
    final text = await raw.read();
    switch (detectStoredVault(text)) {
      case StoredVaultKind.none:
        throw const VaultEnvelopeError('NO_VAULT');
      case StoredVaultKind.plaintext:
        throw const VaultEnvelopeError('NOT_ENCRYPTED');
      case StoredVaultKind.unknown:
        throw const VaultEnvelopeError('ENVELOPE_UNREADABLE');
      case StoredVaultKind.encrypted:
        break;
    }
    final header = EnvelopeHeader.parse(_firstLine(text!));
    final slot = header.slot(kind);
    if (slot == null) throw const VaultEnvelopeError('NO_SUCH_KEY');
    final opened = await slot.openSlot(
      secret,
      header.vaultId,
      derive,
      rebind: true,
    );
    final proven = header.proves(opened.key, bound: opened.bound);
    if (!proven && !acceptChangedSlots) {
      opened.key.fillRange(0, opened.key.length, 0);
      throw const VaultEnvelopeError(keySlotsChanged);
    }
    return EncryptedLogSink._(raw, opened.key, header, derive)
      .._slotsChanged = !proven
      .._sawMac = proven && header.hasMac
      .._rebound = opened.rebound
      .._head = _headOf(text);
  }

  /// The slot this session was unlocked with, wrapped again bound to the
  /// MAC'd line 1 (S008, D-064), while line 1 still holds it unbound (a
  /// slot of an app before S007). Written by the next line-1 write of this
  /// session: [addKeySlotMac] right after a passphrase unlock, or the new
  /// passphrase of a recovery ([changePassphrase]). Holds no secret.
  KeySlot? _rebound;

  /// True when line 1 should be written again right after this unlock
  /// (S007, S008): it has no MAC yet, or the slot this session was opened
  /// with is not bound to the MAC. [addKeySlotMac] still checks the rest.
  bool get keySlotsMigrationDue =>
      _header != null &&
      !_slotsChanged &&
      (!_header!.hasMac || _rebound != null);

  /// True when the slot list of line 1 was not proven when this sink was
  /// unlocked (S007): only a recovery that rebuilds the list goes on.
  bool get slotsChanged => _slotsChanged;
  bool _slotsChanged = false;

  /// True once this session saw this vault's line 1 with a MAC that proves
  /// its slots (S007): from then on a line 1 without the MAC is refused
  /// (no downgrade), also when it is read again.
  bool _sawMac = false;

  /// Line 1 as this sink knows it carries the key-slot MAC (S007).
  bool get keySlotsSealed => _header?.hasMac ?? false;

  /// Line 1 holds one passphrase slot and one recovery slot (S007).
  bool get keySlotsUsualShape => _header?.usualShape ?? false;

  /// Whether [stored], a line 1 read again while this session is open, can
  /// be trusted with this session's key (S007): one with the MAC must prove
  /// its slots; one without it only while this session never saw the MAC.
  bool _trusts(EnvelopeHeader stored) {
    // A recovery that rebuilds the list reads the vault first, with the
    // very line 1 it was unlocked with ([slotsChanged]).
    if (_slotsChanged) return stored.encode() == _header?.encode();
    return stored.hasMac ? stored.proves(_key, bound: true) : !_sawMac;
  }

  /// After a slot of [stored] opened to this session's key ([bound] as
  /// [KeySlot.openSlot] says): refused with `KEY_SLOTS_CHANGED` unless the
  /// slot list can be trusted (S007). Writes nothing.
  void _checkSlots(EnvelopeHeader stored, {required bool bound}) {
    if (!stored.proves(_key, bound: bound) || (!stored.hasMac && _sawMac)) {
      throw const StorageWriteRefused(keySlotsChanged);
    }
  }

  final LogSink raw;
  final Uint8List _dataKey;

  /// True once [close] ran: the key is gone and nothing more is read,
  /// sealed or written through this sink (the app lock, G-36, D-046).
  bool _closed = false;

  bool get isClosed => _closed;

  /// True when every byte of the data key in memory is zero (tests: the
  /// app lock, and a data-key rotation that ends after it, keep no key).
  bool get keyWiped => _dataKey.every((b) => b == 0);

  /// The data key, while this sink is open.
  Uint8List get _key {
    if (_closed) throw const StorageWriteRefused('VAULT_LOCKED');
    return _dataKey;
  }

  /// Drops the data key from memory (its bytes are overwritten with zeros)
  /// and refuses every later read, seal and write with `VAULT_LOCKED`.
  /// Writes nothing. A new unlock makes a new sink. Strings already
  /// decrypted cannot be wiped (G-37); the app drops every reference.
  /// Then gives up the single-instance lock ([holdLock]); [lockReleased]
  /// completes once it is given up.
  ///
  /// A write to the stored file still in flight (one that hangs, S003)
  /// keeps the lock until it ends, so no other window opens the vault while
  /// a late rename or append of this session could still land; the key is
  /// dropped at once all the same (every line of that write was sealed
  /// before it started).
  void close() {
    if (_closed) return;
    _closed = true;
    _pending = null;
    _dataKey.fillRange(0, _dataKey.length, 0);
    final held = _lock;
    _lock = null;
    if (held != null) _released = _rawSettled().then((_) => held.release());
  }

  /// Writes to [raw] in flight (S003).
  int _rawWrites = 0;
  Completer<void>? _rawIdle;

  /// True while a write to the stored file has not ended (S003).
  bool get writing => _rawWrites > 0;

  /// Runs [op], a write to [raw], counted in [writing].
  ///
  /// Refused with `VAULT_LOCKED` once the sink closed (S003 review): a
  /// write that started before [close] goes on (its lines were sealed
  /// before it began), but none starts after it. Without this, a passphrase
  /// change whose Argon2id outlasted the app lock's bounded close stored a
  /// slot wrapping the zeroed key, after the vault's lock was given up.
  Future<T> _rawWrite<T>(Future<T> Function() op) async {
    if (_closed) throw const StorageWriteRefused('VAULT_LOCKED');
    _rawWrites++;
    try {
      return await op();
    } finally {
      _rawWrites--;
      if (_rawWrites == 0) {
        _rawIdle?.complete();
        _rawIdle = null;
      }
    }
  }

  Future<void> _rawSettled() => _rawWrites == 0
      ? Future<void>.value()
      : (_rawIdle ??= Completer<void>()).future;

  /// Removes temporary files earlier writes left beside the stored file
  /// (S003, I003 review F-3); runs when the vault opens, under its lock.
  @override
  Future<void> removeStaleTemps() async {
    if (_closed) return;
    if (raw case final StaleTempStore store) await store.removeStaleTemps();
  }

  /// The single-instance lock this sink's vault was opened under (S002).
  HeldVaultLock? _lock;
  Future<void> _released = Future<void>.value();

  /// Keeps [held] until [close] (S002, G-40).
  void holdLock(HeldVaultLock held) {
    if (_closed) {
      _released = _rawSettled().then((_) => held.release());
      return;
    }
    _lock = held;
  }

  /// Completes once the lock held by this sink is given up after [close]
  /// (at once when it holds none).
  Future<void> get lockReleased => _released;

  final KeyDeriver _derive;
  EnvelopeHeader? _header;
  ({String passphrase, String recovery, KdfParams Function() newKdf})? _pending;
  int _nextSeq = 0;

  /// The stored size this session expects (after its last read or write);
  /// null when the store cannot tell its size.
  int? _size;

  /// True when the stored file may hold lines this session does not know
  /// about (an append whose outcome is unknown).
  bool _stale = false;

  /// Line 1 of the stored file as this session last read or wrote it (S006,
  /// S005 review F-2); null when not known, which makes the next append
  /// read the file again.
  String? _head;

  Future<int?> _storedSize() async => switch (raw) {
    final SizedLogStore store => await store.size(),
    _ => null,
  };

  /// True when the store can tell its line 1 cheaply and it is not the one
  /// this session knows: another window rotated the key or changed the
  /// passphrase, which can keep the file's size (S006). A file that is not
  /// there counts as not moved: the append itself reports it, as before.
  Future<bool> _headMoved() async {
    if (raw case final FirstLineReadable store) {
      final head = await store.firstLine();
      return head != null && head != _head;
    }
    return false;
  }

  /// Line 1 of [text] as stored (up to the first newline).
  static String _headOf(String text) {
    final cut = text.indexOf('\n');
    return cut < 0 ? text : text.substring(0, cut);
  }

  String get vaultId => _header!.vaultId;

  /// Seals display preferences (language, theme, font; no health data) for
  /// a file beside the vault, under this vault's key with their own
  /// associated data, so they open only with this vault (U018).
  String sealPreferences(String json) {
    final s = seal(_key, _utf8(json), _prefsAad(vaultId));
    return jsonEncode({
      'format': preferencesFormat,
      'vault_id': vaultId,
      'n': base64Encode(s.nonce),
      'c': base64Encode(s.sealed),
    });
  }

  /// The preferences in [text], or null when they are not this vault's, not
  /// authentic or not readable. Never throws.
  String? openPreferences(String text) {
    try {
      final m = (jsonDecode(text) as Map).cast<String, Object?>();
      if (m['format'] != preferencesFormat || m['vault_id'] != vaultId) {
        return null;
      }
      final plain = openSealed(
        _key,
        base64Decode(m['n']! as String),
        base64Decode(m['c']! as String),
        _prefsAad(vaultId),
      );
      return utf8.decode(plain);
    } catch (_) {
      return null;
    }
  }

  /// Opens [text] (this vault's envelope, e.g. a copy for a backup).
  ///
  /// Line 1 must be one this session can trust (S007): a slot list this
  /// session's key does not prove is refused with `KEY_SLOTS_CHANGED`, so
  /// no backup or import carries it on.
  OpenedEnvelope open(String text) {
    final header = EnvelopeHeader.parse(_firstLine(text));
    if (header.vaultId != vaultId) {
      throw const VaultEnvelopeError('ENVELOPE_UNREADABLE');
    }
    if (!_trusts(header)) throw const VaultEnvelopeError(keySlotsChanged);
    return openEnvelopeText(text, _key, vaultId);
  }

  /// The stored envelope and what it holds, read once (a backup must
  /// describe exactly the bytes it copies). Waits while a data-key rotation
  /// puts its file in place (S005), so the file and the key it is opened
  /// with always belong together.
  Future<({String raw, OpenedEnvelope opened})> readBoth() async {
    for (var s = _switching; s != null; s = _switching) {
      await s.future;
    }
    final text = await raw.read();
    if (text == null) throw const VaultEnvelopeError('NO_VAULT');
    return (raw: text, opened: open(text));
  }

  @override
  Future<String?> read() async {
    if (_closed) throw const StorageWriteRefused('VAULT_LOCKED');
    // Measured before reading: a line added in between makes the size
    // differ at the next append, which then reads again.
    final size = await _storedSize();
    final text = await raw.read();
    if (text == null || text.trim().isEmpty) {
      if (_pending == null) throw const VaultEnvelopeError('NO_VAULT');
      return null; // a new vault: the repository creates it
    }
    final opened = open(text);
    _nextSeq = opened.nextSeq;
    _size = size;
    _head = _headOf(text);
    return opened.inner;
  }

  @override
  Future<void> create(String text) async {
    if (_closed) throw const StorageWriteRefused('VAULT_LOCKED');
    final pending = _pending;
    if (pending == null) {
      throw StateError('An existing vault is never created again');
    }
    final inner = (jsonDecode(text) as Map).cast<String, Object?>();
    final id = inner['vault_id']! as String;
    final slots = [
      await KeySlot.wrap(
        KeyKind.passphrase,
        pending.passphrase,
        _key,
        id,
        derive: _derive,
        kdf: pending.newKdf(),
      ),
      await KeySlot.wrap(
        KeyKind.recovery,
        pending.recovery,
        _key,
        id,
        derive: _derive,
        kdf: pending.newKdf(),
      ),
    ];
    final header = EnvelopeHeader.sealed(
      vaultId: id,
      slots: slots,
      dataKey: _key,
    );
    // Header and sealed log header in one atomic write: a crash leaves no
    // envelope or a complete one.
    final first = '${header.encode()}\n${_sealLine(id, 0, text)}';
    await _rawWrite(() => raw.create(first));
    _header = header;
    _head = header.encode();
    _sawMac = true;
    _pending = null;
    _nextSeq = 1;
    _size = await _storedSize();
  }

  /// A whole envelope of this vault, in memory: [envelopeHeaderLine] (the
  /// stored first line: same id, same key slots) and [innerLines] sealed
  /// with this vault's key, numbered from 0 (the log header). Ends with a
  /// newline. Writes nothing (F005-S3: bringing in development records).
  String sealEnvelope(String envelopeHeaderLine, List<String> innerLines) {
    final header = EnvelopeHeader.parse(envelopeHeaderLine);
    if (header.vaultId != vaultId) {
      throw const VaultEnvelopeError('ENVELOPE_UNREADABLE');
    }
    if (!_trusts(header)) throw const VaultEnvelopeError(keySlotsChanged);
    final out = StringBuffer('$envelopeHeaderLine\n');
    for (var i = 0; i < innerLines.length; i++) {
      if (innerLines[i].contains('\n')) throw ArgumentError('one line each');
      out.writeln(_sealLine(vaultId, i, innerLines[i]));
    }
    return out.toString();
  }

  /// [innerLines] sealed with this vault's key, numbered from [fromSeq],
  /// one stored line each with its newline, to follow the envelope's
  /// existing lines unchanged. Writes nothing (F005-S4, D-053: bringing
  /// development records into a vault that holds records).
  String sealContinuation(int fromSeq, List<String> innerLines) {
    final out = StringBuffer();
    for (var i = 0; i < innerLines.length; i++) {
      if (innerLines[i].contains('\n')) throw ArgumentError('one line each');
      out.writeln(_sealLine(vaultId, fromSeq + i, innerLines[i]));
    }
    return out.toString();
  }

  String _sealLine(String id, int seq, String line) =>
      _sealWith(_key, id, seq, line);

  static String _sealWith(Uint8List key, String id, int seq, String line) {
    final s = seal(key, _utf8(line), _entryAad(id, seq));
    return jsonEncode({
      's': seq,
      'n': base64Encode(s.nonce),
      'c': base64Encode(s.sealed),
    });
  }

  @override
  Future<void> appendLine(String line) async {
    if (_closed) throw const StorageWriteRefused('VAULT_LOCKED');
    if (line.isEmpty) {
      // Ends a torn last line (log_repository.dart); carries no data.
      await _write('');
      return;
    }
    await _syncIfStale();
    final seq = _nextSeq++;
    try {
      await _write(_sealLine(vaultId, seq, line));
    } catch (_) {
      // Not used yet: a refused write stored nothing, and after an unknown
      // outcome (a flush or close that failed after the bytes landed) the
      // next append learns from storage whether the line is there, so a
      // number whose line might be stored is never reused (review finding)
      // and one that stored nothing leaves no false "removed entry".
      _nextSeq = seq;
      rethrow;
    }
  }

  /// Seals [lines] with consecutive numbers and stores them in one write of
  /// the stored file (I003): all of them land, or none. An empty line ends
  /// a torn last line, as in [appendLine], and takes no number. When the
  /// store cannot batch, the sealed lines go to it as one append. A write
  /// that fails gives its numbers back, as [appendLine] does.
  @override
  Future<void> appendLines(List<String> lines) async {
    if (_closed) throw const StorageWriteRefused('VAULT_LOCKED');
    if (lines.isEmpty) return;
    await _syncIfStale();
    final first = _nextSeq;
    var seq = first;
    final stored = [
      for (final l in lines) l.isEmpty ? '' : _sealLine(vaultId, seq++, l),
    ];
    _nextSeq = seq;
    try {
      await _writeAll(stored);
    } catch (_) {
      _nextSeq = first;
      rethrow;
    }
  }

  Future<void> _writeAll(List<String> stored) async {
    try {
      if (raw case final BatchLogSink store) {
        await _rawWrite(() => store.appendLines(stored));
      } else {
        await _rawWrite(() => raw.appendLine(stored.join('\n')));
      }
    } on StorageWriteRefused {
      rethrow; // nothing was written
    } catch (_) {
      _stale = true;
      rethrow;
    }
    final size = _size;
    if (size != null) {
      _size = size + stored.fold<int>(0, (n, l) => n + l.length + 1);
    }
  }

  /// Appends one stored line and keeps the expected size up to date.
  Future<void> _write(String stored) async {
    try {
      await _rawWrite(() => raw.appendLine(stored));
    } on StorageWriteRefused {
      rethrow; // nothing was written
    } catch (_) {
      _stale = true;
      rethrow;
    }
    // Sealed lines are ASCII, so characters and bytes count the same.
    final size = _size;
    if (size != null) _size = size + stored.length + 1;
  }

  /// Before a number is used: when the stored file may hold lines this
  /// session does not know about (an append whose outcome is unknown, or a
  /// size that differs because a second window of the app wrote to the
  /// same vault), learn the next number from storage. A file that now
  /// holds another vault (set aside and replaced, or restored) is never
  /// appended to: `VAULT_CHANGED`.
  ///
  /// Line 1 is compared too, not only the size (S006, S005 review F-2): a
  /// data-key rotation in another window on a file system without locks
  /// keeps the file's size exactly, but always changes line 1 (fresh salts
  /// and wrapped keys). Then the file is read again, and a file none of
  /// whose entries this session's key opens is refused below, before any
  /// line is sealed under a key the file no longer uses.
  Future<void> _syncIfStale() async {
    final size = await _storedSize();
    if (!_stale && (size == null || size == _size) && !await _headMoved()) {
      return;
    }
    final text = await raw.read();
    if (text == null) throw const StorageWriteRefused('VAULT_MISSING');
    final EnvelopeHeader stored;
    try {
      stored = EnvelopeHeader.parse(_firstLine(text));
    } on Object {
      throw const StorageWriteRefused('VAULT_CHANGED');
    }
    if (stored.vaultId != vaultId) {
      throw const StorageWriteRefused('VAULT_CHANGED');
    }
    final opened = openEnvelopeText(text, _key, vaultId);
    // S005 review F-1: a file none of whose entries opens with this
    // session's key was sealed under another one (a rotation in another
    // window on a file system without locks, or one whose outcome this
    // session does not know). A line sealed under this key would be
    // unreadable there: refused, nothing written.
    if (opened.nextSeq == 0 && opened.unreadable > 0) {
      throw const StorageWriteRefused('VAULT_CHANGED');
    }
    // S007, G-39: the slot list read again must be proven by this key (a
    // slot removed, put back from an older copy, edited or reordered, or
    // the MAC dropped from a vault that had it, is refused).
    if (!_trusts(stored)) throw const StorageWriteRefused(keySlotsChanged);
    if (stored.hasMac) _sawMac = true;
    _nextSeq = max(_nextSeq, opened.nextSeq);
    // S008: a slot wrapped again for a line 1 this session no longer holds
    // is never written into another one.
    if (stored.encode() != _header?.encode()) _rebound = null;
    _header = stored;
    _head = _headOf(text);
    _size = size;
    _stale = false;
  }

  /// Replaces the passphrase slot (after a recovery, or a change). The
  /// recovery slot and every sealed line stay byte for byte; the file is
  /// rewritten atomically, so the old passphrase no longer opens it. Copies
  /// made earlier (backups) still open with the passphrase of their time.
  /// Line 1 is written with the key-slot MAC (S007).
  ///
  /// [rebuildSlots] (S007, G-39): the slot list was not proven at unlock
  /// ([slotsChanged]) and the person chose to rebuild it: line 1 then
  /// holds only the new passphrase slot and the recovery slot this sink
  /// was unlocked with; every other slot is dropped. Without it, a sink
  /// whose slots were not proven writes nothing (`KEY_SLOTS_CHANGED`).
  Future<void> changePassphrase(
    String newPassphrase, {
    required KdfParams Function() newKdf,
    bool rebuildSlots = false,
  }) async {
    if (_slotsChanged && !rebuildSlots) {
      throw const StorageWriteRefused(keySlotsChanged);
    }
    final unlocked = _header!;
    final slot = await KeySlot.wrap(
      KeyKind.passphrase,
      newPassphrase,
      _key,
      unlocked.vaultId,
      derive: _derive,
      kdf: newKdf(),
    );
    // S008: a recovery of a line 1 whose recovery slot is still unbound (an
    // app before S007) writes that slot wrapped again, bound to the MAC, so
    // neither slot opens in a line 1 stripped of it afterwards.
    final rebound = _rebound;
    final header =
        (rebound != null && rebound.kind == KeyKind.recovery
            ? unlocked.withRebound(rebound)
            : null) ??
        unlocked;
    final recovery = header.slot(KeyKind.recovery);
    final updated = rebuildSlots && recovery != null
        ? EnvelopeHeader.sealed(
            vaultId: header.vaultId,
            slots: [slot, recovery],
            dataKey: _key,
          )
        : header.withSlot(slot, _key);
    await _writeHeader(updated);
    _header = updated;
    _head = updated.encode();
    _slotsChanged = false;
    _sawMac = true;
    _rebound = null;
    _size = await _storedSize();
  }

  /// Adds the key-slot MAC to a line 1 written before S007 (envelope
  /// version 1), keeping every other slot and every byte after line 1
  /// exactly as stored (D-064). Runs once the vault is open; writes only
  /// when line 1
  /// as stored is still the one this session was unlocked with, has the
  /// usual shape (one passphrase slot, one recovery slot) and the store
  /// replaces line 1 through a temporary file and one rename, so a crash
  /// leaves the old line 1 or the new one, both of which open. Returns
  /// whether it wrote. Throws what the write throws; the caller keeps the
  /// vault open either way.
  ///
  /// S008 (S007 review F-3): the slot this session was unlocked with, when
  /// line 1 holds it unbound, is written wrapped again bound to the MAC in
  /// the same write ([KeySlot.openSlot] `rebind`: the wrapping key already
  /// derived at unlock, no second key derivation); the other slot stays
  /// byte for byte. A version-2 line 1 whose MAC was added by S007 with
  /// unbound slots is written again for this alone. Afterwards a line 1
  /// with the MAC dropped no longer opens with that secret in any session.
  Future<bool> addKeySlotMac() async {
    if (_closed) throw const StorageWriteRefused('VAULT_LOCKED');
    final header = _header;
    final rebound = _rebound;
    if (header == null || _slotsChanged) return false;
    if (header.hasMac && rebound == null) return false;
    if (!header.usualShape || raw is! FirstLineReplaceable) return false;
    final base = rebound == null ? header : header.withRebound(rebound);
    if (base == null) return false;
    final stored = switch (raw) {
      final FirstLineReadable r => await r.firstLine(),
      _ => switch (await raw.read()) {
        final String t => _headOf(t),
        null => null,
      },
    };
    if (stored == null || stored != _head) return false;
    final updated = base.sealedWith(_key);
    try {
      await _writeHeader(updated);
      _header = updated;
      _head = updated.encode();
      _sawMac = true;
      _rebound = null;
    } finally {
      // The size changed: the next append reads the file again.
      _stale = true;
    }
    return true;
  }

  /// Changes the passphrase of this open vault (S001, G-33 first slice):
  /// [current] must open the passphrase slot stored in the file now and
  /// give this session's data key; then the same data key is wrapped under
  /// [next] in that slot. The recovery slot and every sealed line stay byte
  /// for byte. Records are not re-encrypted (no key rotation), so copies
  /// and backups made earlier still open with the old passphrase.
  ///
  /// Throws [CryptoFailure] `NOT_AUTHENTIC` when [current] is wrong,
  /// [VaultEnvelopeError] `NO_SUCH_KEY` when the file has no passphrase
  /// slot, [StorageWriteRefused] `VAULT_CHANGED` / `VAULT_MISSING` when the
  /// stored file is no longer this vault, or `VAULT_LOCKED` after [close];
  /// in each of these cases nothing is written. Line 1 is replaced in one
  /// atomic step (temp file and rename): a crash leaves a file that opens
  /// with [current] or with [next], never neither.
  Future<void> replacePassphrase({
    required String current,
    required String next,
    required KdfParams Function() newKdf,
    KeyWork keyWork = _keyWorkInline,
  }) async {
    if (_closed) throw const StorageWriteRefused('VAULT_LOCKED');
    final text = await raw.read();
    if (text == null || text.trim().isEmpty) {
      throw const StorageWriteRefused('VAULT_MISSING');
    }
    final EnvelopeHeader stored;
    try {
      stored = EnvelopeHeader.parse(_firstLine(text));
    } on Object {
      throw const StorageWriteRefused('VAULT_CHANGED');
    }
    if (stored.vaultId != vaultId) {
      throw const StorageWriteRefused('VAULT_CHANGED');
    }
    final slot = stored.slot(KeyKind.passphrase);
    if (slot == null) throw const VaultEnvelopeError('NO_SUCH_KEY');
    // Both derivations are processor work, never counted as a wait for
    // the disk ([keyWork]); the read above and the write below are.
    final opened = await keyWork(
      () => slot.openSlot(current, vaultId, _derive),
    );
    try {
      // The stored slot must hold this session's key: a slot from another
      // key is never replaced by one wrapping this key.
      if (!_sameBytes(opened.key, _key)) {
        throw const StorageWriteRefused('VAULT_CHANGED');
      }
    } finally {
      opened.key.fillRange(0, opened.key.length, 0);
    }
    // S007: the other slots are kept only when the set is proven.
    _checkSlots(stored, bound: opened.bound);
    // S007 review: a version-1 list of another shape than the one every app
    // writes (one passphrase slot, one recovery slot) is never sealed under
    // a MAC here: it would then vouch for a list cut down outside the app
    // (a recovery slot removed), as the migration at unlock refuses to. A
    // rotation (both slots written anew) or a recovery that rebuilds the
    // list is the way on.
    if (!stored.hasMac && !stored.usualShape) {
      throw const StorageWriteRefused(keySlotsChanged);
    }
    final replacement = await keyWork(
      () => KeySlot.wrap(
        KeyKind.passphrase,
        next,
        _key,
        vaultId,
        derive: _derive,
        kdf: newKdf(),
      ),
    );
    // The slots as stored now: the recovery slot is kept as it is.
    final updated = stored.withSlot(replacement, _key);
    try {
      await _writeHeader(updated);
      _header = updated;
      _sawMac = true;
      // S008: line 1 is no longer the one the unlock wrapped a slot for.
      _rebound = null;
    } finally {
      // Whatever happened, the next append reads the file again (its size
      // and next sequence number) before it numbers a line.
      _stale = true;
    }
  }

  /// Checks [current] against the passphrase slot stored in the file now:
  /// it must give this session's key (S005, before a new recovery key is
  /// shown). Writes nothing. Throws as [replacePassphrase] does before it
  /// writes.
  Future<void> checkPassphrase(
    String current, {
    KeyWork keyWork = _keyWorkInline,
  }) async {
    if (_closed) throw const StorageWriteRefused('VAULT_LOCKED');
    final text = await raw.read();
    if (text == null || text.trim().isEmpty) {
      throw const StorageWriteRefused('VAULT_MISSING');
    }
    final EnvelopeHeader stored;
    try {
      stored = EnvelopeHeader.parse(_firstLine(text));
    } on Object {
      throw const StorageWriteRefused('VAULT_CHANGED');
    }
    if (stored.vaultId != vaultId) {
      throw const StorageWriteRefused('VAULT_CHANGED');
    }
    final slot = stored.slot(KeyKind.passphrase);
    if (slot == null) throw const VaultEnvelopeError('NO_SUCH_KEY');
    final opened = await keyWork(
      () => slot.openSlot(current, vaultId, _derive),
    );
    try {
      if (!_sameBytes(opened.key, _key)) {
        throw const StorageWriteRefused('VAULT_CHANGED');
      }
    } finally {
      opened.key.fillRange(0, opened.key.length, 0);
    }
    _checkSlots(stored, bound: opened.bound);
  }

  /// Tests only (S006, S005 review M8): handed each temporary key copy a
  /// data-key rotation makes (the key unwrapped to check the passphrase,
  /// the new key, the keys unwrapped while checking the new file), right
  /// when it is made, so a test can see that every one is zeroed by the
  /// time the rotation ends. Never set by the app, and called only inside
  /// an `assert` (S007, S006 review F-1), so release builds, which drop
  /// asserts, never hand a key to it.
  void Function(Uint8List copy)? debugKeyCopy;

  void _debugKeyCopy(Uint8List copy) {
    assert(() {
      debugKeyCopy?.call(copy);
      return true;
    }());
  }

  /// Set while a data-key rotation writes and replaces the stored file
  /// (S005); [readBoth] waits for it.
  Completer<void>? _switching;

  /// Seals every entry of this open vault again under a new random data key
  /// (S005, G-33 second slice). [current] must open the passphrase slot
  /// stored in the file now and give this session's key (as in
  /// [replacePassphrase]); the new key is then wrapped under [current]
  /// (the passphrase does not change) and under [recoveryKey], a new
  /// recovery key the person has just written down and confirmed: the old
  /// recovery slot wraps the old key and cannot be rewrapped without the
  /// old recovery key, which the app never keeps.
  ///
  /// Every entry is opened with the old key and sealed again with the new
  /// one under its own sequence number; the vault id stays. The new file is
  /// written beside the log, read back from the disk and checked (both new
  /// slots open to the new key; every entry opens to exactly the text it
  /// held before, none missing), and only then put in place by one rename,
  /// while the log still holds exactly the text that was read. A crash at
  /// any step leaves the old file (old key: the passphrase and the old
  /// recovery key open it) or the new one (the passphrase and the new
  /// recovery key), never neither; a leftover new file is a temporary file
  /// of the log, removed when the vault opens. Nothing is ever written in
  /// plaintext. Once the file is replaced, this session's key becomes the
  /// new one; the old one is overwritten with zeros.
  ///
  /// Refused, with nothing written: [CryptoFailure] `NOT_AUTHENTIC` (wrong
  /// [current]); [RecoveryKeyFormatError]; [VaultEnvelopeError]
  /// `NO_SUCH_KEY`; [StorageWriteRefused] `VAULT_CHANGED`, `VAULT_MISSING`
  /// or `VAULT_LOCKED`; [KeyRotationRefused] `VAULT_NOT_WHOLE`,
  /// `KEY_ROTATION_UNSUPPORTED` or `ROTATION_NOT_VERIFIED`. Runs inside the
  /// repository's write queue ([EncryptedVault.rotateKeyOf]).
  ///
  /// [at] is called at each [KeyRotationStep]; tests stop there to stand in
  /// for a crash.
  Future<void> rotateDataKey({
    required String current,
    required String recoveryKey,
    required KdfParams Function() newKdf,
    KeyWork keyWork = _keyWorkInline,
    Future<void> Function(KeyRotationStep step)? at,
  }) async {
    if (_closed) throw const StorageWriteRefused('VAULT_LOCKED');
    final store = switch (raw) {
      final VerifiedReplaceable s => s,
      _ => throw const KeyRotationRefused('KEY_ROTATION_UNSUPPORTED'),
    };
    final recovery = canonicalSecret(KeyKind.recovery, recoveryKey);
    final text = await raw.read();
    if (text == null || text.trim().isEmpty) {
      throw const StorageWriteRefused('VAULT_MISSING');
    }
    final EnvelopeHeader stored;
    try {
      stored = EnvelopeHeader.parse(_firstLine(text));
    } on Object {
      throw const StorageWriteRefused('VAULT_CHANGED');
    }
    if (stored.vaultId != vaultId) {
      throw const StorageWriteRefused('VAULT_CHANGED');
    }
    final slot = stored.slot(KeyKind.passphrase);
    if (slot == null) throw const VaultEnvelopeError('NO_SUCH_KEY');
    final opened = await keyWork(
      () => slot.openSlot(current, vaultId, _derive),
    );
    _debugKeyCopy(opened.key);
    try {
      if (!_sameBytes(opened.key, _key)) {
        throw const StorageWriteRefused('VAULT_CHANGED');
      }
    } finally {
      opened.key.fillRange(0, opened.key.length, 0);
    }
    // S007: a rotation starts only from a slot list this key proves.
    _checkSlots(stored, bound: opened.bound);
    // Opening and sealing are processor work, never a wait for the disk.
    final before = await keyWork(
      () async => openEnvelopeText(text, _key, vaultId),
    );
    if (before.unknown > 0) throw const KeyRotationRefused('VAULT_NOT_WHOLE');
    final entries = _entriesOf(before.inner);
    final fresh = randomBytes(32);
    _debugKeyCopy(fresh);
    final switching = _switching = Completer<void>();
    try {
      final header = EnvelopeHeader.sealed(
        vaultId: vaultId,
        dataKey: fresh,
        slots: [
          await keyWork(
            () => KeySlot.wrap(
              KeyKind.passphrase,
              current,
              fresh,
              vaultId,
              derive: _derive,
              kdf: newKdf(),
            ),
          ),
          await keyWork(
            () => KeySlot.wrap(
              KeyKind.recovery,
              recovery,
              fresh,
              vaultId,
              derive: _derive,
              kdf: newKdf(),
            ),
          ),
        ],
      );
      final next = await keyWork(() async {
        final out = StringBuffer('${header.encode()}\n');
        for (var i = 0; i < entries.length; i++) {
          out.writeln(_sealWith(fresh, vaultId, i, entries[i]));
        }
        return out.toString();
      });
      await at?.call(KeyRotationStep.beforeWrite);
      var replaced = false;
      void adopt() {
        replaced = true;
        // A sink closed meanwhile (the app lock) keeps no key at all.
        if (_closed) return;
        _dataKey.setAll(0, fresh);
        _header = header;
        _sawMac = true;
        _rebound = null;
        _nextSeq = entries.length;
      }

      try {
        await _rawWrite(
          () => store.replaceVerified(
            expected: text,
            text: next,
            verify: (staged) async {
              await at?.call(KeyRotationStep.afterWrite);
              await keyWork(
                () => _checkRotated(staged, fresh, current, recovery, entries),
              );
              await at?.call(KeyRotationStep.afterVerify);
            },
            onReplaced: adopt,
          ),
        );
      } catch (_) {
        // S005 review F-1: a write reported as failed may still have put the
        // new file in place. Its first line (fresh salts and nonces) is
        // unique to this rotation: when the log starts with it, the file
        // that was checked is in place and the session takes the new key.
        // Otherwise the error stands; a later append still refuses a file
        // this session's key opens nothing of ([_syncIfStale]).
        if (replaced || !await _storedHeaderIs(header.encode())) rethrow;
        adopt();
      }
      await at?.call(KeyRotationStep.afterRename);
    } finally {
      fresh.fillRange(0, fresh.length, 0);
      // The next append reads the file again (its size and next number).
      _stale = true;
      _switching = null;
      switching.complete();
    }
  }

  /// True when the stored file starts with [line] (never throws).
  Future<bool> _storedHeaderIs(String line) async {
    try {
      final text = await raw.read();
      return text != null && text.trim().isNotEmpty && _firstLine(text) == line;
    } on Object {
      return false;
    }
  }

  /// The logical lines of [inner], without the final newline.
  static List<String> _entriesOf(String inner) {
    final lines = inner.split('\n');
    if (lines.isNotEmpty && lines.last.isEmpty) lines.removeLast();
    return lines;
  }

  /// Throws `ROTATION_NOT_VERIFIED` unless [staged] (the new file as read
  /// back from the disk) is this vault with both slots opening to [fresh]
  /// and exactly [entries], in order, none unreadable or missing.
  Future<void> _checkRotated(
    String staged,
    Uint8List fresh,
    String current,
    String recovery,
    List<String> entries,
  ) async {
    const notVerified = KeyRotationRefused('ROTATION_NOT_VERIFIED');
    final EnvelopeHeader header;
    try {
      header = EnvelopeHeader.parse(_firstLine(staged));
    } on Object {
      throw notVerified;
    }
    if (header.vaultId != vaultId || !header.hasMac) throw notVerified;
    for (final (kind, secret) in [
      (KeyKind.passphrase, current),
      (KeyKind.recovery, recovery),
    ]) {
      final slot = header.slot(kind);
      if (slot == null) throw notVerified;
      final Uint8List key;
      try {
        key = await slot.unwrap(secret, vaultId, _derive);
      } on Object {
        throw notVerified;
      }
      _debugKeyCopy(key);
      final same = _sameBytes(key, fresh);
      key.fillRange(0, key.length, 0);
      if (!same) throw notVerified;
    }
    // S007: the new line 1 proves its slot list under the new key.
    if (!header.proves(fresh, bound: true)) throw notVerified;
    final opened = openEnvelopeText(staged, fresh, vaultId);
    final got = _entriesOf(opened.inner);
    if (opened.unknown != 0 ||
        opened.nextSeq != entries.length ||
        got.length != entries.length) {
      throw notVerified;
    }
    for (var i = 0; i < got.length; i++) {
      if (got[i] != entries[i]) throw notVerified;
    }
  }

  /// Writes [updated] as line 1 in one atomic step where the store allows
  /// it; every byte after line 1 is kept.
  Future<void> _writeHeader(EnvelopeHeader updated) =>
      _rawWrite(() => _writeHeaderNow(updated));

  Future<void> _writeHeaderNow(EnvelopeHeader updated) async {
    final store = raw;
    if (store is FirstLineReplaceable) {
      // Byte for byte after line 1: a damaged line keeps its exact bytes
      // (review finding: rewriting decoded text destroyed them).
      await (store as FirstLineReplaceable).replaceFirstLine(updated.encode());
    } else {
      final text = (await raw.read())!;
      final cut = text.indexOf('\n');
      var rest = cut < 0 ? '' : text.substring(cut + 1);
      if (rest.endsWith('\n')) rest = rest.substring(0, rest.length - 1);
      await raw.create(
        rest.isEmpty ? updated.encode() : '${updated.encode()}\n$rest',
      );
    }
  }
}

/// Compares two keys in a time that does not depend on where they differ.
bool _sameBytes(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}
