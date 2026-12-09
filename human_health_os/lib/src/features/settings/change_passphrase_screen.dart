/// Change the passphrase while the vault is open (S001, G-33 first slice).
/// The current passphrase is checked against the vault's passphrase slot;
/// the same data key is then wrapped under the new one. The recovery key
/// keeps working; records are not re-encrypted, so copies and backups made
/// earlier still open with the old passphrase (said plainly after success).
///
/// The rule for a new passphrase is the one of first setup and recovery
/// ([passphraseLongEnough]). Typed passphrases live only in the fields and
/// are cleared after success and when the page closes; nothing about them
/// is logged (only the event and an error code, master §37).
library;

import 'package:flutter/material.dart';

import '../../core/redact.dart';
import '../../data/crypto/vault_crypto.dart' show CryptoFailure;
import '../../data/local/encrypted_vault.dart';
import '../../data/local/vault_envelope.dart' show keySlotsChanged;
import '../../domain/ports/health_repository.dart'
    show StorageWriteRefused, StorageWriteState, StorageWriteWatch;
import '../../l10n/strings.dart';
import '../../presentation/theme/spacing.dart';
import '../../presentation/widgets/sheet_parts.dart' show InViewWhenShown;
import '../../presentation/widgets/whole_label_field.dart';
import '../../presentation/widgets/whole_words.dart';

class ChangePassphraseScreen extends StatefulWidget {
  const ChangePassphraseScreen({super.key, required this.change, this.watch});

  /// The open vault's change ([OpenedVault.changePassphrase]).
  final PassphraseChanger change;

  /// The session's writes (U052): while the change derives a key it says
  /// so ("Preparing the new passphrase…"), never that the disk is slow.
  final StorageWriteWatch? watch;

  @override
  State<ChangePassphraseScreen> createState() => _ChangePassphraseState();
}

enum _Field { current, next, repeat }

