import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/heartbeat_service.dart';
import '../../domain/records/health_record.dart';
import '../../l10n/strings.dart';
import '../../navigation/destinations.dart';
import '../../presentation/widgets/record_area_screen.dart';
import '../../presentation/widgets/sheet_parts.dart';
import '../../presentation/widgets/whole_chip.dart';
import '../../presentation/widgets/whole_label_field.dart';
import '../../domain/ports/health_repository.dart' show StorageNotResponding;

/// Documents (F010 slice 1): references to the documents the person keeps,
/// each field as typed: a title, what kind of document it is, its own date,
/// who issued it and where it is kept. A reference is not the document: the
/// app never reads, opens, uploads or stores it, and extracts nothing.
class DocumentsScreen extends StatelessWidget {
  const DocumentsScreen({super.key, required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final svc = services.heartbeat;
    final me = services.self.id;
    return RecordAreaScreen<HealthRecord>(
      key: const ValueKey('screen-documents'),
      area: DestinationId.documents,
      id: 'doc',
      title: s.docTitle,
      what: s.docIntro,
      addLabel: s.docAdd,
      emptyText: s.docNone,
      load: () => svc.documents(me),
      addSheet: (_) => _DocumentSheet(svc: svc, me: me),
      rowBuilder: (context, r, area) => RecordEntryRow(
        id: 'doc',
        entryId: r.id,
        line: s.docLine(r.details! as DocumentReferenceDetails),
        onCorrect: () => area.openSheet(
          (_) => _DocumentSheet(svc: svc, me: me, correcting: r),
        ),
      ),
    );
  }
}

class _DocumentSheet extends StatefulWidget {
  const _DocumentSheet({required this.svc, required this.me, this.correcting});

  final HeartbeatService svc;
  final String me;

  /// The shown version being corrected; null for a new entry.
  final HealthRecord? correcting;

  @override
  State<_DocumentSheet> createState() => _DocumentSheetState();
}

class _DocumentSheetState extends State<_DocumentSheet> {
  final _title = TextEditingController();
  final _date = TextEditingController();
  final _issuer = TextEditingController();
  final _where = TextEditingController();
  final _focus = FieldFocus();
  // Nothing is chosen for the person: the kind starts at "other".
  var _nature = DocumentType.other;
  String? _error;
  String? _errorField;
  bool _busy = false;

  /// Answers to Save that were not a save so far: each brings the line into
  /// view and says it again when its words repeat (U054).
  int _refusals = 0;

  static const _textFields = {'title', 'date', 'issuer', 'whereKept'};

  @override
  void initState() {
    super.initState();
    final d = widget.correcting?.details;
    if (d is DocumentReferenceDetails) {
      _title.text = d.title;
      _date.text = d.date ?? '';
      _issuer.text = d.issuer ?? '';
      _where.text = d.whereKept ?? '';
      _nature = d.nature;
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _date.dispose();
    _issuer.dispose();
    _where.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final s = S.of(context);
    setState(() => _busy = true);
    var saved = false;
    try {
      await widget.svc.recordDocument(
        profileId: widget.me,
        title: _title.text,
        nature: _nature,
        date: _date.text,
        issuer: _issuer.text,
        whereKept: _where.text,
        correcting: widget.correcting?.id,
      );
      saved = true;
    } on InputError catch (e) {
      _refusals++;
      _error = s.inputError(e.code);
      _errorField = e.field;
    } on StorageNotResponding catch (e) {
      // S003: the disk did not answer in time: the outcome is unknown, so
      // never "nothing was written".
      _refusals++;
      _error = s.inputError(e.code);
      _errorField = null;
    } on Object {
      // A storage failure is said in words; nothing was written.
      _refusals++;
      _error = s.saveFailed;
      _errorField = null;
    } finally {
      if (mounted) {
        if (saved) {
          Navigator.of(context).pop(true);
        } else {
          setState(() => _busy = false);
          _focus.focusAfterFrame(this, _errorField);
        }
      }
    }
  }

  // The name is drawn above the field when it does not fit inside it
  // (Q007: "Title, in your wo…" at 2× text, Turkish names at 1×).
  Widget _field(String key, String label, TextEditingController c, String f) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: WholeLabelField(
          label: label,
          field: (labelText) => TextField(
            key: ValueKey(key),
            controller: c,
            focusNode: _focus[f],
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) {
              if (_error != null) setState(() => _error = _errorField = null);
            },
            decoration: InputDecoration(
              labelText: labelText,
              errorText: _errorField == f ? _error : null,
              errorMaxLines: 4,
              border: const OutlineInputBorder(),
            ),
          ),
        ),
      );

  Widget _natureChoice(S s) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Semantics(
      container: true,
      label: s.docNatureLabel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(child: Text(s.docNatureLabel)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final v in DocumentType.values)
                WholeChip.choice(
                  key: ValueKey('doc-nature-${v.name}'),
                  label: s.docNature(v),
                  selected: v == _nature,
                  onSelected: (_) => setState(() => _nature = v),
                ),
            ],
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return SheetFrame(
      fields: [
        Semantics(
          header: true,
          child: Text(
            widget.correcting == null ? s.docAdd : s.docCorrectTitle,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: 12),
        _field('doc-title', s.docTitleField, _title, 'title'),
        _natureChoice(s),
        _field('doc-date', s.docDate, _date, 'date'),
        _field('doc-issuer', s.docIssuer, _issuer, 'issuer'),
        _field('doc-where', s.docWhere, _where, 'whereKept'),
        if (_error != null && !_textFields.contains(_errorField))
          InViewWhenShown(
            message: _error!,
            attempt: _refusals,
            child: Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                key: const ValueKey('doc-error'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ),
      ],
      actions: [
        FilledButton(
          key: const ValueKey('doc-save'),
          onPressed: _busy ? null : _save,
          child: Text(s.save),
        ),
        TextButton(
          key: const ValueKey('doc-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(s.cancel),
        ),
      ],
    );
  }
}
