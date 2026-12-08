import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show CacheExtentStyle, RenderAbstractViewport, RenderViewportBase;
import 'package:flutter/semantics.dart' show SemanticsService;

import '../../l10n/strings.dart';
import '../theme/spacing.dart';
import 'text_icon.dart';
import 'whole_chip.dart';

/// A bottom-sheet form whose fields scroll while its buttons stay in view
/// (G-74): Save and Cancel never scroll away under long forms, large text
/// or a narrow window. The keyboard, when open, lifts the whole sheet; the
/// system's bottom area is kept clear otherwise (never both).
class SheetFrame extends StatelessWidget {
  const SheetFrame({super.key, required this.fields, required this.actions});

  final List<Widget> fields;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final bottom = keyboard > 0
        ? keyboard
        : MediaQuery.viewPaddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: fields,
              ),
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Wrap(spacing: 8, runSpacing: 8, children: actions),
          ),
        ],
      ),
    );
  }
}

/// One focus node per text field of a form sheet, by the field name an
/// `InputError` carries (G-73). After a refused save the field the error is
/// about takes keyboard focus and is scrolled into view, so a keyboard or
/// screen-reader user lands on it. An error on no text field takes no
/// focus; its line is brought into view by [InViewWhenShown].
class FieldFocus {
  final _nodes = <String, FocusNode>{};

  FocusNode operator [](String field) =>
      _nodes.putIfAbsent(field, () => FocusNode(debugLabel: field));

  /// After the next frame (the error is shown by then), if [state] is still
  /// mounted, focuses [field] and brings it into view.
  void focusAfterFrame(State state, String? field) {
    final node = field == null ? null : _nodes[field];
    if (node == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!state.mounted) return;
      node.requestFocus();
      final target = node.context;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          alignment: 0.2,
          duration: const Duration(milliseconds: 200),
        );
      }
    });
  }

  /// Whether an error on [field] is brought into view with its field: a
  /// text field of the sheet holds its node. An error on no field, or on
  /// one without a text box (Nutrition's label basis is a row of chips), is
  /// not, so its line is ([InViewWhenShown]; Q016 review).
  bool brings(String? field) => field != null && _nodes.containsKey(field);

  void dispose() {
    for (final n in _nodes.values) {
      n.dispose();
    }
  }
}

/// A line about a save that did not land, on no field (U052, S003: "Not
/// saved: …", "Storage failed: …"; I003: the import's "Nothing was saved
/// …"), scrolled just into view after the frame it appears in, and again
/// when its words change (Q016). The line appears under the last field,
/// above the button that was pressed: on a long sheet (at 1× on 320 dp
/// already Conditions, Nutrition and the Medications item) or at 2× text
/// it was below the view, so pressing Save seemed to do nothing. The view
/// moves only as far as needed, without animation; focus stays where it
/// was, and the line is still read out as a live region. A new [attempt]
/// brings it into view again with the same words (Q016 review: the same
/// refusal, pressed again after scrolling up, showed nothing new).
///
/// A new [attempt] with the same words is also said again, once (U053):
/// a live region is read out only when its words change, so the same
/// refusal twice was silent the second time. Where the platform takes
/// announcements (`MediaQuery.supportsAnnounceOf`: iOS, web) the words are
/// announced after the frame, in the text direction around the line (on
/// iOS [iosAnnounceDelay] later, as Flutter's own [Form] waits, so the
/// double tap and the scroll do not cut it off); where it does not
/// (Android) the line's subtree is built afresh, a new live region that is
/// read out as the first refusal was. Never both, and the first showing
/// and changed words are left to the live region alone. A line that only
/// repeats an error on a field (not [active]) is not said again: that
/// field takes focus.
class InViewWhenShown extends StatefulWidget {
  const InViewWhenShown({
    super.key,
    required this.message,
    required this.child,
    this.active = true,
    this.attempt = 0,
    this.sayAgain = true,
    this.field,
  });

  /// The words shown; a change brings the line into view again.
  final String message;
  final Widget child;

  /// False while the line repeats an error on a field: that field is
  /// brought into view with its focus ([FieldFocus]), not this line.
  final bool active;

  /// How many times the sheet's save was answered; a change brings the line
  /// into view again even when its words are the same, and says them again.
  final int attempt;

