import 'package:flutter/material.dart';

/// The text scaler at which [text] in [style] never breaks inside a word
/// on a line [maxWidth] wide (U042).
///
/// [base], the person's own text size, when the longest word fits at it;
/// otherwise the largest size at which the longest word just fits. Only a
/// word that is wider than the whole line makes the text smaller, and
/// then only as much as that word needs; the words still wrap between
/// them.
TextScaler wholeWordScaler({
  required String text,
  required TextStyle? style,
  required TextScaler base,
  required double maxWidth,
  required TextDirection textDirection,
  Locale? locale,
  int? maxLines,
}) {
  final words = _words(text);
  if (words.isEmpty || !maxWidth.isFinite || maxWidth <= 0) return base;
  final measure = _Measure(style, textDirection, locale);

  // At most [maxLines] lines when wrapped between words (U044).
  bool fitsLines(TextScaler scaler) {
    if (maxLines == null) return true;
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: textDirection,
      textScaler: scaler,
      locale: locale,
    )..layout(maxWidth: maxWidth);
    final lines = painter.computeLineMetrics().length;
    painter.dispose();
    return lines <= maxLines;
  }

  final width = measure.widest(words, base);
  if (width <= maxWidth && fitsLines(base)) return base;
  final size = style?.fontSize ?? 14.0;
  var factor = base.scale(size) / size;
  if (width > maxWidth) factor *= maxWidth / width;
  // Glyph widths do not always scale exactly with the size (hinting,
  // rounding): step down a little until the longest word fits (and the
  // text fits in its lines).
  for (var i = 0; i < 80; i++) {
    final scaler = TextScaler.linear(factor);
    if (measure.widest(words, scaler) <= maxWidth && fitsLines(scaler)) break;
    factor *= 0.99;
  }
  return TextScaler.linear(factor);
}

/// The smallest size a code is drawn at, as a share of the person's own
/// text size (U050, Q011 FU-1): below it, a code breaks instead.
const double codeFloor = 0.8;

/// How a text that holds codes (a machine ID, an rsID, an ISO time, a unit
/// such as mmol/L) is drawn on a line [maxWidth] wide (U050, Q011 FU-1).
///
/// Prose words keep [wholeWordScaler]'s rule: never broken, the text drawn
/// just small enough for the longest to fit. A code is kept whole too,
/// drawn smaller as needed, but never below [codeFloor] of the person's
/// size ([base]). When a code does not fit even there, the text stays at
/// that size and its codes may break at the points [breakableCodes] adds;
/// the text then comes back with them. A part still wider than the line
/// breaks where it must.
({TextScaler scaler, String text}) wholeCodeLayout({
  required String text,
  required TextStyle? style,
  required TextScaler base,
  required double maxWidth,
  required TextDirection textDirection,
  Locale? locale,
}) {
  final words = _words(text);
  if (words.isEmpty || !maxWidth.isFinite || maxWidth <= 0) {
    return (scaler: base, text: text);
  }
  final measure = _Measure(style, textDirection, locale);
  final size = style?.fontSize ?? 14.0;
  final own = base.scale(size) / size;
  final prose = [
    for (final w in words)
      if (!isCodeWord(w)) w,
  ];
  final codes = [
    for (final w in words)
      if (isCodeWord(w)) w,
  ];
  final forProse = measure.fit(prose, base, own, maxWidth);
  final forCodes = measure.fit(codes, base, own, maxWidth);
  final floor = own * codeFloor;
  var factor = forCodes < floor ? floor : forCodes;
  if (forProse < factor) factor = forProse;
  if (own < factor) factor = own;
  final scaler = factor >= own ? base : TextScaler.linear(factor);
  if (measure.widest(codes, scaler) <= maxWidth) {
    return (scaler: scaler, text: text);
  }
  // Only a code that does not fit whole gets break points: one that fits
  // (a value such as 72.4, a date) stays whole on its line (U050 review).
  return (
    scaler: scaler,
    text: breakableCodes(
      text,
      only: (w) => measure.widest([w], scaler) > maxWidth,
    ),
  );
}

/// Whether [word] is a code rather than a word of prose (U050): once the
/// punctuation of a sentence around it is set aside, it holds a digit, a
/// word joiner, a no-break space or code punctuation (`_ / : + = .`), or a
/// hyphen between parts that are not all letters.
bool isCodeWord(String word) {
  final core = word
      .replaceAll(RegExp('^[("\'“«]+'), '')
      .replaceAll(RegExp('[)"\'”»,.;:!?]+\$'), '');
  if (RegExp(r'^\p{L}+(-\p{L}+)*$', unicode: true).hasMatch(core)) {
    return false;
  }
  return RegExp('[0-9_/:+=.\u2060\u00A0-]').hasMatch(core);
}

