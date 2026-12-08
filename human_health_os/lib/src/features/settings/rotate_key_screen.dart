/// Rotate the data key while the vault is open (S002, G-33 second slice,
/// D-062). Three steps: the current passphrase (checked against the stored
/// slot before anything else), a new recovery key shown once, then two of
/// its groups typed back (as at first setup, G-38). Only then is every
/// record sealed again under a new key; the passphrase stays, the new
/// recovery key replaces the old one for this vault. Backups and copies
/// made before still open with the old passphrase and the old recovery
/// key (said before and after).
///
/// The typed passphrase and the new recovery key live only in this page's
/// state; both are dropped after success and when the page closes. Nothing
/// about them is logged (only the event and an error code, master §37).
/// No judging colours: every line uses the ordinary text colours.
library;

import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/redact.dart';
import '../../data/crypto/recovery_key.dart';
import '../../data/crypto/vault_crypto.dart' show CryptoFailure;
import '../../data/local/encrypted_vault.dart';
import '../../data/local/vault_envelope.dart' show KeyRotationRefused;
import '../../domain/ports/health_repository.dart'
    show StorageWriteRefused, StorageWriteState, StorageWriteWatch;
import '../../l10n/strings.dart';
import '../../presentation/theme/spacing.dart';
import '../../presentation/widgets/sheet_parts.dart' show InViewWhenShown;
import '../../presentation/widgets/whole_label_field.dart';
import '../../presentation/widgets/whole_words.dart';
import '../vault/vault_gate_screen.dart' show groupMatches, pickConfirmGroups;

class RotateKeyScreen extends StatefulWidget {
  const RotateKeyScreen({
    super.key,
    required this.rotation,
    this.watch,
    this.random,
  });

  /// The open vault's rotation ([OpenedVault.rotateKey]).
  final KeyRotation rotation;

  /// The session's writes (U052): while a key is derived it says so.
  final StorageWriteWatch? watch;

  /// Picks the recovery key groups to type back; a secure source when null
  /// (tests pass a seeded one).
  final Random? random;

  @override
  State<RotateKeyScreen> createState() => _RotateKeyState();
}

enum _Step { passphrase, key, confirm, done }

class _RotateKeyState extends State<RotateKeyScreen> {
  final _current = TextEditingController();
  final _group1 = TextEditingController();
  final _group2 = TextEditingController();
  final _currentFocus = FocusNode();
  final _group1Focus = FocusNode();
  final _group2Focus = FocusNode();
  late final Random _random = widget.random ?? Random.secure();

  _Step _step = _Step.passphrase;
  bool _obscure = true;
  bool _busy = false;

  /// Held only between the passphrase check and the rotation.
  String? _recoveryKey;
  (int, int)? _groups;

  String? _fieldError;
  String? _groupError1;
  String? _groupError2;
  String? _general;
  int _answers = 0;

  @override
  void initState() {
    super.initState();
    widget.watch?.addListener(_watched);
  }

  @override
  void didUpdateWidget(RotateKeyScreen old) {
    super.didUpdateWidget(old);
    if (!identical(old.watch, widget.watch)) {
      old.watch?.removeListener(_watched);
      widget.watch?.addListener(_watched);
    }
  }

  void _watched() {
    if (mounted && _busy) setState(() {});
  }

  @override
  void dispose() {
    widget.watch?.removeListener(_watched);
    _forget();
    for (final c in [_current, _group1, _group2]) {
      c.dispose();
    }
    for (final f in [_currentFocus, _group1Focus, _group2Focus]) {
      f.dispose();
    }
    super.dispose();
  }

  /// Drops every secret this page holds.
  void _forget() {
    _current.clear();
    _group1.clear();
    _group2.clear();
    _recoveryKey = null;
    _groups = null;
  }

  void _sayGeneral(String message) {
    _general = message;
    _answers++;
  }