  /// False where every answer already reaches a screen reader as a new
  /// line (U054: the Timeline's line under "Entered in error" and "Delete",
  /// whose answer comes while the confirming dialog hides the page from
  /// screen readers, so the line is a new node when the dialog closes):
  /// a new [attempt] then only brings it into view.
  final bool sayAgain;

  /// The field the line is about, right above it ([FieldRefusal], Q017):
  /// brought into view with the line when both fit in the view, so the
  /// person sees what was not saved next to why. When they do not fit
  /// (2× text on a phone), the line alone, as before.
  final GlobalKey? field;

  @override
  State<InViewWhenShown> createState() => _InViewWhenShownState();
}

/// How long a line is kept in view after it is shown (Q017): the page
/// can still move under it then. A field whose helper text gives way to a
/// refusal shrinks when its fade ends (Flutter's [InputDecorator], 167 ms),
/// which moved a Timeline correction's refusal, brought into view a frame
/// before, back out of it (the screen matrix saw 36 dp of it left, at 1×);
/// and a line answered while a dialog closes joins the semantics tree only
/// when the dialog has gone (150 ms), with a stale place there.
const Duration keepInViewFor = Duration(milliseconds: 600);

/// How long iOS waits before a repeat is announced (U053 review), as
/// Flutter's [Form] waits before it announces an error: an announcement in
/// the frame of the double tap and the scroll can be cut off by VoiceOver.
const Duration iosAnnounceDelay = Duration(seconds: 1);

