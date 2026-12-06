/// Import measurements from a file (I001, first slice of G-31): a plain
/// guide to the file, a preview of every line ("will be added" or
/// "skipped", with the reason in words) before anything is written, one
/// confirmed batch through the save queue, and a summary with a way to the
/// Timeline. Nothing is converted, derived or judged; a skip reason is
/// information, so rows carry no judging colour (D-057).
library;

import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/heartbeat_service.dart';
import '../../core/redact.dart' show errorCode;
import '../../domain/ports/health_repository.dart' show StorageNotResponding;
import '../../data/backup/backup_bundle.dart' show BackupError;
import '../../domain/records/health_record.dart';
import '../../l10n/strings.dart';
import '../../presentation/theme/spacing.dart';
import '../../presentation/widgets/sheet_parts.dart' show InViewWhenShown;
import '../../presentation/widgets/whole_chip.dart';
import '../../presentation/widgets/text_icon.dart';
import '../../presentation/widgets/whole_words.dart';
import '../../presentation/widgets/wrapping_title_bar.dart';
import '../today/backup_file_picker.dart';

/// The names a file may use for a kind: its code and its English and
/// Turkish display names (no name fits two kinds; tested).
final Map<String, RecordKind> appImportKindNames = importKindNames([
  for (final lang in AppLang.values)
    for (final k in importableKinds) (k, S(lang).recordKind(k)),
]);

class MeasurementImportScreen extends StatefulWidget {
  const MeasurementImportScreen({
    super.key,
    required this.services,
    this.onOpenTimeline,
  });

  final AppServices services;

  /// Shows the Timeline once this page has closed; null where no shell
  /// can switch to it (the button is then not offered).
  final VoidCallback? onOpenTimeline;

  @override
  State<MeasurementImportScreen> createState() =>
      _MeasurementImportScreenState();
}

enum _Stage { guide, reading, preview, saving, done }

enum _Filter { all, added, skipped }

class _MeasurementImportScreenState extends State<MeasurementImportScreen> {
  _Stage _stage = _Stage.guide;

  /// A new scroll view for each step the person moves to, so each starts
  /// at its top (Q015 FU-1 re-run): counted, not keyed by the step, since
  /// the guide can come back within one frame ("No file chosen").
  int _view = 0;

  void _toStep(_Stage stage) {
    _stage = stage;
    _view++;
  }

  String _fileName = '';
  ImportPreview? _preview;
  ImportOutcome? _outcome;

  /// A notice in words (no file chosen, a refused file, nothing saved).
  String? _notice;

  /// Notices given so far: the same notice after another "Add" is said
  /// again ([InViewWhenShown.attempt], U053).
  int _notices = 0;
  _Filter _filter = _Filter.all;
  List<ImportRow> _shown = const [];

  AppServices get _s => widget.services;

  bool get _canWrite =>
      _s.heartbeat.repository.writable && !(_s.restartRequired?.value ?? false);

  void _show(_Filter f) {
    final rows = _preview?.rows ?? const <ImportRow>[];
    setState(() {
      _filter = f;
      _shown = switch (f) {
        _Filter.all => rows,
        _Filter.added => [
          for (final r in rows)
            if (r.willBeAdded) r,
        ],
        _Filter.skipped => [
          for (final r in rows)
            if (!r.willBeAdded) r,
        ],
      };
    });
  }

  Future<void> _choose(S s) async {
    final picker = _s.backupPicker ?? const SystemBackupFilePicker();
    setState(() {
      _toStep(_Stage.reading);
      _notice = null;
    });
    PickedBackup? picked;
    try {
      picked = await picker.pick(
        title: s.fileImportChooseFile,
        limit: BackupSizeLimit.measurementsFile,
      );
    } on BackupError catch (e) {
      return _back(s.fileImportFileRefused(e.code, e.message));
    } on Object catch (e) {
      return _back(s.fileImportFileRefused(errorCode(e) ?? 'READ_FAILED', ''));
    }
    if (picked == null) return _back(s.fileImportNoFile);
    final ImportPreview preview;
    try {
      preview = await _s.heartbeat.previewMeasurementImport(
        profileId: _s.self.id,
        text: picked.text,
        kindNames: appImportKindNames,
      );
    } on Object catch (e) {
      return _back(s.fileImportFileRefused(errorCode(e) ?? 'READ_FAILED', ''));
    }
    if (!mounted) return;
    if (preview.rows.isEmpty) return _back(s.fileImportNoRows);
    // As it is kept in each record's provenance (no hidden marks).
    _fileName = importFileName(picked.name);
    _preview = preview;
    _toStep(_Stage.preview);
    _show(_Filter.all);
  }

