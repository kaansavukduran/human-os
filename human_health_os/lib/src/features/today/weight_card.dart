import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../presentation/widgets/aion.dart';
import '../../app/appearance_scope.dart';
import '../../presentation/theme/spacing.dart';
import '../../presentation/widgets/number_pad.dart';
import '../../presentation/widgets/read_failed_note.dart';
import '../../presentation/widgets/sheet_parts.dart'
    show ClearOnCover, FieldRefusal;
import '../../presentation/widgets/whole_label_field.dart';
import '../timeline/timeline_screen.dart' show fmtWhen;
import '../trends/trend_screen.dart';

import '../../app/app_services.dart';
import '../../application/heartbeat_service.dart';
import '../../domain/ports/health_repository.dart';
import '../../domain/records/health_record.dart';
import '../../l10n/strings.dart';
import '../measurements/measurement_format.dart';
import '../../presentation/widgets/status_chip.dart';
import '../../presentation/widgets/whole_words.dart';

/// Persistence heartbeat: one canonical record type, saved through the
/// repository port and read back after restart. Each row shows the record's
/// own state, source and unit; a value that does not exist is named, never
/// drawn as a number (gap G-18).
class WeightCard extends StatefulWidget {
  const WeightCard({super.key, required this.services});

  final AppServices services;

  @override
  State<WeightCard> createState() => _WeightCardState();
}

/// The answer to the last Save that was not a save: its code, and whether
/// it is the store's answer rather than about what was typed (U054): the
/// store's is said as a [FieldRefusal], brought into view and said again.
typedef _Refused = ({String code, bool isSave});

class _WeightCardState extends State<WeightCard> {
  /// A sheet opened from Today (a measurement, a night, a check-in) or a
  /// page over it: the card's last refusal goes first, or it was read out
  /// again when the sheet closed (U057). Its "Saved" too (U057 review):
  /// heard again after "See over time" and back, it said a save that had
  /// not happened. Only the field and the "Saved" line listen, so a cover
  /// builds them alone, not the card and its history (U058).
  void _onCovered() {
    _refused.value = null;
    _justSaved.value = false;
  }

  final _controller = TextEditingController();
  bool? _padChoice;

  bool get _pad =>
      _padChoice ??
      (AppearanceScope.watch(context, AppearanceAspect.pad)?.padOpen ?? false);
  List<HealthRecord> _weights = const [];
  List<TimelineEntry> _entries = const [];
  final _refused = ValueNotifier<_Refused?>(null);

  /// Answers to Save that were not a save so far ([FieldRefusal.attempt]).
  int _refusals = 0;

  /// The field, shown with its refusal when both fit (Q017).
  final _fieldKey = GlobalKey(debugLabel: 'weight-field');

  bool _busy = false;
  final _justSaved = ValueNotifier<bool>(false);
  bool _readFailed = false;