class _InViewWhenShownState extends State<InViewWhenShown>
    with AutomaticKeepAliveClientMixin {
  /// Kept while shown (Q017): in a lazy list (the Medications page, the
  /// Timeline, Today) a card scrolled far away was dropped and built afresh
  /// when scrolled back to, and its line, "shown" again, pulled the page to
  /// itself (the screen matrix at 2× text: scrolling toward the item above
  /// a plan's refusal jumped the page 2,200 px down to the line). The line
  /// is shown once, when its answer comes; the list keeps its card.
  @override
  bool get wantKeepAlive => true;

  /// Bumped to build the line's live region afresh (no announcements).
  int _fresh = 0;

  /// The delayed announcement on iOS, until it is sent; cancelled by a
  /// newer attempt, new words or the line going away.
  Timer? _announce;

  @override
  void dispose() {
    _announce?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _bringIntoView();
  }

  @override
  void didUpdateWidget(InViewWhenShown old) {
    super.didUpdateWidget(old);
    if (old.attempt != widget.attempt || old.message != widget.message) {
      _announce?.cancel();
      _announce = null;
    }
    if (old.attempt != widget.attempt &&
        old.message == widget.message &&
        widget.active &&
        widget.sayAgain &&
        !_outsideSemantics()) {
      _sayAgain();
    }
    if (old.message != widget.message ||
        old.attempt != widget.attempt ||
        !old.active) {
      _bringIntoView();
    }
  }

  /// Which showing the frames being watched belong to ([_keep]); a newer
  /// one ends the older watch.
  int _showing = 0;

  void _bringIntoView() {
    if (!widget.active) return;
    final showing = ++_showing;
    WidgetsBinding.instance.addPostFrameCallback((stamp) {
      if (!mounted || showing != _showing) return;
      _reveal();
      _refreshSemantics();
      _keep(showing, stamp, _pixels());
    });
  }

  /// Its end into view (it appears under the last field, above Save), its
  /// [InViewWhenShown.field] when both fit, then its start, which wins for
  /// a line taller than the view.
  void _reveal() {
    Scrollable.ensureVisible(
      context,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    );
    final field = widget.field?.currentContext;
    if (field != null && _fitsWith(field)) {
      Scrollable.ensureVisible(
        field,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
    }
    Scrollable.ensureVisible(
      context,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    );
  }

  /// [b]'s box in the view that scrolls the line, the view's extent along
  /// its axis, and whether that axis is vertical; null outside a view.
  (Rect, double, bool)? _inViewOf(RenderObject? b) {
    final line = context.findRenderObject();
    final scrollable = Scrollable.maybeOf(context);
    if (b is! RenderBox || !b.hasSize || line is! RenderBox) return null;
    if (scrollable == null) return null;
    final viewport = RenderAbstractViewport.maybeOf(line);
    if (viewport is! RenderBox) return null;
    final box = viewport as RenderBox;
    if (!box.hasSize) return null;
    final vertical =
        axisDirectionToAxis(scrollable.axisDirection) == Axis.vertical;
    final r = MatrixUtils.transformRect(
      b.getTransformTo(box),
      Offset.zero & b.size,
    );
    return (r, vertical ? box.size.height : box.size.width, vertical);
  }

  /// The line and [field] from the start of the one to the end of the
  /// other: no longer than the view.
  bool _fitsWith(BuildContext field) {
    final line = _inViewOf(context.findRenderObject());
    final other = _inViewOf(field.findRenderObject());
    if (line == null || other == null) return false;
    final (a, extent, vertical) = line;
    final both = a.expandToInclude(other.$1);
    return (vertical ? both.height : both.width) <= extent;
  }

  /// The scroll offset of the line's nearest view, or null.
  double? _pixels() {
    final p = Scrollable.maybeOf(context)?.position;
    return p != null && p.hasPixels ? p.pixels : null;
  }

  /// Whether the line lies wholly in its view (its start, when it is
  /// longer than the view).
  bool _inView() {
    final line = _inViewOf(context.findRenderObject());
    if (line == null) return true;
    final (r, extent, vertical) = line;
    final (start, end) = vertical ? (r.top, r.bottom) : (r.left, r.right);
    const slack = 0.5;
    if (end - start > extent) return start.abs() <= slack;
    return start >= -slack && end <= extent + slack;
  }

  /// Whether the line's [InViewWhenShown.field] would fit in the view with
  /// it but starts outside it (its helper gave way after the line was
  /// shown, so now both fit).
  bool _fieldOut() {
    final field = widget.field?.currentContext;
    if (field == null || !_fitsWith(field)) return false;
    final f = _inViewOf(field.findRenderObject());
    if (f == null) return false;
    final (r, _, vertical) = f;
    return (vertical ? r.top : r.left) < -0.5;
  }

  /// For [keepInViewFor] after the line was shown (Q017): after each frame
  /// in that time the line is brought into view again if the page moved
  /// under it (the view itself was not scrolled: a person's scroll ends
  /// this), and its semantics are refreshed ([_refreshSemantics]), since
  /// its place can change in frames after the first: a field above it
  /// shrinks, or a dialog that hid the page goes and the line joins the
  /// semantics tree. A frame is asked for while the time lasts, so the
  /// last refresh is sent even when nothing else moves.
  void _keep(int showing, Duration start, double? pixels) {
    WidgetsBinding.instance.addPostFrameCallback((stamp) {
      if (!mounted || showing != _showing || !widget.active) return;
      if (stamp - start > keepInViewFor) return;
      final position = Scrollable.maybeOf(context)?.position;
      var now = _pixels();
      // Moved by someone else (a person's scroll): leave the view alone.
      // Held at its end because the page got shorter under it is not a
      // scroll (the view keeps its end in place, as at a sheet's Save).
      final clamped =
          position != null &&
          pixels != null &&
          now != null &&
          pixels > now &&
          now == position.maxScrollExtent;
      if (now != pixels && !clamped) return;
      if (!_inView() || _fieldOut()) {
        _reveal();
        now = _pixels();
      }
      _refreshSemantics();
      _keep(showing, start, now);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  /// Marks the line and every render object between it and the outermost
  /// view that scrolls it for a semantics update (U056). After the view
  /// changed size (the "Still saving" / "Saving stopped" banner above
  /// every page) and then scrolled, Flutter kept the old clip of the
  /// semantics boundaries in between (a Medications card): the line, in
  /// view on screen, was left out of the semantics tree as if outside the
  /// view, so a screen reader was handed nothing ("Not confirmed" after a
  /// pause the disk did not answer). Updating those boundaries recomputes
  /// their clip. Node ids do not change, so nothing is read out again.
  /// Every scrolling view around the line is walked through, not only the
  /// nearest (U056 review): `ensureVisible` scrolls each of them, and each
  /// one's clip can be stale.
  ///
  /// A work-around for a stale semantics clip observed in Flutter 3.47.6,
  /// not documented framework behaviour; the u056 widget tests
  /// (`expectInSemantics`) are its canary: should a later Flutter recompute
  /// the clip itself they still pass, and should it break this they fail.
  void _refreshSemantics() {
    final line = context.findRenderObject();
    if (line == null) return;
    // Up to the outermost Scrollable; nothing above it is marked.
    final above = <RenderObject>[];
    var through = 0;
    context.visitAncestorElements((e) {
      if (e is RenderObjectElement) above.add(e.renderObject);
      if (e.widget is Scrollable) through = above.length;
      return true;
    });
    line.markNeedsSemanticsUpdate();
    for (final r in above.take(through)) {
      r.markNeedsSemanticsUpdate();
    }
  }

  /// Whether the line, as last laid out, lies wholly outside what a lazy
  /// list keeps in the semantics tree (its view and the cache extent around
  /// it; U056). Such a line has no node: brought into view it is a new
  /// node, a live region read out on every platform, so it is not said
  /// again as well (it was heard twice when a person had scrolled far from
  /// the Your data card's line before pressing "Bring in records" again).
  /// Other scrolling views (a sheet's `SingleChildScrollView`) keep all of
  /// their content in the tree.
  bool _outsideSemantics() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return false;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport is! RenderViewportBase || !viewport.hasSize) return false;
    final r = MatrixUtils.transformRect(
      box.getTransformTo(viewport),
      Offset.zero & box.size,
    );
    final vertical = viewport.axis == Axis.vertical;
    final extent = vertical ? viewport.size.height : viewport.size.width;
    final c = viewport.scrollCacheExtent;
    final cache = c.style == CacheExtentStyle.viewport
        ? c.value * extent
        : c.value;
    final (start, end) = vertical ? (r.top, r.bottom) : (r.left, r.right);
    return end < -cache || start > extent + cache;
  }

  /// The same words once more, for a screen reader only (U053).
  void _sayAgain() {
    if (!MediaQuery.supportsAnnounceOf(context)) {
      _fresh++;
      return;
    }
    final view = View.of(context);
    final direction = Directionality.of(context);
    final words = widget.message;
    final attempt = widget.attempt;
    // Only while the line still shows these words for this attempt.
    void send() {
      if (!mounted ||
          widget.attempt != attempt ||
          widget.message != words ||
          !widget.active) {
        return;
      }
      SemanticsService.sendAnnouncement(view, words, direction);
    }

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      _announce = Timer(iosAnnounceDelay, () {
        _announce = null;
        send();
      });
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => send());
    }
  }

  /// The line is a node of its own, so building it afresh gives it a new
  /// node (merged into a node around it, it kept that node's id and was
  /// not read out again: the import notice).
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return KeyedSubtree(
      key: ValueKey(_fresh),
      child: Semantics(container: true, child: widget.child),
    );
  }
}