  void _back(String notice) {
    if (!mounted) return;
    setState(() {
      _toStep(_Stage.guide);
      _preview = null;
      _shown = const [];
      _notices++;
      _notice = notice;
    });
  }

  Future<void> _save(S s) async {
    final preview = _preview!;
    setState(() {
      _stage = _Stage.saving;
      _notice = null;
    });
    try {
      final out = await _s.heartbeat.saveMeasurementImport(
        profileId: _s.self.id,
        preview: preview,
        fileName: _fileName,
      );
      if (!mounted) return;
      setState(() {
        _outcome = out;
        _toStep(_Stage.done);
      });
    } on ImportSaveFailed catch (e) {
      if (!mounted) return;
      setState(() {
        _outcome = null;
        _notices++;
        _notice = s.fileImportSavedPartly(e.saved, e.total, e.code);
        _toStep(_Stage.done);
      });
    } on StorageNotResponding catch (e) {
      // S003: the disk did not answer in time. The batch is all or nothing,
      // but whether it landed is unknown: never "nothing was saved".
      if (!mounted) return;
      setState(() {
        _notices++;
        _notice = s.fileImportNotConfirmed(preview.toAdd, e.code);
        _stage = _Stage.preview;
      });
    } on Object catch (e) {
      // Nothing was written: every store saves the batch all or nothing
      // (I003). The preview stays, and the save can be tried again.
      if (!mounted) return;
      setState(() {
        _notices++;
        _notice = s.fileImportNothingSaved(
          preview.toAdd,
          errorCode(e) ?? e.runtimeType.toString(),
        );
        _stage = _Stage.preview;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      // Wraps at the person's text size, never shrunk or cut (U041).
      appBar: WrappingTitleBar.of(context, s.fileImportTitle),
      body: ReadingWidth.builder(
        builder: (context) {
          final pad = readingPadding(context);
          final rows = _stage == _Stage.preview || _stage == _Stage.saving;
          // Each step starts at its top, where its counts or summary are:
          // a new scroll view for each step, laid out from its first row
          // (Q015 FU-1 re-run). Jumping the old one to the top in the next
          // frame left the lazy list to correct the offset once it laid
          // out the first rows with their real heights: after "Add" at 2×
          // text on 320 dp the summary sat under the top bar.
          return KeyedSubtree(
            key: ValueKey(_view),
            child: CustomScrollView(
              key: const ValueKey('screen-import'),
              primary: false,
              slivers: [
                SliverPadding(
                  padding: rows ? pad.copyWith(bottom: 0) : pad,
                  sliver: SliverList.list(
                    children: switch (_stage) {
                      _Stage.guide => _guide(s),
                      _Stage.reading => [_working(s.fileImportReading)],
                      _Stage.preview || _Stage.saving => _previewHead(s),
                      _Stage.done => _done(s),
                    },
                  ),
                ),
                if (rows)
                  SliverPadding(
                    padding: pad.copyWith(top: 0),
                    // Built as they scroll into view: 10,000 lines stay quick.
                    sliver: SliverList.builder(
                      itemCount: _shown.length,
                      itemBuilder: (context, i) => _RowTile(row: _shown[i]),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _working(String label) => Semantics(
    liveRegion: true,
    child: Row(
      children: [
        const SizedBox.square(
          dimension: 24,
          child: CircularProgressIndicator(strokeWidth: 3),
        ),
        const SizedBox(width: Space.m),
        Expanded(child: Text(label, key: const ValueKey('import-working'))),
      ],
    ),
  );

  /// A notice is brought into view when it appears (Q016): after a refused
  /// "Add" at 2× text on 320 dp it took the button's place, mostly below
  /// the window. The store's code in it ("(VAULT_WRITE_FAILED)") is a code
  /// (U050, U051 row 3): the words keep the person's size and only the
  /// code may be smaller, never below its floor, breaking only after its
  /// own `_` (Q016, seen at 2× TR: "VAUL" | "T_WRITE_FAILED").
  Widget _noticeBox(String text) {
    final scheme = Theme.of(context).colorScheme;
    final code = RegExp(r'\(([A-Z][A-Z0-9]*(?:_[A-Z0-9]+)+)\)')
        .firstMatch(text);
    return InViewWhenShown(
      message: text,
      attempt: _notices,
      child: Semantics(
        liveRegion: true,
        child: Container(
          key: const ValueKey('import-notice'),
          width: double.infinity,
          padding: const EdgeInsets.all(Space.m),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          child: code == null
              ? Text(text)
              : WholeWordText(text, fileName: code[1]),
        ),
      ),
    );
  }

  Widget _heading(String text, TextTheme t) => Padding(
    padding: const EdgeInsets.only(top: Space.xl, bottom: Space.s),
    child: Semantics(header: true, child: Text(text, style: t.titleMedium)),
  );

  Widget _para(String text, {Key? key}) => Padding(
    padding: const EdgeInsets.only(bottom: Space.s),
    child: Text(text, key: key),
  );

  /// A line that names the chosen file (U051, U050 FU-2): the name is a
  /// code whatever its letters, so a name wider than the line at 0.8 of
  /// the person's size breaks at its own `_ - .` and spaces (anywhere only
  /// as the last resort), and is never drawn smaller than that.
  Widget _fileLine(String Function(String shown) line, String key) {
    final shown = unbrokenFileName(_fileName);
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.s),
      child: WholeWordText(
        line(shown),
        textKey: ValueKey(key),
        fileName: shown,
      ),
    );
  }

  List<Widget> _guide(S s) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final intro = _para(s.fileImportIntro, key: const ValueKey('import-intro'));
    final notice = _notice;
    return [
      // Back with a notice ("Nothing was saved.", a refused file): what
      // happened first, with "Choose a file" right under it, then the
      // introduction (Q011; Q015 FU-1 re-run: once the guide started at
      // its top, the notice under a long introduction was below the
      // window's bottom at 2× text on 320 dp).
      if (notice == null) intro else _noticeBox(notice),
      const SizedBox(height: Space.m),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: FilledButton.icon(
          key: const ValueKey('import-choose'),
          onPressed: _canWrite ? () => _choose(s) : null,
          icon: const Icon(Icons.file_open_outlined),
          label: WholeWordText(s.fileImportChooseFile),
        ),
      ),
      if (!_canWrite) ...[
        const SizedBox(height: Space.s),
        _para(s.fileImportCannotWrite),
      ],
      const SizedBox(height: Space.s),
      if (notice != null) intro,
      _para(s.fileImportKeptWhere(_s.storage)),
      _heading(s.fileImportFileTitle, t),
      _para(s.fileImportColumns),
      for (final rule in [
        s.fileImportDateRule,
        s.fileImportIsoRule,
        s.fileImportKindRule,
        s.fileImportValueRule,
        s.fileImportUnitRule,
        s.fileImportSeparatorRule,
        s.fileImportHeaderRule,
        s.fileImportTextRule,
        s.fileImportLimitRule(maxImportRows),
      ])
        // The ISO rule's examples are long unbroken words: never broken
        // inside, drawn just small enough when wider than the line (I002).
        _Bullet(rule, whole: rule == s.fileImportIsoRule),
      _heading(s.fileImportExampleTitle, t),
      Container(
        key: const ValueKey('import-example'),
        width: double.infinity,
        padding: const EdgeInsets.all(Space.m),
        decoration: BoxDecoration(
          border: Border.all(color: scheme.outlineVariant),
          borderRadius: BorderRadius.circular(12),
        ),
        // A line never breaks inside a date (U045) and, at a large text
        // size, breaks after a separator, never inside a word; a part
        // wider than the box draws the example just small enough (Q011).
        child: WholeWordText(
          importExampleShown(
            s.fileImportExample,
            s.lang == AppLang.tr ? ';' : ',',
          ),
          style: t.bodyMedium?.copyWith(height: 1.6),
          // Never below 0.8 of the person's size; a part wider than the
          // box breaks after its punctuation instead (U050).
          codes: true,
        ),
      ),
      const SizedBox(height: Space.s),
      _para(s.fileImportExampleNote),
      _heading(s.fileImportKindsTitle, t),
      for (final k in importableKinds) _KindLine(kind: k),
    ];
  }

  List<Widget> _previewHead(S s) {
    final t = Theme.of(context).textTheme;
    final p = _preview!;
    final saving = _stage == _Stage.saving;
    return [
      _fileLine(s.fileImportFileLine, 'import-file-line'),
      Semantics(
        liveRegion: true,
        child: Text(
          s.fileImportCounts(p.toAdd, p.skipped),
          key: const ValueKey('import-counts'),
          style: t.titleLarge,
        ),
      ),
      const SizedBox(height: Space.s),
      if (p.notRead > 0)
        _para(
          s.fileImportNotRead(p.notRead, maxImportRows),
          key: const ValueKey('import-not-read'),
        ),
      if (p.toAdd == 0)
        _para(s.fileImportNothingToAdd, key: const ValueKey('import-nothing')),
      _para(s.fileImportPreviewNote),
      _para(s.fileImportKeptWhere(_s.storage)),
      if (_notice case final n?) ...[_noticeBox(n), const SizedBox(height: 8)],
      if (saving)
        _working(s.fileImportSaving)
      else
        Wrap(
          spacing: Space.s,
          runSpacing: Space.s,
          children: [
            FilledButton.icon(
              key: const ValueKey('import-confirm'),
              onPressed: p.toAdd == 0 || !_canWrite ? null : () => _save(s),
              icon: const Icon(Icons.playlist_add),
              label: WholeWordText(s.fileImportAddButton(p.toAdd)),
            ),
            OutlinedButton(
              key: const ValueKey('import-cancel'),
              onPressed: () => _back(s.fileImportCancelled),
              child: Text(s.cancel),
            ),
          ],
        ),
      const SizedBox(height: Space.l),
      Wrap(
        spacing: Space.s,
        runSpacing: Space.s,
        children: [
          for (final (f, label) in [
            (_Filter.all, s.fileImportShowAll(p.rows.length)),
            (_Filter.added, s.fileImportShowAdded(p.toAdd)),
            (_Filter.skipped, s.fileImportShowSkipped(p.skipped)),
          ])
            WholeChip.choice(
              key: ValueKey('import-filter-${f.name}'),
              label: label,
              selected: _filter == f,
              onSelected: saving ? null : (_) => _show(f),
            ),
        ],
      ),
      const SizedBox(height: Space.s),
      const Divider(height: 1),
    ];
  }

  List<Widget> _done(S s) {
    final t = Theme.of(context).textTheme;
    final out = _outcome;
    final added = out?.added ?? 0;
    final open = widget.onOpenTimeline;
    return [
      if (out != null) ...[
        Semantics(
          liveRegion: true,
          child: Text(
            s.fileImportSummary(out.added, out.skipped),
            key: const ValueKey('import-summary'),
            style: t.headlineSmall,
          ),
        ),
        const SizedBox(height: Space.m),
        if (added > 0)
          _fileLine(s.fileImportSummaryWhere, 'import-summary-where'),
        _para(s.fileImportKeptWhere(_s.storage)),
      ],
      if (_notice case final n?) ...[_noticeBox(n), const SizedBox(height: 8)],
      const SizedBox(height: Space.m),
      Wrap(
        spacing: Space.s,
        runSpacing: Space.s,
        children: [
          if (open != null && (added > 0 || out == null))
            FilledButton.icon(
              key: const ValueKey('import-open-timeline'),
              onPressed: () {
                Navigator.of(context).pop();
                open();
              },
              icon: const Icon(Icons.timeline),
              label: WholeWordText(s.fileImportOpenTimeline),
            ),
          OutlinedButton(
            key: const ValueKey('import-done'),
            onPressed: () => Navigator.of(context).pop(),
            child: Text(s.fileImportDone),
          ),
        ],
      ),
    ];
  }
}

/// What a preview line holds, as written. Drawn with [WholeWordText] so a
/// time such as `2025-11-30T21:15:09+03:00` is never broken inside, but
/// only while its longest unbroken run is no longer than the longest time
/// the file may hold: a longer run (a garbled or wrongly separated line,
/// up to 120 characters) would make the whole row tiny to fit, so it keeps
/// the person's text size and breaks where it must (I002 review).
class _WhatText extends StatelessWidget {
  const _WhatText(this.text);

  final String text;

  /// `2026-11-30T07:45:30.000000000+05:45` is 35 characters.
  static const int _longestWhole = 40;

  @override
  Widget build(BuildContext context) {
    final longest = text
        .replaceAll('⁠', '')
        .split(RegExp('[ \t\n\r​]+'))
        .fold(0, (most, w) => w.length > most ? w.length : most);
    return longest <= _longestWhole
        ? WholeWordText(text, codes: true)
        : Text(text);
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text, {this.whole = false});

  final String text;

  /// Drawn with [WholeWordText]: no word is broken inside.
  final bool whole;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.s),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ExcludeSemantics(child: Text('•  ')),
        Expanded(child: whole ? WholeWordText(text, codes: true) : Text(text)),
      ],
    ),
  );
}

/// One accepted kind: its name here, its code, its unit(s) and its name in
/// the other language (both are accepted).
class _KindLine extends StatelessWidget {
  const _KindLine({required this.kind});

  final RecordKind kind;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final other = S(s.lang == AppLang.en ? AppLang.tr : AppLang.en);
    return Padding(
      key: ValueKey('import-kind-${kind.code}'),
      padding: const EdgeInsets.only(bottom: Space.m),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.recordKind(kind), style: t.titleSmall),
            // A code is never broken inside (Q011): drawn just small
            // enough when it is wider than the line.
            WholeWordText(
              s.fileImportKindDetails(kind.code, kind.units),
              codes: true,
            ),
            Text(
              s.fileImportKindOtherName(other.recordKind(kind)),
              style: t.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

/// One line of the file in the preview: where it is, what it holds as
/// written, and what happens to it. The same quiet colour either way.
class _RowTile extends StatelessWidget {
  const _RowTile({required this.row});

  final ImportRow row;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final quiet = Theme.of(context).colorScheme.onSurfaceVariant;
    final kind = row.kind;
    // The file's text is shortened and its hidden marks made visible: a
    // hostile line cannot stall the list or reorder what is around it.
    final what = row.kindText.isEmpty && row.value.isEmpty
        ? '"${importShownText(row.date)}"'
        : [
            importShownText(row.date),
            kind == null
                ? '"${importShownText(row.kindText)}"'
                : s.recordKind(kind),
            // A value and its unit stay on one line (Q011).
            importShownText('${row.value}\u00A0${row.unitText}'.trim()),
          ].where((p) => p.isNotEmpty).join(' · ');
    // I002: a line that named its zone is shown in this device's time,
    // and a different zone is said plainly.
    // I003 (D-060): -00:00 is UTC with the local zone not known, and an
    // old local time with seconds is named.
    final local = row.localText;
    final localMean = row.localMeanOffset;
    final zoneNote = local != null && row.offsetUnknown
        ? s.fileImportZoneUnknownNote(local)
        : local != null
        ? s.fileImportZoneNote(
            local: local,
            written: row.writtenOffset!,
            device: row.deviceOffset!,
          )
        : localMean != null && row.at != null
        ? s.fileImportLocalMeanNote(localMean)
        : null;
    final status = row.willBeAdded
        ? s.fileImportWillAdd
        : s.fileImportSkipped(_reason(s, row));
    return MergeSemantics(
      child: Padding(
        key: ValueKey('import-row-${row.line}'),
        padding: const EdgeInsets.symmetric(vertical: Space.s),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.fileImportLine(row.line), style: t.titleSmall),
            // An ISO time is one long word: never broken inside (I002).
            _WhatText(unbrokenId(what)),
            if (zoneNote != null)
              Text(zoneNote, key: ValueKey('import-zone-${row.line}')),
            const SizedBox(height: Space.xs),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextIcon(
                  row.willBeAdded
                      ? Icons.add_circle_outline
                      : Icons.remove_circle_outline,
                  size: 20,
                  color: quiet,
                ),
                const SizedBox(width: Space.s),
                Expanded(
                  child: Text(
                    status,
                    key: ValueKey('import-status-${row.line}'),
                    style: t.bodyMedium?.copyWith(color: quiet),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The guide's example as shown (Q011): word joiners after each hyphen
/// (U045: a date is never broken) and a break opportunity (U+200B) after
/// each [separator], so a line breaks between its parts, never inside a
/// word. [WholeWordText] counts U+200B as a place between words.
String importExampleShown(String example, String separator) =>
    unbrokenId(example).replaceAll(separator, '$separator\u200B');

String _reason(S s, ImportRow row) {
  final kind = row.kind;
  return s.fileImportSkipReason(
    row.skip!,
    kindText: importShownText(row.kindText),
    unitText: importShownText(row.unitText),
    // An impossible zone is named in its reason (I002); 24:00 is given
    // back as 00:00 of the next day, its date never broken inside (Q013).
    value: switch (row.skip) {
      ImportSkip.offsetImpossible => importShownText(
        row.offsetText ?? row.value,
      ),
      ImportSkip.endOfDay => unbrokenId(
        importShownText(row.nextDayText ?? row.date),
      ),
      _ => importShownText(row.value),
    },
    expected: kind?.units ?? const [],
    upper: kind == null ? null : importUpperLimit(kind),
    sameAs: row.sameAsLine,
  );
}
