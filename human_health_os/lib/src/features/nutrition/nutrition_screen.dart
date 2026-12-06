import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/heartbeat_service.dart';
import '../../domain/records/health_record.dart';
import '../../l10n/strings.dart';
import '../../presentation/widgets/record_area_screen.dart';
import '../../presentation/widgets/sheet_parts.dart';
import '../../presentation/widgets/whole_label_field.dart';
import '../../navigation/destinations.dart';
import '../timeline/timeline_screen.dart' show fmtWhen;
import '../../presentation/widgets/whole_chip.dart';

/// Nutrition (F007 slice 5): what the person ate or drank, in their words,
/// with nutrients only as copied from a label. A nutrient not given is not
/// known, never zero; nothing is added up, rated or advised; no database.
class NutritionScreen extends StatelessWidget {
  const NutritionScreen({super.key, required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final svc = services.heartbeat;
    final me = services.self.id;
    return RecordAreaScreen<HealthRecord>(
      key: const ValueKey('screen-nutrition'),
      area: DestinationId.nutrition,
      id: 'food',
      title: s.foodTitle,
      what: s.foodIntro,
      addLabel: s.foodAdd,
      emptyText: s.foodNone,
      load: () => svc.foods(me),
      addSheet: (_) => _FoodSheet(svc: svc, me: me),
      rowBuilder: (context, r, area) => RecordEntryRow(
        id: 'food',
        entryId: r.id,
        line: s.foodLine(r.details! as FoodEntryDetails),
        when: fmtWhen(r.observedAt),
        onCorrect: () =>
            area.openSheet((_) => _FoodSheet(svc: svc, me: me, correcting: r)),
      ),
    );
  }
}

class _FoodSheet extends StatefulWidget {
  const _FoodSheet({required this.svc, required this.me, this.correcting});

  final HeartbeatService svc;
  final String me;

  /// The shown version being corrected; null for a new entry.
  final HealthRecord? correcting;

  @override
  State<_FoodSheet> createState() => _FoodSheetState();
}

class _FoodSheetState extends State<_FoodSheet> {
  final _what = TextEditingController();
  final _amount = TextEditingController();
  final _when = TextEditingController();
  final _focus = FieldFocus();
  final _nutrients = {
    for (final n in PrintedNutrient.values) n: TextEditingController(),
  };
  LabelBasis? _per;
  String? _error;

  /// Refused saves so far: each brings the line into view (Q016 review).
  int _refusals = 0;
  String? _errorField;
  bool _busy = false;

  /// The time the sheet opened with; left as is, the entry keeps its own
  /// time (to the second), not this minute.
  String? _shownWhen;

  @override
  void initState() {
    super.initState();
    final d = widget.correcting?.details;
    if (d is FoodEntryDetails) {
      _what.text = d.what;
      _amount.text = d.amount ?? '';
      _when.text = _shownWhen = typedLocal(widget.correcting!.observedAt);
      _per = d.per;
      for (final e in d.nutrients.entries) {
        _nutrients[e.key]!.text = e.value;
      }
    }
  }

  @override
  void dispose() {
    _what.dispose();
    _amount.dispose();
    _when.dispose();
    for (final c in _nutrients.values) {
      c.dispose();
    }
    _focus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final s = S.of(context);
    setState(() => _busy = true);
    var saved = false;
    try {
      await widget.svc.recordFood(
        profileId: widget.me,
        what: _what.text,
        amount: _amount.text,
        when: _when.text == _shownWhen ? '' : _when.text,
        nutrients: {for (final e in _nutrients.entries) e.key: e.value.text},
        per: _per,
        correcting: widget.correcting?.id,
      );
      saved = true;
    } on InputError catch (e) {
      _refusals++;
      _error = s.inputError(e.code);
      _errorField = e.field;
    } on Object catch (e) {
      // U052 (S003): the store's answer in its own words, on no field: a
      // write whose outcome is unknown "may or may not be saved", a
      // refused one "nothing was written"; never "saved".
      _refusals++;
      _error = s.saveError(e);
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

  Widget _field(
    String key,
    String label,
    TextEditingController c, {
    String? field,
    String? help,
    TextInputType? keyboard,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: WholeLabelField(
      label: label,
      field: (labelText) => TextField(
        key: ValueKey(key),
        controller: c,
        focusNode: field == null ? null : _focus[field],
        keyboardType: keyboard,
        onChanged: (_) {
          if (_error != null) {
            setState(() => _error = _errorField = null);
          }
        },
        textCapitalization: keyboard == null
            ? TextCapitalization.sentences
            : TextCapitalization.none,
        decoration: InputDecoration(
          labelText: labelText,
          helperText: _errorField == field ? null : help,
          helperMaxLines: 3,
          errorText: field != null && _errorField == field ? _error : null,
          errorMaxLines: 4,
          border: const OutlineInputBorder(),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    const number = TextInputType.numberWithOptions(decimal: true);
    return SheetFrame(
      fields: [
        Semantics(
          header: true,
          child: Text(
            widget.correcting == null ? s.foodAdd : s.foodCorrectTitle,
            style: text.titleLarge,
          ),
        ),
        const SizedBox(height: 12),
        _field('food-what', s.foodWhat, _what, field: 'what'),
        _field('food-amount', s.foodAmount, _amount, field: 'amount'),
        _field(
          'food-when',
          s.foodWhen,
          _when,
          field: 'when',
          help: s.foodWhenHelp,
          keyboard: TextInputType.datetime,
        ),
        TimePicks(
          keyPrefix: 'food-when',
          controller: _when,
          picks: TimePicks.recent(s),
          onPicked: () => setState(() => _error = _errorField = null),
        ),
        const SizedBox(height: 4),
        Semantics(
          header: true,
          child: Text(s.foodLabelTitle, style: text.titleSmall),
        ),
        const SizedBox(height: 4),
        Text(s.foodLabelHelp, style: text.bodySmall),
        const SizedBox(height: 8),
        ExcludeSemantics(child: Text(s.foodPer)),
        const SizedBox(height: 4),
        Semantics(
          container: true,
          label: s.foodPer,
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final b in LabelBasis.values)
                WholeChip.choice(
                  key: ValueKey('food-per-${b.name}'),
                  label: s.foodBasis(b),
                  selected: _per == b,
                  onSelected: (on) => setState(() => _per = on ? b : null),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (final n in PrintedNutrient.values)
          _field(
            'food-n-${n.name}',
            s.foodNutrientField(n),
            _nutrients[n]!,
            field: 'nutrient-${n.name}',
            keyboard: number,
          ),
        // An error on no field of its own (or a field out of view) is
        // also said here, read out when it appears.
        if (_error != null)
          InViewWhenShown(
            message: _error!,
            attempt: _refusals,
            active: !_focus.brings(_errorField),
            child: Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                key: const ValueKey('food-error'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ),
        const SizedBox(height: 12),
      ],
      actions: [
        FilledButton(
          key: const ValueKey('food-save'),
          onPressed: _busy ? null : _save,
          child: Text(s.save),
        ),
        TextButton(
          key: const ValueKey('food-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(s.cancel),
        ),
      ],
    );
  }
}