/// An instant as it would be typed: local `YYYY-MM-DD HH:MM`.
String typedLocal(DateTime utc) => typedWall(utc.toLocal());

/// Local wall-clock fields as typed: `YYYY-MM-DD HH:MM`.
String typedWall(DateTime local) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${local.year.toString().padLeft(4, '0')}-${two(local.month)}-'
      '${two(local.day)} ${two(local.hour)}:${two(local.minute)}';
}

/// Quick picks that fill a time field, so a time can be given by clicking
/// (G-74). Each pick only writes text into the field; the usual rules check
/// it on Save. A pick in the future is shown disabled.
class TimePicks extends StatelessWidget {
  const TimePicks({
    super.key,
    required this.keyPrefix,
    required this.controller,
    required this.picks,
    this.onPicked,
  });

  final String keyPrefix;
  final TextEditingController controller;

  /// (label, text to write, enabled).
  final List<(String, String, bool)> picks;
  final VoidCallback? onPicked;

  /// Now, an hour ago, this morning 08:00, yesterday 20:00.
  static List<(String, String, bool)> recent(S s, {DateTime? now}) {
    final t = now ?? DateTime.now();
    final today8 = DateTime(t.year, t.month, t.day, 8);
    return [
      (s.presetNow, '', true),
      (s.presetHourAgo, typedWall(t.subtract(const Duration(hours: 1))), true),
      (s.presetMorning, typedWall(today8), today8.isBefore(t)),
      (
        s.presetYesterdayEvening,
        typedWall(DateTime(t.year, t.month, t.day - 1, 20)),
        true,
      ),
    ];
  }