class _ChangePassphraseState extends State<ChangePassphraseScreen> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _repeat = TextEditingController();
  final _focus = {for (final f in _Field.values) f: FocusNode()};

  bool _obscure = true;
  bool _busy = false;
  bool _done = false;

  /// The error shown under one field, and one not tied to a field.
  _Field? _errorAt;
  String? _error;
  String? _general;

  /// The line not tied to a field is a way on, not an error: plain text
  /// colour (S008, a key list the change cannot keep).
  bool _generalPlain = false;

  /// Answers on the line not tied to a field so far
  /// ([InViewWhenShown.attempt], U056): a change refused before the next
  /// frame (the session stopped writing) leaves the line in place, so the
  /// same words again were silent, and nothing brought the line into view.
  int _answers = 0;

  @override
  void initState() {
    super.initState();
    widget.watch?.addListener(_watched);
  }

  @override
  void didUpdateWidget(ChangePassphraseScreen old) {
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
    _clear();
    _current.dispose();
    _next.dispose();
    _repeat.dispose();
    for (final f in _focus.values) {
      f.dispose();
    }
    super.dispose();
  }

  void _clear() {
    _current.clear();
    _next.clear();
    _repeat.clear();
  }

  /// A refusal before anything was written. `KEY_SLOTS_CHANGED` says what
  /// helps (rotating the key) in the page's own text colour (S008).
  void _refused(S s, String code) {
    _general = s.changePassRefused(code);
    _generalPlain = code == keySlotsChanged;
    _answers++;
  }

  void _show(_Field at, String message) {
    setState(() {
      _errorAt = at;
      _error = message;
      _general = null;
    });
    _focus[at]!.requestFocus();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final s = S.of(context);
    final current = _current.text;
    final next = _next.text;
    // The checks of first setup and recovery, in the order a person meets
    // the fields: the current one, the new one, its repetition.
    if (current.isEmpty) {
      return _show(_Field.current, s.changePassCurrentEmpty);
    }
    if (!passphraseLongEnough(next)) {
      return _show(_Field.next, s.passphraseTooShort(minPassphraseLength));
    }
    if (next != _repeat.text) {
      return _show(_Field.repeat, s.changePassNewDiffer);
    }
    if (next == current) return _show(_Field.next, s.changePassSame);
    setState(() {
      _busy = true;
      _errorAt = null;
      _error = null;
      _general = null;
    });
    try {
      await widget.change(current: current, next: next);
      logEvent('vault_passphrase_changed');
      _clear();
      if (mounted) {
        setState(() {
          _busy = false;
          _done = true;
        });
      }
      return;
    } on CryptoFailure catch (e) {
      logEvent('vault_passphrase_change_failed', error: e);
      if (e.code == 'NOT_AUTHENTIC') {
        _current.clear();
        _errorAt = _Field.current;
        _error = s.changePassWrongCurrent;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _focus[_Field.current]!.requestFocus();
        });
      } else {
        _refused(s, e.code);
      }
    } on PassphraseChangeRefused catch (e) {
      // Checked above already; kept for a rule the vault applies itself.
      logEvent('vault_passphrase_change_failed', error: e);
      if (e.code == 'PASSPHRASE_UNCHANGED') {
        _errorAt = _Field.next;
        _error = s.changePassSame;
      } else {
        _errorAt = _Field.next;
        _error = s.passphraseTooShort(minPassphraseLength);
      }
    } on StorageWriteRefused catch (e) {
      // Refused before anything was written (the session stopped writing,
      // or the stored file is no longer this vault).
      logEvent('vault_passphrase_change_failed', error: e);
      _refused(s, e.code);
    } catch (e) {
      // A write whose outcome is not known: the file opens with one of the
      // two passphrases (line 1 is replaced in one step).
      logEvent('vault_passphrase_change_failed', error: e);
      _general = s.changePassFailed(errorCode(e) ?? e.runtimeType.toString());
      _generalPlain = false;
      _answers++;
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _field(
    _Field which,
    TextEditingController c,
    String label, {
    required String key,
    bool newSecret = false,
    bool toggle = false,
    String? helper,
  }) {
    final s = S.of(context);
    final last = which == _Field.repeat;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: WholeLabelField(
        label: label,
        reserve: toggle ? 48 : 0,
        field: (labelText) => TextField(
          key: ValueKey(key),
          controller: c,
          focusNode: _focus[which],
          // Read-only (not disabled) while a key is derived: the field
          // keeps its focus.
          readOnly: _busy,
          obscureText: _obscure,
          enableSuggestions: false,
          autocorrect: false,
          keyboardType: TextInputType.visiblePassword,
          autofillHints: [
            newSecret ? AutofillHints.newPassword : AutofillHints.password,
          ],
          textInputAction: last ? TextInputAction.done : TextInputAction.next,
          onChanged: (_) {
            if (_errorAt == which) {
              setState(() {
                _errorAt = null;
                _error = null;
              });
            }
          },
          onSubmitted: (_) => last
              ? _submit()
              : _focus[_Field.values[which.index + 1]]!.requestFocus(),
          decoration: InputDecoration(
            labelText: labelText,
            border: const OutlineInputBorder(),
            helperText: helper,
            helperMaxLines: 20,
            errorText: _errorAt == which ? _error : null,
            suffixIcon: toggle
                ? IconButton(
                    key: ValueKey('$key-show'),
                    tooltip: s.showPassphrase,
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  )
                : null,
          ),
        ),
      ),
    );
  }

  List<Widget> _form(S s, TextTheme text) => [
    WholeWordText(s.changePassIntro, style: text.bodyLarge),
    _field(
      _Field.current,
      _current,
      s.currentPassphrase,
      key: 'cp-current',
      toggle: true,
    ),
    _field(
      _Field.next,
      _next,
      s.newPassphrase,
      key: 'cp-new',
      newSecret: true,
      helper: s.passphraseHint(minPassphraseLength),
    ),
    _field(
      _Field.repeat,
      _repeat,
      s.newPassphraseRepeat,
      key: 'cp-repeat',
      newSecret: true,
    ),
    if (_general != null)
      Padding(
        padding: const EdgeInsets.only(top: 12),
        // Brought into view; the same words again said once more (U056).
        child: InViewWhenShown(
          message: _general!,
          attempt: _answers,
          child: Semantics(
            liveRegion: true,
            child: Text(
              _general!,
              key: const ValueKey('cp-error'),
              style: _generalPlain
                  ? text.bodyMedium
                  : text.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
            ),
          ),
        ),
      ),
    Padding(
      padding: const EdgeInsets.only(top: 16),
      child: FilledButton(
        key: const ValueKey('cp-submit'),
        onPressed: _busy ? null : _submit,
        child: Text(s.changePassButton, textAlign: TextAlign.center),
      ),
    ),
    if (_busy) ...[
      const SizedBox(height: 16),
      const LinearProgressIndicator(),
      const SizedBox(height: 8),
      // Which step runs (U052): a key being derived is the processor's
      // work, so nothing here or above the page blames the disk for it.
      Semantics(
        liveRegion: true,
        child: Text(
          widget.watch?.value == StorageWriteState.preparingKey
              ? s.changePassPreparing
              : s.changePassWorking,
          key: const ValueKey('cp-working'),
          style: text.bodySmall,
        ),
      ),
    ],
  ];

  /// After success: plain words, the same colours as any other text.
  List<Widget> _success(S s, TextTheme text) {
    final scheme = Theme.of(context).colorScheme;
    return [
      Semantics(
        liveRegion: true,
        container: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Icon(Icons.lock_outline, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Semantics(
                header: true,
                child: WholeWordText(
                  s.changePassDoneTitle,
                  key: const ValueKey('cp-done-title'),
                  style: text.titleMedium,
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      WholeWordText(
        s.changePassDoneBody,
        key: const ValueKey('cp-done-body'),
        style: text.bodyLarge,
      ),
      const SizedBox(height: 12),
      WholeWordText(
        s.changePassOlderCopies,
        key: const ValueKey('cp-older-copies'),
        style: text.bodyLarge,
      ),
      Padding(
        padding: const EdgeInsets.only(top: 16),
        child: FilledButton(
          key: const ValueKey('cp-done'),
          onPressed: () => Navigator.of(context).maybePop(),
          child: Text(s.changePassDone),
        ),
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
          child: Text(s.changePassTitle),
        ),
      ),
      body: ReadingWidth.builder(
        builder: (context) => ListView(
          key: const ValueKey('screen-change-passphrase'),
          padding: readingPadding(context, const EdgeInsets.all(16)),
          children: _done ? _success(s, text) : _form(s, text),
        ),
      ),
    );
  }
}
