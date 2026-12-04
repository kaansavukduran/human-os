import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../data/local/gzip_stream.dart';
import '../../domain/genetics/annotation_pack.dart';
import '../../domain/genetics/clinvar.dart';
import '../../domain/genetics/dbsnp_summary.dart';
import '../../domain/genetics/raw_genome.dart';
import '../../domain/genetics/sample_data.dart';
import '../../domain/genetics/uniprot.dart';
import '../guide/glossary_screen.dart' show foldForSearch;
import '../../l10n/strings.dart';
import '../../presentation/theme/spacing.dart';
import 'genome_file_picker.dart';
import 'variant_index.dart';
import '../../presentation/widgets/whole_chip.dart';
import '../../presentation/widgets/text_icon.dart';
import '../../presentation/widgets/whole_label_field.dart';
import '../../presentation/widgets/whole_words.dart';

/// Reads a file and builds its index in a background isolate (P001): the
/// one pass over every variant happens off the UI thread, and the result
/// comes back without a copy.
VariantIndex _parseBytes(Uint8List bytes) =>
    VariantIndex.of(parseRawGenomeBytes(bytes));

/// What a raw DNA file contains (ladder G001): a searchable list of
/// variants, never a meaning. The file is read on this device, kept only
/// while this page is open and never written, logged or sent.
class GeneticsScreen extends StatefulWidget {
  const GeneticsScreen({super.key, required this.services, this.parse});

  final AppServices services;

  /// Replaces the reader (tests, so that no isolate is needed); the index
  /// is then built on this thread.
  final GenomeFile Function(Uint8List bytes)? parse;

  @override
  State<GeneticsScreen> createState() => _GeneticsScreenState();
}

class _GeneticsScreenState extends State<GeneticsScreen> {
  static const int _pageSize = 50;

  /// The loaded file with its lookups, built once per file (P001).
  VariantIndex? _index;
  GenomeFile? get _file => _index?.file;
  String? _name;
  bool _isSample = false;
  AnnotationPack? _pack;
  List<PackMatch> _matches = const [];
  bool _busy = false;
  String? _refusal;
  String? _packRefusal;
  String _query = '';
  int _page = 0;
  final _search = TextEditingController();

  /// The page's list and the line that names the loaded file (Q010): once
  /// a file is read, the notice above the buttons goes away while the list
  /// keeps its offset, which left a small window in the middle of the
  /// variants. The line naming the file is brought into view instead.
  final _scroll = ScrollController();
  final _buttonsKey = GlobalKey();
  final _loadedKey = GlobalKey();

  GenomeFilePicker get _picker =>
      widget.services.genomePicker ?? const SystemGenomeFilePicker();

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  void _use(VariantIndex index, String name, {required bool sample}) {
    final file = index.file;
    final pack = sample ? parsePack(samplePackText) : null;
    _revealLoadedNow();
    setState(() {
      // ClinVar is read against one file's rsIDs and only its matches are
      // kept, so they cannot be matched again for another file: they are
      // dropped, and a note asks to load ClinVar again (U048, P001 review
      // P-3). dbSNP stays: the whole summary is kept and matched against
      // the current file on every build.
      _clinvarCleared = _clinvarCleared || _clinvar != null;
      _clinvar = null;
      _clinvarRefusal = null;
      _clinvarLabel = null;
      _clinvarOnlyListed = false;
      _index = index;
      _name = name;
      _isSample = sample;
      _pack = pack;
      _matches = pack == null ? const [] : matchPack(file, pack);
      _refusal = null;
      _packRefusal = null;
      _query = '';
      _search.clear();
      _page = 0;
    });
    _showLoaded();
  }