  Future<void> _check() async {
    if (_busy) return;
    final s = S.of(context);
    if (_current.text.isEmpty) {
      setState(() {
        _fieldError = s.changePassCurrentEmpty;
        _general = null;
      });
      _currentFocus.requestFocus();
      return;
    }
    setState(() {
      _busy = true;
      _fieldError = null;
      _general = null;
    });
    try {
      await widget.rotation.check(_current.text);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _recoveryKey = newRecoveryKey();
        _groups = pickConfirmGroups(_random);
        _step = _Step.key;
      });
      return;
    } on CryptoFailure catch (e) {
      logEvent('vault_key_rotation_failed', error: e);
      if (e.code == 'NOT_AUTHENTIC') {
        _current.clear();
        _fieldError = s.changePassWrongCurrent;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _currentFocus.requestFocus();
        });
      } else {
        _sayGeneral(s.rotateKeyRefused(e.code));
      }
    } catch (e) {
      // A check writes nothing: every other failure is a refusal.
      logEvent('vault_key_rotation_failed', error: e);
      _sayGeneral(s.rotateKeyRefused(errorCode(e) ?? e.runtimeType.toString()));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _rotate() async {
    if (_busy) return;
    final s = S.of(context);
    final key = _recoveryKey!;
    final (a, b) = _groups!;
    String? check(int n, String typed) => typed.trim().isEmpty
        ? s.confirmGroupEmpty(n)
        : (groupMatches(key, n, typed) ? null : s.confirmGroupWrong(n));
    final e1 = check(a, _group1.text);
    final e2 = check(b, _group2.text);
    if (e1 != null || e2 != null) {
      setState(() {
        _groupError1 = e1;
        _groupError2 = e2;
        _sayGeneral(s.confirmKeySummary);
      });
      (e1 != null ? _group1Focus : _group2Focus).requestFocus();
      return;
    }
    setState(() {
      _busy = true;
      _groupError1 = null;
      _groupError2 = null;
      _general = null;
    });
    try {
      await widget.rotation.rotate(current: _current.text, recoveryKey: key);
      logEvent('vault_key_rotated');
      _forget();
      if (mounted) {
        setState(() {
          _busy = false;
          _step = _Step.done;
        });
      }
      return;
    } on CryptoFailure catch (e) {
      // The passphrase changed since the check (another window): nothing
      // was written; start again from the passphrase.
      logEvent('vault_key_rotation_failed', error: e);
      _forget();
      _step = _Step.passphrase;
      _fieldError = e.code == 'NOT_AUTHENTIC' ? s.changePassWrongCurrent : null;
      if (_fieldError == null) _sayGeneral(s.rotateKeyRefused(e.code));
    } on KeyRotationRefused catch (e) {
      logEvent('vault_key_rotation_failed', error: e);
      _sayGeneral(s.rotateKeyRefused(e.code));
    } on StorageWriteRefused catch (e) {
      // Refused before the file was replaced: the old key still opens it.
      logEvent('vault_key_rotation_failed', error: e);
      _sayGeneral(s.rotateKeyRefused(e.code));
    } catch (e) {
      // An outcome not known (a write that did not report back): the
      // vault opens with the passphrase and one of the two recovery keys.
      logEvent('vault_key_rotation_failed', error: e);
      _sayGeneral(s.rotateKeyFailed(errorCode(e) ?? e.runtimeType.toString()));
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _title(String text, TextTheme theme, String key) => Semantics(
    header: true,
    child: WholeWordText(text, key: ValueKey(key), style: theme.titleMedium),
  );

  Widget _primary(String label, String key, VoidCallback onPressed) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: FilledButton(
      key: ValueKey(key),
      onPressed: _busy ? null : onPressed,
      child: Text(label, textAlign: TextAlign.center),
    ),
  );

  Widget _secondary(String label, String key, VoidCallback onPressed) =>
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: TextButton(
          key: ValueKey(key),
          onPressed: _busy ? null : onPressed,
          child: Text(label, textAlign: TextAlign.center),
        ),
      );

  /// The line not tied to a field: plain text colour, read out once.
  List<Widget> _generalLine(TextTheme text) => [
    if (_general != null)
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: InViewWhenShown(
          message: _general!,
          attempt: _answers,
          child: Semantics(
            liveRegion: true,
            child: Text(
              _general!,
              key: const ValueKey('rk-message'),
              style: text.bodyMedium,
            ),
          ),
        ),
      ),
  ];

  List<Widget> _working(S s, TextTheme text) => [
    if (_busy) ...[
      const SizedBox(height: 16),
      const LinearProgressIndicator(),
      const SizedBox(height: 8),
      Semantics(
        liveRegion: true,
        child: Text(
          switch (_step) {
            _Step.passphrase => s.rotateKeyChecking,
            _ when widget.watch?.value == StorageWriteState.preparingKey =>
              s.rotateKeyPreparing,
            _ => s.rotateKeyWorking,
          },
          key: const ValueKey('rk-working'),
          style: text.bodySmall,
        ),
      ),
    ],
  ];

  List<Widget> _passphrase(S s, TextTheme text) => [
    WholeWordText(
      s.rotateKeyIntro,
      key: const ValueKey('rk-intro'),
      style: text.bodyLarge,
    ),
    Padding(
      padding: const EdgeInsets.only(top: 12),
      child: WholeLabelField(
        label: s.currentPassphrase,
        reserve: 48,
        field: (labelText) => TextField(
          key: const ValueKey('rk-current'),
          controller: _current,
          focusNode: _currentFocus,
          readOnly: _busy,
          obscureText: _obscure,
          enableSuggestions: false,
          autocorrect: false,
          keyboardType: TextInputType.visiblePassword,
          autofillHints: const [AutofillHints.password],
          textInputAction: TextInputAction.done,
          onChanged: (_) {
            if (_fieldError != null) setState(() => _fieldError = null);
          },
          onSubmitted: (_) => _check(),
          decoration: InputDecoration(
            labelText: labelText,
            border: const OutlineInputBorder(),
            errorText: _fieldError,
            errorMaxLines: 20,
            suffixIcon: IconButton(
              key: const ValueKey('rk-current-show'),
              tooltip: s.showPassphrase,
              icon: Icon(
                _obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
        ),
      ),
    ),
    ..._generalLine(text),
    _primary(s.gateContinue, 'rk-continue', _check),
    ..._working(s, text),
  ];

  List<Widget> _showKey(S s, TextTheme text) => [
    _title(s.rotateKeyNewTitle, text, 'rk-key-title'),
    const SizedBox(height: 8),
    WholeWordText(
      s.rotateKeyNewBody,
      key: const ValueKey('rk-key-body'),
      style: text.bodyLarge,
    ),
    const SizedBox(height: 16),
    SelectableText(
      _recoveryKey ?? '',
      key: const ValueKey('rk-recovery-key'),
      style: text.titleMedium?.copyWith(
        fontFamily: 'monospace',
        letterSpacing: 1.2,
      ),
    ),
    _primary(
      s.recoveryKeyWrittenContinue,
      'rk-key-written',
      () => setState(() {
        _general = null;
        _step = _Step.confirm;
      }),
    ),
    _secondary(
      s.gateBack,
      'rk-back',
      () => setState(() {
        // Back to the start: this key is never used.
        _forget();
        _general = null;
        _step = _Step.passphrase;
      }),
    ),
  ];

  Widget _groupField(
    S s,
    int n,
    TextEditingController c,
    FocusNode focus,
    String? error,
    void Function() clearError, {
    required bool last,
  }) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: WholeLabelField(
      label: s.confirmGroupLabel(n),
      field: (labelText) => TextField(
        key: ValueKey('rk-confirm-group-$n'),
        controller: c,
        focusNode: focus,
        readOnly: _busy,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: TextInputType.visiblePassword,
        textCapitalization: TextCapitalization.characters,
        textInputAction: last ? TextInputAction.done : TextInputAction.next,
        onChanged: (_) {
          if (error != null) setState(clearError);
        },
        onSubmitted: (_) => last ? _rotate() : _group2Focus.requestFocus(),
        decoration: InputDecoration(
          labelText: labelText,
          helperText: s.confirmGroupHint,
          helperMaxLines: 20,
          errorText: error,
          errorMaxLines: 20,
          border: const OutlineInputBorder(),
        ),
      ),
    ),
  );

  List<Widget> _confirm(S s, TextTheme text) {
    final (a, b) = _groups!;
    return [
      _title(s.confirmKeyTitle, text, 'rk-confirm-title'),
      const SizedBox(height: 8),
      WholeWordText(s.confirmKeyBody(a, b), style: text.bodyLarge),
      _groupField(
        s,
        a,
        _group1,
        _group1Focus,
        _groupError1,
        () => _groupError1 = null,
        last: false,
      ),
      _groupField(
        s,
        b,
        _group2,
        _group2Focus,
        _groupError2,
        () => _groupError2 = null,
        last: true,
      ),
      ..._generalLine(text),
      _primary(s.rotateKeyButton, 'rk-rotate', _rotate),
      _secondary(
        s.showKeyAgain,
        'rk-show-key-again',
        () => setState(() {
          _general = null;
          _step = _Step.key;
        }),
      ),
      ..._working(s, text),
    ];
  }

  List<Widget> _done(S s, TextTheme text) {
    final scheme = Theme.of(context).colorScheme;
    return [
      Semantics(
        liveRegion: true,
        container: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Icon(Icons.key_outlined, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _title(s.rotateKeyDoneTitle, text, 'rk-done-title'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      WholeWordText(
        s.rotateKeyDoneBody,
        key: const ValueKey('rk-done-body'),
        style: text.bodyLarge,
      ),
      const SizedBox(height: 12),
      WholeWordText(
        s.rotateKeyOlderCopies,
        key: const ValueKey('rk-older-copies'),
        style: text.bodyLarge,
      ),
      _primary(
        s.changePassDone,
        'rk-done',
        () => Navigator.of(context).maybePop(),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(s.rotateKeyTitle),
        ),
      ),
      body: ReadingWidth.builder(
        builder: (context) => ListView(
          key: const ValueKey('screen-rotate-key'),
          padding: readingPadding(context, const EdgeInsets.all(16)),
          children: switch (_step) {
            _Step.passphrase => _passphrase(s, text),
            _Step.key => _showKey(s, text),
            _Step.confirm => _confirm(s, text),
            _Step.done => _done(s, text),
          },
        ),
      ),
    );
  }
}