/// [text] with a break point (U+200B, drawn as nothing and skipped by
/// screen readers) in each code: after its punctuation (`- . _ / : + , ;
/// =`), at its no-break spaces, and between letters and the digits after
/// them (`rs` | `12345`). The word joiners that held a code together are
/// removed. Prose words are left as they are (U050).
///
/// With [only], just the codes it accepts get break points: they break
/// first at their no-break spaces (which become spaces) and after a `,`
/// or `;`, and only a part between those that [only] also accepts breaks
/// inside. Every other code, or part, that fits a line is held whole on
/// one (U050 review: "Code: body.weight" broke inside the code, and the
/// example's "mg/dL" at its slash).
String breakableCodes(String text, {bool Function(String part)? only}) =>
    text.replaceAllMapped(RegExp('[^ \t\n\r\u200B]+'), (m) {
      final word = m[0]!;
      if (!isCodeWord(word)) return word;
      if (only == null) return _breakable(word);
      if (!only(word)) return _joined(word);
      return [
        for (final segment in word.split('\u00A0'))
          [
            for (final part in RegExp('[^,;]+[,;]*|[,;]+').allMatches(segment))
              only(part[0]!) ? _breakable(part[0]!) : _joined(part[0]!),
          ].join('\u200B'),
      ].join(' ');
    });

/// [part] held together: a word joiner after each `-` and `/`, where a
/// line may otherwise break inside a word (U050 review: "mg/" | "dL").
String _joined(String part) =>
    part.replaceAllMapped(RegExp('[-/](?!\u2060)'), (m) => '${m[0]}\u2060');

final _letter = RegExp(r'\p{L}', unicode: true);
final _digit = RegExp('[0-9]');

String _breakable(String code) {
  final chars = code.replaceAll('\u2060', '').replaceAll('\u00A0', ' ');
  final out = StringBuffer();
  for (var i = 0; i < chars.length; i++) {
    final c = chars[i];
    out.write(c);
    if (i == chars.length - 1) break;
    final next = chars[i + 1];
    final afterMark = '-._/:+,;='.contains(c) && next != ' ';
    final letterThenDigit = _letter.hasMatch(c) && _digit.hasMatch(next);
    if (afterMark || letterThenDigit) out.write('\u200B');
  }
  return out.toString();
}

/// The words of [text]: a zero-width space is a place between words too
/// (Q011).
List<String> _words(String text) => text
    .split(RegExp('[ \t\n\r\u200B]+'))
    .where((w) => w.isNotEmpty)
    .toList(growable: false);

class _Measure {
  _Measure(this.style, this.textDirection, this.locale);

  final TextStyle? style;
  final TextDirection textDirection;
  final Locale? locale;

  double widest(List<String> words, TextScaler scaler) {
    var most = 0.0;
    for (final w in words) {
      final painter = TextPainter(
        text: TextSpan(text: w, style: style),
        textDirection: textDirection,
        textScaler: scaler,
        locale: locale,
        maxLines: 1,
      )..layout();
      if (painter.width > most) most = painter.width;
      painter.dispose();
    }
    return most;
  }

  /// The largest factor, at most [own] (the person's), at which the widest
  /// of [words] fits a line [max] wide.
  double fit(List<String> words, TextScaler base, double own, double max) {
    if (words.isEmpty) return own;
    final width = widest(words, base);
    if (width <= max) return own;
    var factor = own * max / width;
    // As in [wholeWordScaler]: glyph widths do not scale exactly.
    for (var i = 0; i < 80; i++) {
      if (widest(words, TextScaler.linear(factor)) <= max) break;
      factor *= 0.99;
    }
    return factor;
  }
}

/// A [Text] that wraps between words and never inside one (U042): when a
/// single word is wider than the space, the whole text is drawn just small
/// enough for that word to fit; otherwise at the person's text size.
class WholeWordText extends StatelessWidget {
  const WholeWordText(
    this.data, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.codes = false,
  }) : assert(!codes || maxLines == null);

  final String data;
  final TextStyle? style;
  final TextAlign? textAlign;

  /// When set, the text is also drawn just small enough to wrap onto at
  /// most this many lines (U044, the compact rail). It is never cut.
  final int? maxLines;

  /// The text holds codes (an ID, an rsID, an ISO time, a unit): they are
  /// never drawn below [codeFloor] of the person's size and break at
  /// sensible points instead ([wholeCodeLayout], U050). Its prose words
  /// stay whole as in any [WholeWordText].
  final bool codes;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final style = DefaultTextStyle.of(context).style.merge(this.style);
      final base = MediaQuery.textScalerOf(context);
      final direction = Directionality.of(context);
      final locale = Localizations.maybeLocaleOf(context);
      final (TextScaler scaler, String text) = codes
          ? switch (wholeCodeLayout(
              text: data,
              style: style,
              base: base,
              maxWidth: constraints.maxWidth,
              textDirection: direction,
              locale: locale,
            )) {
              (:final scaler, :final text) => (scaler, text),
            }
          : (
              wholeWordScaler(
                text: data,
                style: style,
                base: base,
                maxWidth: constraints.maxWidth,
                textDirection: direction,
                locale: locale,
                maxLines: maxLines,
              ),
              data,
            );
      return Text(
        text,
        // A screen reader reads the code as given, without the break
        // points (U050 review).
        semanticsLabel: text == data ? null : data,
        style: this.style,
        textScaler: scaler,
        textAlign: textAlign,
        softWrap: true,
        overflow: TextOverflow.visible,
      );
    },
  );
}