  HeartbeatService get _svc => widget.services.heartbeat;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _controller.dispose();
    _refused.dispose();
    _justSaved.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    try {
      final entries = await _svc.weightTimeline(widget.services.self.id);
      if (mounted) {
        setState(() {
          _entries = entries;
          _weights = [for (final e in entries) ...e.heads];
          _readFailed = false;
        });
      }
    } on Object {
      // Said in words with Try again; never "no weight yet" for records
      // that could not be read (AIONIA v1.2, unknown is not missing).
      if (mounted) setState(() => _readFailed = true);
    }
  }

  void _retry() {
    setState(() => _readFailed = false);
    _reload();
  }

  /// A Save that was not a save; nothing is shown once the card is gone
  /// (the app locked while the save hung).
  void _refuse(String code, {required bool isSave}) {
    _refusals++;
    if (mounted) _refused.value = (code: code, isSave: isSave);
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _refused.value = null;
      _justSaved.value = false;
    });
    try {
      await _svc.recordWeightKg(
        profileId: widget.services.self.id,
        input: _controller.text,
      );
      _controller.clear();
      if (mounted) _justSaved.value = true;
      await _reload();
    } on InputError catch (e) {
      _refuse(e.code, isSave: false);
    } on RecordValidationError catch (e) {
      _refuse(e.code, isSave: false);
    } on StorageWriteRefused catch (e) {
      _refuse(e.code, isSave: true);
    } on StorageNotResponding catch (e) {
      // S003: the disk did not answer in time; never "not saved".
      _refuse(e.code, isSave: true);
    } catch (_) {
      // Storage/IO failure: say it was not saved (audit UX-2). Nothing is
      // shown as latest, because memory is only updated after a write.
      _refuse('SAVE_FAILED', isSave: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The number with the decimals it was typed with (77,50 is 77.50).
  String _fmt(double v, [String? typed]) => fmtMeasured(v, typed);

  /// The value cell: the number with the record's own unit, or the named
  /// value status when there is no number (missing ≠ zero).
  String _value(S s, HealthRecord r) {
    final q = r.quantity;
    if (r.valueStatus != ValueStatus.present || q == null) {
      return s.valueStatus(r.valueStatus);
    }
    final unit = q.unit;
    final shown = fmtShown(s, q.value, r.originalText);
    return unit == null
        ? '$shown (${s.unitNotGiven})'
        : '$shown $unit${s.converted(q.value, unit)}';
  }

  String _meta(S s, HealthRecord r) {
    final q = r.quantity;
    final original = r.originalText;
    final shown = q == null ? null : _fmt(q.value, original);
    return [
      _when(r.observedAt),
      s.recordState(r.state),
      s.provenanceKind(r.provenance.kind),
      if (original != null && original != shown) '${s.enteredAs} "$original"',
    ].join(' · ');
  }

  String _when(DateTime utc) => fmtWhen(utc);

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    final services = widget.services;
    final storage = services.storage;
    // "Latest" is the newest live entry that has a number; a newer "not
    // measured" entry is listed in the history, never shown as a value. When
    // that entry's versions disagree, no single number is picked (F003).
    final latestEntry = _entries
        .where(
          (e) => e.heads.any(
            (w) => w.valueStatus == ValueStatus.present && w.quantity != null,
          ),
        )
        .firstOrNull;
    final conflict = latestEntry?.status == EntryStatus.conflict;
    final latest = conflict ? null : latestEntry?.heads.first;
    final notice = s.storageNotice(
      services.storageReason,
      detail: services.storageDetail,
      profile: s.profileName(services.config.profile),
    );
    return ClearOnCover(
      onCovered: _onCovered,
      child: Card(
        semanticContainer: false,
        key: const ValueKey('weight-card'),
        child: Padding(
          padding: const EdgeInsets.all(Space.card),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(s.weightTitle, style: text.titleMedium),
              ),
              const SizedBox(height: Space.m),
              if (_readFailed)
                ReadFailedNote(id: 'weight', onRetry: _retry)
              else if (conflict)
                Text(
                  s.versionsDisagree,
                  key: const ValueKey('weight-conflict'),
                  style: text.titleMedium,
                )
              else if (latest == null)
                LayoutBuilder(
                  // When the card is narrow in text of the chosen size, the text
                  // keeps the whole width (R008).
                  builder: (context, box) => Row(
                    children: [
                      if (box.maxWidth /
                              (MediaQuery.textScalerOf(context).scale(14) /
                                  14) >=
                          240) ...[
                        const AionFigure(height: 64),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Text(
                          s.noWeightYet,
                          key: const ValueKey('weight-empty'),
                          style: text.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(s.latest, style: text.bodyMedium),
                    const SizedBox(width: 12),
                    // Scales down instead of overflowing on narrow phones at
                    // large text sizes (audit UX-7).
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _value(s, latest),
                          key: const ValueKey('weight-latest'),
                          style: text.titleLarge?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 12),
              // The field and Save share a row only when the field keeps its
              // whole label at the person's text size; otherwise the field
              // takes the full width and Save sits under it, so the label is
              // never cut ("Ağırlı" at 320 dp, 2× text, Turkish: U035).
              LayoutBuilder(
                builder: (context, box) {
                  final field = ValueListenableBuilder<_Refused?>(
                    valueListenable: _refused,
                    builder: (context, refused, _) {
                      final error = refused == null
                          ? null
                          : s.inputError(refused.code);
                      // The store's answer: a line of its own right under the
                      // field, where and as its error was drawn (U054 review).
                      final refusal = refused?.isSave ?? false ? error : null;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          WholeLabelField(
                            key: _fieldKey,
                            label: s.weightField,
                            field: (labelText) => Semantics(
                              // Said with the field when it takes focus; not a
                              // live region.
                              hint: refusal,
                              child: TextField(
                                key: const ValueKey('weight-input'),
                                controller: _controller,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                textInputAction: TextInputAction.done,
                                onSubmitted: (_) => _busy ? null : _save(),
                                decoration: InputDecoration(
                                  labelText: labelText,
                                  border: const OutlineInputBorder(),
                                  errorText: refusal == null ? error : null,
                                  error: refusal == null
                                      ? null
                                      : FieldRefusal.outline,
                                ),
                              ),
                            ),
                          ),
                          if (refusal != null)
                            FieldRefusal(
                              refusal,
                              attempt: _refusals,
                              field: _fieldKey,
                              textKey: const ValueKey('weight-error'),
                            ),
                        ],
                      );
                    },
                  );
                  final save = FilledButton(
                    key: const ValueKey('weight-save'),
                    onPressed: _busy ? null : _save,
                    child: Text(s.save),
                  );
                  if (!fieldAndButtonFit(
                    context,
                    label: s.weightField,
                    button: s.save,
                    width: box.maxWidth,
                  )) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [field, const SizedBox(height: 8), save],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: field),
                      const SizedBox(width: 12),
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: save,
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: Space.xs),
              // Save is the card's one primary action; the two quiet links
              // share one row when they fit (U036).
              Wrap(
                spacing: Space.s,
                children: [
                  TextButton.icon(
                    key: const ValueKey('weight-trend'),
                    icon: const Icon(Icons.show_chart_outlined),
                    label: WholeWordText(s.seeOverTime),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => TrendScreen(
                          services: widget.services,
                          kind: RecordKind.bodyWeight,
                        ),
                      ),
                    ),
                  ),
                  TextButton(
                    key: const ValueKey('weight-pad-toggle'),
                    onPressed: () => setState(() => _padChoice = !_pad),
                    child: WholeWordText(
                      _pad ? s.numberPadHide : s.numberPadShow,
                    ),
                  ),
                ],
              ),
              if (_pad)
                NumberPad(
                  key: const ValueKey('weight-pad'),
                  keyPrefix: 'wpad',
                  target: () => _controller,
                  onChanged: () => setState(() {}),
                ),
              ValueListenableBuilder<bool>(
                valueListenable: _justSaved,
                builder: (context, saved, _) => !saved
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            s.saved,
                            key: const ValueKey('weight-saved'),
                            style: text.bodyMedium,
                          ),
                        ),
                      ),
              ),
              if (_weights.isNotEmpty) ...[
                const SizedBox(height: 16),
                Semantics(
                  header: true,
                  child: Text(s.history, style: text.titleMedium),
                ),
                const SizedBox(height: 4),
                for (final w in _weights.take(10))
                  Padding(
                    key: ValueKey('weight-row-${w.id}'),
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(_meta(s, w), style: text.bodyMedium),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _value(s, w),
                          style: text.bodyMedium?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              // Where the data lives is said last: the person's number first.
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  StatusChip(
                    key: const ValueKey('storage-chip'),
                    label: s.storageLabel(
                      storage.durability.name,
                      storage.encrypted,
                    ),
                    tone: storage.encrypted ? StatusTone.ok : StatusTone.info,
                  ),
                ],
              ),
              if (notice != null) ...[
                const SizedBox(height: 8),
                Text(
                  notice,
                  key: const ValueKey('storage-notice'),
                  style: text.bodyMedium,
                ),
              ],
              for (final n in services.storageNotes) ...[
                const SizedBox(height: 8),
                Text(
                  s.storageNote(n),
                  key: ValueKey('storage-note-${n.kind.name}'),
                  style: text.bodyMedium,
                ),
              ],
              for (final w in services.loadWarnings) ...[
                const SizedBox(height: 8),
                Text(
                  s.loadWarning(w),
                  key: ValueKey('load-warning-${w.line}'),
                  style: text.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Whether a text field labelled [label] and a filled button reading
/// [button] fit side by side in [width] with the field's whole label
/// showing at the current text size (the button's text plus Material's
/// widest padding beside a field that passes [labelFitsField]).
bool fieldAndButtonFit(
  BuildContext context, {
  required String label,
  required String button,
  required double width,
}) {
  // 24 dp of padding on each side of a filled button at 1× text; at least
  // 64 dp wide.
  final buttonNeeds = math.max(
    64.0,
    oneLineWidth(context, button, Theme.of(context).textTheme.labelLarge) + 48,
  );
  return labelFitsField(context, label, width - 12 - buttonNeeds);
}