  /// After the frame that shows a newly read file: the line naming it is
  /// scrolled just into view (no move when it already is). The page's head
  /// (the buttons and that line) is one box that is always built and laid
  /// out, however far down the list is (U047 review: laying out the whole
  /// list for one frame cost every card of a long page and could exceed
  /// the viewport's layout cycles). So when the line is out of the window,
  /// the buttons go to the top and the line into view in one step: no
  /// frame of the page's top or of any place between is painted (U047,
  /// Q010 review 1a).
  void _showLoaded([int tries = 3]) {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final c = _loadedKey.currentContext;
      if (!mounted || c == null || !c.mounted) return;
      if (_outOfWindow(c)) {
        final b = _buttonsKey.currentContext;
        if (b != null && b.mounted) await Scrollable.ensureVisible(b);
      }
      if (!c.mounted) return;
      await Scrollable.ensureVisible(
        c,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
      if (!c.mounted) return;
      await Scrollable.ensureVisible(
        c,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
      // The lazy list can still correct its offset on the next frame
      // (rows above laid out at last in a new font, U051): look again.
      if (tries > 1 && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final c = _loadedKey.currentContext;
          if (mounted && c != null && c.mounted && _outOfWindow(c)) {
            _showLoaded(tries - 1);
          }
        });
        WidgetsBinding.instance.scheduleFrame();
      }
    });
  }

  /// When a file is already shown and the line naming it is out of the
  /// window, the list moves to that line now, before the new file's frame
  /// (U048): dropping the ClinVar cards can make the page much shorter,
  /// and the list would otherwise be clamped to the new end and paint a
  /// place between the old one and the line. The head is one box at the
  /// top of the list, so the offsets read here stay right for the new
  /// file; [_showLoaded] corrects the rest after the frame. No-duration
  /// moves are made at once, without a frame between them.
  void _revealLoadedNow() {
    final c = _loadedKey.currentContext;
    if (c == null || !c.mounted || !_outOfWindow(c)) return;
    final b = _buttonsKey.currentContext;
    if (b != null && b.mounted) Scrollable.ensureVisible(b);
    Scrollable.ensureVisible(
      c,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    );
    Scrollable.ensureVisible(
      c,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    );
  }

  /// True when no part of [c] is inside the list's window.
  bool _outOfWindow(BuildContext c) {
    final box = c.findRenderObject();
    final list = _scroll.hasClients
        ? _scroll.position.context.notificationContext?.findRenderObject()
        : null;
    if (box is! RenderBox || list is! RenderBox) return false;
    if (!box.attached || !list.attached) return false;
    final top = box.localToGlobal(Offset.zero, ancestor: list).dy;
    return top + box.size.height <= 0 || top >= list.size.height;
  }

  Future<void> _choose() async {
    setState(() {
      _busy = true;
      _refusal = null;
    });
    try {
      final picked = await _picker.pick(title: S.of(context).geneticsChoose);
      if (picked == null) return;
      final Uint8List bytes;
      try {
        bytes = await picked.read();
      } finally {
        await _picker.release();
      }
      final parse = widget.parse;
      final index = parse != null
          ? VariantIndex.of(parse(bytes))
          : await compute(_parseBytes, bytes);
      if (mounted) {
        _use(index, cleanPackText(picked.name, max: 120), sample: false);
      }
    } on GenomeFormatError catch (e) {
      // The file already loaded, if any, stays as it was.
      if (mounted) setState(() => _refusal = e.code);
    } catch (_) {
      if (mounted) setState(() => _refusal = 'READ_FAILED');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<DbSnpVariant> _dbsnp = const [];
  String? _dbsnpRefusal;
  bool _onlyMissense = false;
  bool _onlyClinical = false;

  UniProtFile? _uniprot;

  /// Built once per file (R007): the gene index and each entry's folded
  /// search text, so a keystroke or rebuild never re-folds 20,000 entries.
  Map<String, List<UniProtEntry>> _uniprotByGene = const {};
  List<String> _uniprotFolded = const [];
  String? _uniprotRefusal;
  String _uniprotQuery = '';

  Future<void> _chooseUniProt() async {
    setState(() {
      _busy = true;
      _uniprotRefusal = null;
    });
    try {
      final picked = await _picker.pick(title: S.of(context).uniprotLoad);
      if (picked == null) return;
      final Uint8List bytes;
      try {
        bytes = await picked.read();
      } finally {
        await _picker.release();
      }
      final file = parseUniProtTsv(utf8.decode(bytes, allowMalformed: true));
      if (mounted) {
        setState(() {
          _uniprot = file;
          _uniprotByGene = file.byGene();
          _uniprotFolded = [
            for (final e in file.entries)
              foldForSearch(
                '${e.accession} ${e.genes.join(' ')} ${e.proteinNames}',
              ),
          ];
        });
      }
    } on UniProtFormatError catch (e) {
      if (mounted) setState(() => _uniprotRefusal = e.code);
    } catch (_) {
      if (mounted) setState(() => _uniprotRefusal = 'READ_FAILED');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Genes named by the loaded dbSNP and ClinVar files, upper case.
  Set<String> _comparisonGenes() => {
    for (final v in _dbsnp)
      for (final g in v.genes) g.toUpperCase(),
    for (final r in _clinvar?.records ?? const <ClinVarRecord>[])
      for (final g in r.gene.split(RegExp(r'[;,\s]+')))
        if (g.isNotEmpty) g.toUpperCase(),
  };

  ClinVarResult? _clinvar;
  String? _clinvarRefusal;
  int _clinvarProgress = 0;
  bool _clinvarOnlyListed = false;
  bool _clinvarReadingNow = false;
  String? _clinvarLabel;

  /// ClinVar results of an earlier file were dropped when another file was
  /// loaded (U048); a note asks to load ClinVar again.
  bool _clinvarCleared = false;

  Future<void> _chooseClinVar() async {
    final index = _index;
    if (index == null) return;
    setState(() {
      _busy = true;
      _clinvarRefusal = null;
      _clinvarProgress = 0;
    });
    try {
      final picked = await _picker.pick(title: S.of(context).clinvarLoad);
      if (picked == null) return;
      try {
        // The system chooser's stream is a Stream<Uint8List> at run time
        // (file_picker's readAsByteStream). Stream.transform checks its
        // transformer against that type, and the UTF-8 and gzip decoders
        // take List<int>: the read threw and was reported as unreadable
        // (Q012). Re-typed here so any picker's stream is a
        // Stream<List<int>>.
        Stream<List<int>> bytes =
            (picked.openRead?.call() ?? Stream.fromFuture(picked.read()))
                .map<List<int>>((chunk) => chunk);
        if (picked.name.toLowerCase().endsWith('.gz')) {
          if (!canGunzip) throw const ClinVarFormatError('GZ_HERE');
          bytes = gunzipStream(bytes);
        }
        // Lines are split with the length cap applied while reading, and a
        // file cut short (.gz or a last line cut off) is refused whole
        // (U049): nothing of it is counted or shown.
        final text = bytes.transform(const Utf8Decoder(allowMalformed: true));
        final wanted = index.byRsid.keys.toSet();
        if (mounted) setState(() => _clinvarReadingNow = true);
        final result = await readClinVarText(
          text,
          wanted,
          progress: (n) {
            if (mounted) setState(() => _clinvarProgress = n);
          },
        );
        // Only for the file it was read against (U048): results computed
        // for another file are never shown.
        if (mounted && identical(_index, index)) {
          setState(() {
            _clinvar = result;
            _clinvarLabel = null;
            _clinvarCleared = false;
          });
        }
      } finally {
        await _picker.release();
      }
    } on ClinVarFormatError catch (e) {
      if (mounted) setState(() => _clinvarRefusal = e.code);
    } on GzipIncompleteError {
      if (mounted) setState(() => _clinvarRefusal = 'INCOMPLETE');
    } catch (_) {
      if (mounted) setState(() => _clinvarRefusal = 'READ_FAILED');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _clinvarReadingNow = false;
        });
      }
    }
  }

  Future<void> _chooseDbSnp() async {
    setState(() {
      _busy = true;
      _dbsnpRefusal = null;
    });
    try {
      final picked = await _picker.pick(title: S.of(context).dbsnpLoad);
      if (picked == null) return;
      final Uint8List bytes;
      try {
        bytes = await picked.read();
      } finally {
        await _picker.release();
      }
      final variants = parseDbSnpSummary(
        utf8.decode(bytes, allowMalformed: true),
      );
      if (mounted) setState(() => _dbsnp = variants);
    } on DbSnpFormatError catch (e) {
      if (mounted) setState(() => _dbsnpRefusal = e.code);
    } catch (_) {
      if (mounted) setState(() => _dbsnpRefusal = 'READ_FAILED');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _choosePack() async {
    setState(() {
      _busy = true;
      _packRefusal = null;
    });
    try {
      final picked = await _picker.pick(title: S.of(context).geneticsPackLoad);
      if (picked == null) return;
      final Uint8List bytes;
      try {
        bytes = await picked.read();
      } finally {
        await _picker.release();
      }
      final pack = parsePack(utf8.decode(bytes, allowMalformed: true));
      final file = _file;
      if (mounted && file != null) {
        setState(() {
          _pack = pack;
          _matches = matchPack(file, pack);
        });
      }
    } on PackFormatError catch (e) {
      if (mounted) setState(() => _packRefusal = e.code);
    } catch (_) {
      if (mounted) setState(() => _packRefusal = 'READ_FAILED');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _clear() => setState(() {
    _index = null;
    _name = null;
    _isSample = false;
    _pack = null;
    _matches = const [];
    _refusal = null;
    _packRefusal = null;
    _dbsnp = const [];
    _dbsnpRefusal = null;
    _clinvar = null;
    _clinvarRefusal = null;
    _clinvarLabel = null;
    _clinvarOnlyListed = false;
    _clinvarCleared = false;
    _uniprotQuery = '';
    _query = '';
    _search.clear();
    _page = 0;
  });

  /// The search's rows (kept by the index per query), the page shown and
  /// the rows on it.
  ({List<Variant> rows, int page, int pages, List<Variant> shown}) _paging(
    VariantIndex index,
  ) {
    final rows = index.rows(_query);
    final pages = (rows.length / _pageSize).ceil().clamp(1, 1 << 30);
    final page = _page.clamp(0, pages - 1);
    final shown = rows.skip(page * _pageSize).take(_pageSize).toList();
    return (rows: rows, page: page, pages: pages, shown: shown);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final index = _index;
    final file = index?.file;
    final paging = index == null ? null : _paging(index);
    return Scaffold(
      appBar: AppBar(title: Text(s.geneticsTitle)),
      // One centred reading column on a wide window, the list itself
      // the full width so it scrolls anywhere (U039, U046).
      body: ReadingWidth.builder(
        builder: (context) {
          final pad = readingPadding(context, const EdgeInsets.all(16));
          final loaded = index == null || paging == null
              ? const <Widget>[]
              : _loaded(s, text, scheme, index, paging);
          return CustomScrollView(
            key: const ValueKey('screen-genetics'),
            controller: _scroll,
            // A screen reader hears the variant rows of this page as the
            // list's items ("1 of 50"), as it did when the page was a
            // ListView; the other boxes carry no index (P001).
            semanticChildCount: paging?.shown.length,
            slivers: [
              // The head, up to the line naming the file: one box, always
              // built and laid out, so [_showLoaded] can bring that line
              // into view from anywhere in one step (U047 review).
              SliverPadding(
                padding: pad.copyWith(bottom: 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _head(
                      s,
                      text,
                      scheme,
                      file,
                      loaded.take(_loadedHead).toList(),
                    ),
                  ),
                ),
              ),
              // The rest (variants, comparison cards) stays lazy.
              SliverPadding(
                padding: pad.copyWith(top: 0),
                sliver: SliverList.list(
                  addSemanticIndexes: false,
                  children: loaded.skip(_loadedHead).toList(),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// How many of [_loaded]'s first widgets belong to the head: the space
  /// above the line naming the file, and that line.
  static const int _loadedHead = 2;

  List<Widget> _head(
    S s,
    TextTheme text,
    ColorScheme scheme,
    GenomeFile? file,
    List<Widget> loadedHead,
  ) => [
    Text(s.geneticsIntro, style: text.bodyLarge),
    const SizedBox(height: 16),
    if (file == null) _notice(s, text, scheme),
    if (file == null) const SizedBox(height: 16),
    Wrap(
      key: _buttonsKey,
      spacing: 12,
      runSpacing: 8,
      children: [
        FilledButton.icon(
          key: const ValueKey('genetics-choose'),
          onPressed: _busy ? null : _choose,
          icon: const Icon(Icons.folder_open_outlined),
          label: Text(s.geneticsChoose),
        ),
        OutlinedButton(
          key: const ValueKey('genetics-sample'),
          onPressed: _busy
              ? null
              : () => _use(
                  VariantIndex.of(parseRawGenome(sampleGenomeText)),
                  'sample',
                  sample: true,
                ),
          child: Text(s.geneticsSample),
        ),
        if (file != null)
          TextButton(
            key: const ValueKey('genetics-clear'),
            onPressed: _busy ? null : _clear,
            child: Text(s.geneticsClear),
          ),
      ],
    ),
    if (_busy) ...[
      const SizedBox(height: 12),
      Row(
        children: [
          const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          // Wraps at 2× text on a phone (U047: it overflowed).
          Expanded(
            child: Semantics(liveRegion: true, child: Text(s.geneticsReading)),
          ),
        ],
      ),
    ],
    if (_refusal != null) ...[
      const SizedBox(height: 12),
      Semantics(
        liveRegion: true,
        child: Text(
          s.geneticsRefusal(_refusal!),
          key: const ValueKey('genetics-refusal'),
          style: text.bodyMedium?.copyWith(color: scheme.error),
        ),
      ),
    ],
    ...loadedHead,
  ];

  Widget _notice(S s, TextTheme text, ColorScheme scheme) => Container(
    key: const ValueKey('genetics-notice'),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: scheme.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: scheme.outlineVariant),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(s.geneticsNoticeTitle, style: text.titleMedium),
        ),
        const SizedBox(height: 8),
        for (final line in s.geneticsNotices)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('•  '),
                Expanded(child: Text(line, style: text.bodyMedium)),
              ],
            ),
          ),
      ],
    ),
  );

  List<Widget> _loaded(
    S s,
    TextTheme text,
    ColorScheme scheme,
    VariantIndex index,
    ({List<Variant> rows, int page, int pages, List<Variant> shown}) paging,
  ) {
    final f = index.file;
    final (:rows, :page, :pages, :shown) = paging;
    final from = rows.isEmpty ? 0 : page * _pageSize + 1;
    final to = (page * _pageSize + _pageSize).clamp(0, rows.length);
    String kv(String k, String v) => '$k: $v';
    return [
      const SizedBox(height: 20),
      KeyedSubtree(
        key: _loadedKey,
        // The file's name, shown whole on its line, or broken at its own
        // `_ - .` and spaces when wider than the line at 0.8 of the
        // person's size; never smaller (U051, U050 FU-2). Display only.
        child: WholeWordText(
          _isSample
              ? s.geneticsSampleLoaded
              : s.geneticsLoadedFrom(_name ?? ''),
          textKey: const ValueKey('genetics-loaded-from'),
          style: text.titleMedium,
          codes: true,
          isCode: fileNameWords(_isSample ? '' : _name ?? ''),
        ),
      ),
      const SizedBox(height: 4),
      Text(
        s.geneticsKeptOnly,
        key: const ValueKey('genetics-kept-only'),
        style: text.bodySmall?.copyWith(color: scheme.outline),
      ),
      const SizedBox(height: 12),
      Column(
        key: const ValueKey('genetics-summary'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(kv(s.geneticsFormat, f.vendorHint ?? f.source.label)),
          Text(kv(s.geneticsBuild, f.build ?? s.geneticsBuildNotStated)),
          Text(kv(s.geneticsTotal, '${f.total}')),
          Text(kv(s.geneticsRead, '${f.calledCount}')),
          Text(kv(s.geneticsNotRead, '${f.noCallCount}')),
          if (f.invalidCount > 0)
            Text(kv(s.geneticsUnreadableLines, '${f.invalidCount}')),
          if (f.duplicateCount > 0)
            Text(kv(s.geneticsRepeated, '${f.duplicateCount}')),
        ],
      ),
      if (f.invalidSample.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(
          [
            for (final i in f.invalidSample.take(5))
              s.geneticsInvalidLine(
                i.lineNumber,
                s.geneticsInvalidReason(i.reason),
              ),
          ].join('\n'),
          key: const ValueKey('genetics-invalid-lines'),
          style: text.bodySmall?.copyWith(color: scheme.outline),
        ),
      ],
      const SizedBox(height: 12),
      Text(s.geneticsChromosomes, style: text.titleSmall),
      const SizedBox(height: 4),
      Wrap(
        spacing: 12,
        runSpacing: 4,
        children: [
          for (final e in f.perChromosome.entries)
            Text('${e.key}: ${e.value}', style: text.bodySmall),
        ],
      ),
      const SizedBox(height: 20),
      WholeLabelField(
        label: s.geneticsSearchHint,
        reserve: 48,
        field: (labelText) => TextField(
          key: const ValueKey('genetics-search'),
          controller: _search,
          // Typed ids stay out of the keyboard's learned words.
          autocorrect: false,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: false,
          decoration: InputDecoration(
            labelText: labelText,
            prefixIcon: const TextIcon(Icons.search, size: 24),
          ),
          onChanged: (v) => setState(() {
            _query = v;
            _page = 0;
          }),
        ),
      ),
      const SizedBox(height: 8),
      if (rows.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(
            s.geneticsNoMatches,
            key: const ValueKey('genetics-no-matches'),
          ),
        )
      else
        for (var i = 0; i < shown.length; i++)
          IndexedSemantics(
            index: i,
            child: _variantRow(s, text, scheme, shown[i]),
          ),
      const SizedBox(height: 8),
      // A Wrap, not a Row: at large text the two buttons and the range do
      // not fit side by side on a phone.
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          TextButton(
            key: const ValueKey('genetics-prev'),
            onPressed: page > 0 ? () => setState(() => _page = page - 1) : null,
            child: Text(s.geneticsPrev),
          ),
          Text(
            s.geneticsRange(from, to, rows.length),
            key: const ValueKey('genetics-range'),
            textAlign: TextAlign.center,
          ),
          TextButton(
            key: const ValueKey('genetics-next'),
            onPressed: page < pages - 1
                ? () => setState(() => _page = page + 1)
                : null,
            child: Text(s.geneticsNext),
          ),
        ],
      ),
      const SizedBox(height: 24),
      ..._packSection(s, text, scheme),
      const SizedBox(height: 24),
      ..._dbsnpSection(s, text, scheme, index.byRsid),
      const SizedBox(height: 24),
      ..._clinvarSection(s, text, scheme, index.byRsid),
      const SizedBox(height: 24),
      ..._uniprotSection(s, text, scheme),
    ];
  }

  Widget _variantRow(S s, TextTheme text, ColorScheme scheme, Variant v) {
    final call = v.call;
    // A word is never broken inside (U042): "belirlenemedi" broke in half
    // at 2× text on a small phone (Q010); drawn just small enough instead.
    final genotype = WholeWordText(
      call ?? s.geneticsNotReadShort,
      textAlign: TextAlign.end,
      style: call == null
          ? text.bodyMedium?.copyWith(color: scheme.outline)
          : text.titleSmall?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
    );
    return Semantics(
      label: s.geneticsRowSpoken(v.rsid, v.chromosome, v.position, call),
      excludeSemantics: true,
      child: Container(
        key: ValueKey('variant-${v.rsid}-${v.position}'),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
        ),
        // Two lines, not four cramped columns: the rsID and the genotype on
        // the first, the place in the genome on the second. It holds at 320 dp
        // and at large text, and reads the same on a wide window.
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                // An rsID is one word of up to a dozen characters: kept
                // whole as the call beside it (Q010 review).
                Expanded(child: WholeWordText(v.rsid, codes: true)),
                const SizedBox(width: 12),
                Flexible(child: genotype),
              ],
            ),
            Text(
              '${s.geneticsChromosomeShort} ${v.chromosome} · ${v.position}',
              style: text.bodySmall?.copyWith(
                color: scheme.outline,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _packSection(S s, TextTheme text, ColorScheme scheme) {
    final pack = _pack;
    return [
      Semantics(
        header: true,
        child: Text(s.geneticsPackTitle, style: text.titleMedium),
      ),
      const SizedBox(height: 4),
      Text(
        s.geneticsPackNote,
        key: const ValueKey('genetics-pack-note'),
        style: text.bodySmall?.copyWith(color: scheme.outline),
      ),
      const SizedBox(height: 8),
      OutlinedButton(
        key: const ValueKey('genetics-pack-load'),
        onPressed: _busy ? null : _choosePack,
        child: Text(s.geneticsPackLoad),
      ),
      if (_packRefusal != null) ...[
        const SizedBox(height: 8),
        Semantics(
          liveRegion: true,
          child: Text(
            s.geneticsPackRefusal(_packRefusal!),
            key: const ValueKey('genetics-pack-refusal'),
            style: text.bodyMedium?.copyWith(color: scheme.error),
          ),
        ),
      ],
      if (pack != null) ...[
        const SizedBox(height: 12),
        Text(pack.name, style: text.titleSmall),
        if (pack.synthetic)
          Text(
            s.geneticsPackSynthetic,
            key: const ValueKey('genetics-pack-synthetic'),
            style: text.bodySmall?.copyWith(fontWeight: FontWeight.w600),
          ),
        Text(
          '${s.geneticsPackLicence}: ${pack.licence}',
          style: text.bodySmall?.copyWith(color: scheme.outline),
        ),
        const SizedBox(height: 8),
        if (_matches.isEmpty)
          Text(s.geneticsPackNone, key: const ValueKey('genetics-pack-none'))
        else
          for (final m in _matches) _matchCard(s, text, scheme, m, pack),
      ],
    ];
  }

  List<Widget> _dbsnpSection(
    S s,
    TextTheme text,
    ColorScheme scheme,
    Map<String, Variant> byId,
  ) {
    final matches = [
      for (final d in _dbsnp)
        if (byId.containsKey(d.rsid))
          if ((!_onlyMissense || d.isMissense) &&
              (!_onlyClinical || d.hasClinical))
            compareWithDbSnp(d, byId[d.rsid]!.call),
    ];
    final inFile = _dbsnp.where((d) => byId.containsKey(d.rsid)).length;
    return [
      Semantics(
        header: true,
        child: Text(s.dbsnpTitle, style: text.titleMedium),
      ),
      const SizedBox(height: 4),
      Text(
        s.dbsnpHow,
        key: const ValueKey('dbsnp-how'),
        style: text.bodySmall?.copyWith(color: scheme.outline),
      ),
      const SizedBox(height: 8),
      OutlinedButton(
        key: const ValueKey('dbsnp-load'),
        onPressed: _busy ? null : _chooseDbSnp,
        child: Text(s.dbsnpLoad),
      ),
      if (_dbsnpRefusal != null) ...[
        const SizedBox(height: 8),
        Semantics(
          liveRegion: true,
          child: Text(
            s.dbsnpRefusal(_dbsnpRefusal!),
            key: const ValueKey('dbsnp-refusal'),
            style: text.bodyMedium?.copyWith(color: scheme.error),
          ),
        ),
      ],
      if (_dbsnp.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(
          s.dbsnpCounts(_dbsnp.length, inFile),
          key: const ValueKey('dbsnp-counts'),
          style: text.titleSmall,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            WholeChip.choice(
              key: const ValueKey('dbsnp-only-missense'),
              label: s.dbsnpOnlyMissense,
              selected: _onlyMissense,
              onSelected: (v) => setState(() => _onlyMissense = v),
            ),
            WholeChip.choice(
              key: const ValueKey('dbsnp-only-clinical'),
              label: s.dbsnpOnlyClinical,
              selected: _onlyClinical,
              onSelected: (v) => setState(() => _onlyClinical = v),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          s.dbsnpNote,
          key: const ValueKey('dbsnp-note'),
          style: text.bodySmall?.copyWith(color: scheme.outline),
        ),
        const SizedBox(height: 8),
        if (matches.isEmpty)
          Text(s.dbsnpNone, key: const ValueKey('dbsnp-none'))
        else
          for (final m in matches.take(200)) _dbsnpCard(s, text, scheme, m),
        if (matches.length > 200) Text(s.dbsnpMore(200, matches.length)),
      ],
    ];
  }

  List<Widget> _clinvarSection(
    S s,
    TextTheme text,
    ColorScheme scheme,
    Map<String, Variant> byId,
  ) {
    final result = _clinvar;
    final labels = <String>{
      for (final r in result?.records ?? const <ClinVarRecord>[])
        if (r.significance.isNotEmpty) r.significance,
    }.toList()..sort();
    DbSnpCall? callOf(ClinVarRecord r) =>
        r.reference == null || r.alternate == null
        ? null
        : compareWithDbSnp(
            DbSnpVariant(
              rsid: r.rsid,
              reference: r.reference,
              alternates: [r.alternate!],
            ),
            byId[r.rsid]?.call,
          ).call;
    // Entries where the file lists ClinVar's alternate allele come first.
    final shown =
        [
          for (final r in result?.records ?? const <ClinVarRecord>[])
            if ((_clinvarLabel == null || r.significance == _clinvarLabel) &&
                (!_clinvarOnlyListed || callOf(r) == DbSnpCall.listsAlternate))
              r,
        ]..sort((a, b) {
          int rank(ClinVarRecord r) =>
              callOf(r) == DbSnpCall.listsAlternate ? 0 : 1;
          final c = rank(a).compareTo(rank(b));
          return c != 0 ? c : a.significance.compareTo(b.significance);
        });
    return [
      Semantics(
        header: true,
        child: Text(s.clinvarTitle, style: text.titleMedium),
      ),
      const SizedBox(height: 4),
      Text(
        canGunzip ? s.clinvarHow : '${s.clinvarHow} ${s.clinvarHowWeb}',
        key: const ValueKey('clinvar-how'),
        style: text.bodySmall?.copyWith(color: scheme.outline),
      ),
      const SizedBox(height: 8),
      OutlinedButton(
        key: const ValueKey('clinvar-load'),
        onPressed: _busy ? null : _chooseClinVar,
        child: Text(s.clinvarLoad),
      ),
      // A bar from the start; the line count is shown, not announced each
      // time (a full file has millions of lines).
      if (_busy && _clinvarReadingNow) ...[
        const SizedBox(height: 8),
        const LinearProgressIndicator(key: ValueKey('clinvar-progress')),
        if (_clinvarProgress > 0) Text(s.clinvarReading(_clinvarProgress)),
      ],
      if (_clinvarCleared && result == null) ...[
        const SizedBox(height: 8),
        Semantics(
          liveRegion: true,
          // Whole words (U042): "karşılaştırmak" is wider than a 320 dp
          // line at 2× text in OpenDyslexic (U048 review).
          child: WholeWordText(
            s.clinvarClearedForNewFile,
            key: const ValueKey('clinvar-cleared'),
            style: text.bodyMedium,
          ),
        ),
      ],
      if (_clinvarRefusal != null) ...[
        const SizedBox(height: 8),
        Semantics(
          liveRegion: true,
          // Whole words (U042): the reason for a file cut short is long.
          child: WholeWordText(
            s.clinvarRefusal(_clinvarRefusal!),
            key: const ValueKey('clinvar-refusal'),
            style: text.bodyMedium?.copyWith(color: scheme.error),
          ),
        ),
        // An earlier complete result stays (D-058); said here, so its counts
        // below are not read as the refused file's (Q013).
        if (result != null) ...[
          const SizedBox(height: 4),
          Semantics(
            liveRegion: true,
            child: WholeWordText(
              s.clinvarEarlierKept,
              key: const ValueKey('clinvar-earlier-kept'),
              style: text.bodyMedium,
            ),
          ),
        ],
      ],
      if (result != null) ...[
        const SizedBox(height: 12),
        Text(
          s.clinvarCounts(result.linesRead, result.records.length),
          key: const ValueKey('clinvar-counts'),
          style: text.titleSmall,
        ),
        if (result.capped) Text(s.clinvarCapped(maxClinVarMatches)),
        const SizedBox(height: 8),
        Text(
          s.clinvarNote,
          key: const ValueKey('clinvar-note'),
          style: text.bodySmall?.copyWith(color: scheme.outline),
        ),
        const SizedBox(height: 8),
        WholeChip.choice(
          key: const ValueKey('clinvar-only-listed'),
          label: s.clinvarOnlyListed,
          selected: _clinvarOnlyListed,
          onSelected: (v) => setState(() => _clinvarOnlyListed = v),
        ),
        const SizedBox(height: 8),
        if (labels.length > 1)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              WholeChip.choice(
                key: const ValueKey('clinvar-label-all'),
                label: s.trendRange('all'),
                selected: _clinvarLabel == null,
                onSelected: (_) => setState(() => _clinvarLabel = null),
              ),
              for (final l in labels)
                WholeChip.choice(
                  key: ValueKey('clinvar-label-$l'),
                  label: l,
                  selected: _clinvarLabel == l,
                  onSelected: (_) => setState(() => _clinvarLabel = l),
                ),
            ],
          ),
        const SizedBox(height: 8),
        if (shown.isEmpty)
          Text(s.clinvarNone, key: const ValueKey('clinvar-none'))
        else
          for (final r in shown.take(200))
            _clinvarCard(s, text, scheme, r, byId[r.rsid]?.call),
        if (shown.length > 200) Text(s.clinvarMore(200, shown.length)),
      ],
    ];
  }

  List<Widget> _uniprotSection(S s, TextTheme text, ColorScheme scheme) {
    final file = _uniprot;
    final genes = _comparisonGenes();
    final byGene = _uniprotByGene;
    final List<UniProtEntry> shown;
    if (file == null) {
      shown = const [];
    } else if (_uniprotQuery.isNotEmpty) {
      final q = foldForSearch(_uniprotQuery);
      shown = [
        for (var i = 0; i < file.entries.length; i++)
          if (_uniprotFolded[i].contains(q)) file.entries[i],
      ];
    } else {
      final seen = <String>{};
      shown = [
        for (final g in genes.toList()..sort())
          for (final e in byGene[g] ?? const <UniProtEntry>[])
            if (seen.add(e.accession)) e,
      ];
    }
    return [
      Semantics(
        header: true,
        child: Text(s.uniprotTitle, style: text.titleMedium),
      ),
      const SizedBox(height: 4),
      Text(
        s.uniprotHow,
        key: const ValueKey('uniprot-how'),
        style: text.bodySmall?.copyWith(color: scheme.outline),
      ),
      const SizedBox(height: 8),
      OutlinedButton(
        key: const ValueKey('uniprot-load'),
        onPressed: _busy ? null : _chooseUniProt,
        child: Text(s.uniprotLoad),
      ),
      if (_uniprotRefusal != null) ...[
        const SizedBox(height: 8),
        Semantics(
          liveRegion: true,
          child: Text(
            s.uniprotRefusal(_uniprotRefusal!),
            key: const ValueKey('uniprot-refusal'),
            style: text.bodyMedium?.copyWith(color: scheme.error),
          ),
        ),
      ],
      if (file != null) ...[
        const SizedBox(height: 12),
        Text(
          s.uniprotCounts(file.entries.length, file.skipped + file.capped),
          key: const ValueKey('uniprot-counts'),
          style: text.titleSmall,
        ),
        const SizedBox(height: 4),
        Text(
          s.uniprotNote,
          key: const ValueKey('uniprot-note'),
          style: text.bodySmall?.copyWith(color: scheme.outline),
        ),
        const SizedBox(height: 8),
        WholeLabelField(
          label: s.uniprotSearch,
          field: (labelText) => TextField(
            key: const ValueKey('uniprot-search'),
            decoration: InputDecoration(
              labelText: labelText,
              border: const OutlineInputBorder(),
            ),
            onChanged: (v) => setState(() => _uniprotQuery = v.trim()),
          ),
        ),
        const SizedBox(height: 8),
        if (shown.isEmpty)
          Text(
            _uniprotQuery.isEmpty && genes.isEmpty
                ? s.uniprotNoGenes
                : s.uniprotNone,
            key: const ValueKey('uniprot-none'),
          )
        else
          for (final e in shown.take(100)) _uniprotCard(s, text, scheme, e),
        if (shown.length > 100) Text(s.clinvarMore(100, shown.length)),
      ],
    ];
  }

  Widget _uniprotCard(
    S s,
    TextTheme text,
    ColorScheme scheme,
    UniProtEntry e,
  ) => MergeSemantics(
    child: Container(
      key: ValueKey('uniprot-${e.accession}'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            [
              if (e.genes.isNotEmpty) e.genes.first,
              e.accession,
              if (e.reviewed.isNotEmpty) e.reviewed,
            ].join(' · '),
            style: text.titleSmall,
          ),
          if (e.proteinNames.isNotEmpty) Text(e.proteinNames),
          if (e.function.isNotEmpty)
            Text(
              e.function,
              style: text.bodySmall,
              maxLines: 6,
              overflow: TextOverflow.ellipsis,
            ),
          Text(
            [
              if (e.organism.isNotEmpty) e.organism,
              if (e.genes.length > 1) e.genes.skip(1).join(', '),
            ].join(' · '),
            style: text.bodySmall?.copyWith(color: scheme.outline),
          ),
        ],
      ),
    ),
  );

  Widget _clinvarCard(
    S s,
    TextTheme text,
    ColorScheme scheme,
    ClinVarRecord r,
    String? genotype,
  ) {
    final comparison = r.reference == null || r.alternate == null
        ? null
        : compareWithDbSnp(
            DbSnpVariant(
              rsid: r.rsid,
              reference: r.reference,
              alternates: [r.alternate!],
            ),
            genotype,
          );
    final letters = comparison == null
        ? null
        : lettersShowing(comparison, r.alternate!);
    // One item for a screen reader: the card is read as a whole (G-66).
    return MergeSemantics(
      child: Container(
        key: ValueKey('clinvar-${r.rsid}-${r.variationId}'),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              [r.rsid, if (r.gene.isNotEmpty) r.gene].join(' · '),
              style: text.titleSmall,
            ),
            Text(
              s.clinvarGenotype(genotype ?? s.geneticsNotReadShort),
              key: ValueKey('clinvar-genotype-${r.rsid}-${r.variationId}'),
              style: text.titleMedium?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (comparison != null)
              Text(
                s.dbsnpCall(
                  comparison.call.name,
                  comparison.alternatesListed.join(', '),
                ),
              ),
            if (letters != null)
              Text(
                s.clinvarLetters(
                  r.alternate!,
                  letters.showing,
                  letters.letters,
                ),
                key: ValueKey('clinvar-letters-${r.rsid}-${r.variationId}'),
              ),
            if (r.reference != null && r.alternate != null)
              Text(
                s.clinvarAlleles(r.reference!, r.alternate!, r.assembly),
                style: text.bodySmall,
              ),
            Text(
              s.clinvarSignificance(
                r.significance.isEmpty ? '—' : r.significance,
              ),
              key: ValueKey('clinvar-sig-${r.rsid}-${r.variationId}'),
              style: text.bodySmall,
            ),
            if (r.reviewStatus.isNotEmpty)
              Text(s.clinvarReview(r.reviewStatus), style: text.bodySmall),
            if (r.conditions.isNotEmpty)
              Text(
                s.clinvarConditions(r.conditions),
                style: text.bodySmall,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            Text(
              [
                if (r.chromosome.isNotEmpty) '${r.chromosome}:${r.position}',
                r.assembly,
                'VCV ${r.variationId}',
              ].where((x) => x.isNotEmpty).join(' · '),
              style: text.bodySmall?.copyWith(color: scheme.outline),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dbsnpCard(S s, TextTheme text, ColorScheme scheme, DbSnpMatch m) {
    final v = m.variant;
    return Container(
      key: ValueKey('dbsnp-${v.rsid}'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text([v.rsid, ...v.genes].join(' · '), style: text.titleSmall),
          Text(
            m.genotype ?? s.geneticsNotReadShort,
            style: text.titleMedium?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 4),
          Text(s.dbsnpCall(m.call.name, m.alternatesListed.join(', '))),
          if (v.reference != null)
            Text(
              s.dbsnpAlleles(v.reference!, v.alternates.join(', ')),
              style: text.bodySmall,
            ),
          if (v.consequences.isNotEmpty)
            Text(
              s.dbsnpConsequence(v.consequences.join(', ')),
              style: text.bodySmall,
            ),
          Text(
            v.clinical.isEmpty
                ? s.dbsnpNoClinical
                : s.dbsnpClinical(v.clinical.join(', ')),
            key: ValueKey('dbsnp-clinical-${v.rsid}'),
            style: text.bodySmall,
          ),
          if (v.positions.isNotEmpty)
            Text(
              v.positions.join(' · '),
              style: text.bodySmall?.copyWith(color: scheme.outline),
            ),
        ],
      ),
    );
  }

  Widget _matchCard(
    S s,
    TextTheme text,
    ColorScheme scheme,
    PackMatch m,
    AnnotationPack pack,
  ) {
    final e = m.entry;
    return Container(
      key: ValueKey('match-${e.rsid}-${m.variant.position}'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${e.rsid} · ${e.gene}', style: text.titleSmall),
          Text(
            m.variant.call ?? s.geneticsNotReadShort,
            style: text.titleMedium?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 4),
          Text(s.geneticsMatchKind(m.kind.name, allele: e.allele)),
          const SizedBox(height: 4),
          Text('“${e.statement}”', style: text.bodyMedium),
          const SizedBox(height: 4),
          Text(
            [
              '${s.geneticsPackSource}: ${e.source}',
              e.sourceId,
              e.sourceDate,
              if (e.evidence.isNotEmpty) e.evidence,
            ].join(' · '),
            style: text.bodySmall?.copyWith(color: scheme.outline),
          ),
          Text(
            s.geneticsBuildNote(m.buildNote, pack.build),
            style: text.bodySmall?.copyWith(color: scheme.outline),
          ),
        ],
      ),
    );
  }
}