  /// Clock times only (`HH:MM`), for a time whose day the service works out
  /// (going to bed before waking).
  static List<(String, String, bool)> clock(List<String> times) => [
    for (final t in times) (t, t, true),
  ];

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        container: true,
        label: s.timePresetsLabel,
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final (label, value, enabled) in picks)
              WholeChip.action(
                key: ValueKey('$keyPrefix-pick-$label'),
                label: label,
                onPressed: enabled
                    ? () {
                        controller.text = value;
                        onPicked?.call();
                      }
                    : null,
              ),
          ],
        ),
      ),
    );
  }
}

/// A small section label inside a form sheet (U037): it groups the fields
/// under it, so a sheet reads as two or three short parts instead of one
/// long column, and no paragraph is needed to say what a group is for.
/// The first group under a sheet's title has none: the title names it, and
/// a heading straight under a heading says nothing (U044).
class SheetSection extends StatelessWidget {
  const SheetSection(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: Space.l, bottom: Space.s),
      child: Semantics(
        header: true,
        child: Text(
          label,
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// "What to type here" under a field (U037): the field's helper stays one
/// short line; the longer explanation opens on demand, in place, and is
/// read by a screen reader once opened. Nothing moves until it is tapped.
/// Keys: `<id>-details` (the toggle) and `<id>-details-text`.
class FieldDetails extends StatefulWidget {
  const FieldDetails({
    super.key,
    required this.id,
    required this.text,
    required this.fieldLabel,
    this.showText,
    this.textKey,
  });

  final String id;
  final String text;

  /// The name of the field these details belong to. A screen reader hears
  /// it with the toggle, so several toggles on one sheet stay apart.
  final String fieldLabel;

  /// The closed toggle's words; "What to type here" by default.
  final String? showText;

  /// The key of the opened text; `<id>-details-text` by default.
  final Key? textKey;

  @override
  State<FieldDetails> createState() => _FieldDetailsState();
}

class _FieldDetailsState extends State<FieldDetails> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final toggle = _open
        ? s.fieldDetailsHide
        : widget.showText ?? s.fieldDetailsShow;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          container: true,
          button: true,
          expanded: _open,
          label: s.fieldDetailsFor(toggle, widget.fieldLabel),
          child: InkWell(
            key: ValueKey('${widget.id}-details'),
            borderRadius: BorderRadius.circular(Space.s),
            onTap: () => setState(() => _open = !_open),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.s),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ExcludeSemantics(
                      child: TextIcon(
                        _open ? Icons.expand_less : Icons.help_outline,
                        size: 16,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(width: Space.xs),
                    Flexible(
                      // Said once, with the field's name, by the Semantics
                      // above.
                      child: ExcludeSemantics(
                        child: Text(
                          toggle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.primary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (_open)
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.s, 0, Space.s, Space.s),
            child: Text(
              widget.text,
              key: widget.textKey ?? ValueKey('${widget.id}-details-text'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

/// `InputDecoration.errorMaxLines` for every field, set once in the app's
/// theme (`buildHumanOsTheme`'s `inputDecorationTheme`, U055 review): more
/// lines than any error takes, so a field's own error line wraps in full,
/// whether it says what to fix or that nothing was saved. Flutter cuts a
/// field's error with an ellipsis after `errorMaxLines` lines, and after
/// one when it is null; at 320 dp and 2x text a time format or a record
/// rule's refusal takes more than the 3 or 4 lines fields used to ask for.
const int wholeErrorLines = 1000;

/// A save that did not land, said under an outlined text field (U054: the
/// weight card, a Timeline correction), as a line of its own placed right
/// after the field, where and as the field's `errorText` was drawn: 16 dp
/// in (the field's 12 dp content padding and Flutter's 4 dp gap), 4 dp
/// under the field's box, in the field error style, wrapped in full (U055:
/// never cut, so "Nothing was written" is always seen; it was cut after 3
/// lines on the weight card at 320 dp and 2x text). The field keeps its
/// red outline with [outline] as its `InputDecoration.error`, and the
/// refusal as its semantic hint (`Semantics(hint:)` around the field: not
/// a live region, so it is read when the field takes focus, never as an
/// announcement).
///
/// Not the decoration's own error (U054 review): Flutter draws a field's
/// error over its fading helper text and then alone, and that change of
/// parent builds the error anew, a new live region, so the refusal was
/// heard once more as it faded in, and again when a later error on another
/// field faded it out. Unlike `errorText` it is a live region on every
/// platform (Flutter's own error line is one only where the platform takes
/// no announcements) and an [InViewWhenShown]: brought into view, and said
/// again once when a new [attempt] repeats its words. An error about what
/// was typed stays the field's `errorText` (the field is where to fix it).
class FieldRefusal extends StatelessWidget {
  const FieldRefusal(
    this.message, {
    super.key,
    required this.attempt,
    this.textKey,
    this.field,
  });

  final String message;

  /// Answers to the save so far ([InViewWhenShown.attempt]).
  final int attempt;

  /// The key of the field right above ([InViewWhenShown.field]): shown with
  /// the line when both fit (Q017).
  final GlobalKey? field;

  /// The key of the text itself (tests read it).
  final Key? textKey;

  /// The field's `InputDecoration.error` while a refusal is shown under it:
  /// the red outline and label, nothing drawn in the error's place.
  static const Widget outline = SizedBox.shrink();

  /// Where Flutter draws an outlined field's error: its content padding
  /// (12 dp) and the gap beside it (4 dp) in, the subtext gap (4 dp) down.
  static const EdgeInsetsDirectional padding = EdgeInsetsDirectional.fromSTEB(
    16,
    4,
    16,
    0,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // The field error style (Material 3's default, the theme's on top).
    final style = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.error)
        .merge(theme.inputDecorationTheme.errorStyle);
    return InViewWhenShown(
      message: message,
      attempt: attempt,
      field: field,
      child: Padding(
        padding: padding,
        child: Semantics(
          liveRegion: true,
          child: Text(message, key: textKey, style: style),
        ),
      ),
    );
  }
}

/// An error in plain words right under the field it is about (U037), read
/// out when it appears.
class FieldError extends StatelessWidget {
  const FieldError(this.text, {super.key, this.textKey});

  final String text;

  /// The key of the text itself (tests read it).
  final Key? textKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.m, Space.xs, Space.m, Space.s),
      child: Semantics(
        liveRegion: true,
        child: Text(
          text,
          key: textKey,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.error,
          ),
        ),
      ),
    );
  }
}

/// A page or sheet whose last answer goes when something is opened over it
/// (U057): a bottom sheet, a dialog or the glossary's short sheet. While
/// covered, the route under it is out of the semantics tree; when the cover
/// goes, every line on it is a new node, and a live region still there was
/// read out again as if it were a new answer (a refusal heard again after a
/// sheet was only cancelled). U056 cleared a line before each
/// dialog-confirmed action; this clears it before anything covers it, so
/// any later answer is a new line, read once.
///
/// [onCovered] runs when the route stops being the current one, from
/// [didChangeDependencies] (a build follows: it changes fields only, no
/// `setState`).
mixin ClearsWhenCovered<T extends StatefulWidget> on State<T> {
  bool _covered = false;

  /// Drops the last answer (its words, its field) from the state.
  void onCovered();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final covered = !(ModalRoute.isCurrentOf(context) ?? true);
    if (covered && !_covered) onCovered();
    _covered = covered;
  }
}

/// [ClearsWhenCovered] around a part of a page that it does not rebuild
/// (U058): [onCovered] runs when something covers the route, and only this
/// widget builds again, returning the same [child]. The lines it clears
/// listen below it (a `ValueListenableBuilder`), so they alone are built
/// again; a whole page or card with the mixin was built again, every row
/// in it, on each cover and uncover (the Medications page, the weight
/// card).
class ClearOnCover extends StatefulWidget {
  const ClearOnCover({super.key, required this.onCovered, required this.child});

  /// Drops the last answer; it may only change listenables listened to
  /// under [child] (it runs while this widget builds).
  final VoidCallback onCovered;
  final Widget child;

  @override
  State<ClearOnCover> createState() => _ClearOnCoverState();
}

class _ClearOnCoverState extends State<ClearOnCover> with ClearsWhenCovered {
  @override
  void onCovered() => widget.onCovered();

  @override
  Widget build(BuildContext context) => widget.child;
}
