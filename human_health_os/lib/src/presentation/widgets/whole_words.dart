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

/// The smallest size a word of prose is drawn at to keep it whole, as a
/// share of the person's own text size (U051, Q014 R-2), as [codeFloor] for
/// codes: below it, the word breaks at a syllable instead, with a hyphen
/// ([hyphenateWide]).
const double wordFloor = 0.8;

/// How [text] (prose) is drawn on a line [maxWidth] wide (U042, U051).
///
/// At the person's own size ([base]) when its longest word fits; else just
/// small enough for that word to fit, so no word breaks inside. Never below
/// [wordFloor] of the person's size: when a word does not fit even there,
/// the text stays at that size and that word (only a word that does not
/// fit) breaks between syllables, a hyphen at the end of the line
/// ([hyphenateWide]); the text then comes back with those breaks. Show the
/// returned text with [text] as its screen-reader label.
({TextScaler scaler, String text}) wholeWordLayout({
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
  final floor = own * wordFloor;
  final fit = measure.fit(
    words,
    base,
    own,
    maxWidth,
    inText: true,
    least: floor,
  );
  if (fit >= floor) {
    // [wholeWordScaler]'s size, to the pixel (1× unchanged).
    return (scaler: fit >= own ? base : TextScaler.linear(fit), text: text);
  }
  final scaler = TextScaler.linear(floor);
  // A code too wide there (a date, a value with its unit, a site address)
  // is not a word to hyphenate: it breaks at its own punctuation, as in
  // [wholeCodeLayout], and no part of it gets a hyphen (U051 review).
  return (
    scaler: scaler,
    text: _eachWord(
      text,
      (w) => isCodeWord(w)
          ? breakableCodes(w, only: (p) => !measure.onLine(p, scaler, maxWidth))
          : _hyphenate(w, measure, scaler, maxWidth, null),
    ),
  );
}

/// [text] with each of its words (between spaces, line breaks and break
/// points) replaced by [f] of it.
String _eachWord(String text, String Function(String word) f) =>
    text.replaceAllMapped(RegExp('[^ \t\n\r​]+'), (m) => f(m[0]!));

/// How a text that holds codes (a machine ID, an rsID, an ISO time, a unit
/// such as mmol/L) is drawn on a line [maxWidth] wide (U050, Q011 FU-1).
///
/// A code is kept whole, drawn smaller as needed, but never below
/// [codeFloor] of the person's size ([base]). When a code does not fit
/// even there, the text stays at that size and its codes may break at the
/// points [breakableCodes] adds; the text then comes back with them. A
/// part still wider than the line breaks where it must. Prose words keep
/// [wholeWordLayout]'s rule: whole, the text drawn just small enough for
/// the longest, never below [wordFloor]; below it a word breaks between
/// syllables with a hyphen (U051).
///
/// [isCode] says which words are codes ([isCodeWord] when null): a file
/// name is one whatever its letters (U051, U050 FU-2).
({TextScaler scaler, String text}) wholeCodeLayout({
  required String text,
  required TextStyle? style,
  required TextScaler base,
  required double maxWidth,
  required TextDirection textDirection,
  Locale? locale,
  bool Function(String word)? isCode,
}) {
  final code = isCode ?? isCodeWord;
  final words = _words(text);
  if (words.isEmpty || !maxWidth.isFinite || maxWidth <= 0) {
    return (scaler: base, text: text);
  }
  final measure = _Measure(style, textDirection, locale);
  final size = style?.fontSize ?? 14.0;
  final own = base.scale(size) / size;
  final prose = [
    for (final w in words)
      if (!code(w)) w,
  ];
  final codes = [
    for (final w in words)
      if (code(w)) w,
  ];
  final floor = own * codeFloor;
  final proseFloor = own * wordFloor;
  final forProse = measure.fit(
    prose,
    base,
    own,
    maxWidth,
    inText: true,
    least: proseFloor,
  );
  final forCodes = measure.fit(codes, base, own, maxWidth, least: floor);
  var factor = forCodes < floor ? floor : forCodes;
  // Prose has its own floor (U051): it no longer pulls the codes below
  // theirs.
  final forWords = forProse < proseFloor ? proseFloor : forProse;
  if (forWords < factor) factor = forWords;
  if (own < factor) factor = own;
  final scaler = factor >= own ? base : TextScaler.linear(factor);
  // Only a code that does not fit whole gets break points: one that fits
  // (a value such as 72.4, a date) stays whole on its line (U050 review).
  final breakCodes = measure.widest(codes, scaler) > maxWidth;
  final breakWords = !measure.allOnLine(prose, scaler, maxWidth);
  if (!breakCodes && !breakWords) return (scaler: scaler, text: text);
  // Word by word, so that a part of a code (a file name's "genome.") is
  // never taken for a word to hyphenate (U051 review).
  return (
    scaler: scaler,
    text: _eachWord(text, (w) {
      if (code(w)) {
        return breakCodes
            ? breakableCodes(
                w,
                only: (p) => measure.widest([p], scaler) > maxWidth,
                isCode: code,
              )
            : w;
      }
      return breakWords ? _hyphenate(w, measure, scaler, maxWidth, null) : w;
    }),
  );
}

/// [text] with each word wider than [max] at [scaler] broken onto lines
/// that fit (U051, Q014 R-2): between syllables where it can, a hyphen at
/// the end of each line but the last, and a line break after it. A word
/// with a hyphen or slash of its own breaks after it first, adding no
/// hyphen. Only when no syllable fits does the word break between letters,
/// as the last resort. Words that fit, and those [skip] accepts (codes),
/// are left as they are.
String hyphenateWide(
  String text, {
  required TextStyle? style,
  required TextScaler scaler,
  required double max,
  TextDirection textDirection = TextDirection.ltr,
  Locale? locale,
  bool Function(String word)? skip,
}) =>
    _hyphenate(text, _Measure(style, textDirection, locale), scaler, max, skip);

String _hyphenate(
  String text,
  _Measure m,
  TextScaler scaler,
  double max,
  bool Function(String word)? skip,
) => text.replaceAllMapped(RegExp('[^ \t\n\r\u200B]+'), (match) {
  final word = match[0]!;
  if (skip != null && skip(word)) return word;
  if (m.onLine(word, scaler, max)) return word;
  // After an added hyphen a line break; after the word's own hyphen or
  // slash only a break point (U+200B): the text as written is the drawn
  // text without "-\n" and U+200B.
  return [
    for (final (:line, :hyphen) in _lines(word, m, scaler, max))
      hyphen ? '$line\n' : line,
  ].join('\u200B').replaceAll('\n\u200B', '\n');
});

/// [word] cut into lines no wider than [max] (see [hyphenateWide]), each
/// with whether a hyphen was added to it.
List<({String line, bool hyphen})> _lines(
  String word,
  _Measure m,
  TextScaler scaler,
  double max,
) {
  final points = _breakPoints(word);
  // Each line as drawn: the piece and its hyphen, whole.
  bool fits(String s) => m.onLine(s, scaler, max);
  // A hyphen is added unless the line already ends in one, or a slash.
  bool adds(int to) =>
      to < word.length && !'-/\u2010\u2011\u2013'.contains(word[to - 1]);
  String piece(int from, int to) =>
      '${word.substring(from, to)}${adds(to) ? '-' : ''}';

  final lines = <({String line, bool hyphen})>[];
  var from = 0;
  while (from < word.length) {
    if (fits(word.substring(from))) {
      lines.add((line: word.substring(from), hyphen: false));
      break;
    }
    // The furthest syllable break whose line fits.
    int? to;
    for (final p in points) {
      if (p <= from) continue;
      if (fits(piece(from, p))) {
        to = p;
      } else {
        break;
      }
    }
    // Last resort: the furthest place between letters that fits (never
    // inside a surrogate pair or before a combining mark); at least one.
    if (to == null) {
      for (var p = from + 1; p < word.length; p++) {
        if (!_canSplit(word, p)) continue;
        if (fits(piece(from, p))) {
          to = p;
        } else {
          break;
        }
      }
      to ??= _nextSplit(word, from);
    }
    lines.add((line: piece(from, to), hyphen: adds(to)));
    from = to;
  }
  return lines;
}

const _vowels = 'aeıioöuüâîûáéíóúàèìòùäëïæøå';

/// The capitals of [_vowels], written out (Q015): on the web `toLowerCase`
/// turns "İ" into "i" and a combining dot (two code units), so "İ" was not
/// a vowel there and a capital Turkish word broke between letters
/// ("GELİŞTİR-ME" in About at 2× text) instead of between syllables.
const _capitalVowels = 'AEIİOÖUÜÂÎÛÁÉÍÓÚÀÈÌÒÙÄËÏÆØÅ';

bool _isVowel(String c) => _vowels.contains(c) || _capitalVowels.contains(c);

bool _isLetter(String c) => _letter.hasMatch(c);

/// Where [word] may break between syllables (U051): after a hyphen or a
/// slash of its own, and before a consonant that is followed by a vowel
/// and has a vowel before it ("Kay|det|tik|le|rin|den", "Con|di|tions"),
/// keeping "ch", "sh", "th", "ph", "gh" and "wh" together. At least two
/// letters stay before a break and three after it ("Pre|ven|tive"). A
/// "y" after a consonant counts as the vowel before ("symp|toms").
List<int> _breakPoints(String word) {
  final out = <int>{};
  for (var i = 1; i < word.length; i++) {
    final before = word[i - 1];
    if ('-/‐‑–'.contains(before)) {
      if (i < word.length) out.add(i);
      continue;
    }
    if (i < 2 || word.length - i < 3) continue;
    final c = word[i];
    if (!_isLetter(c) || _isVowel(c) || !_isLetter(before)) continue;
    if (i + 1 >= word.length || !_isVowel(word[i + 1])) continue;
    var at = i;
    if (c.toLowerCase() == 'h' && 'cstpgw'.contains(before.toLowerCase())) {
      at = i - 1;
      if (at < 2 || !_isLetter(word[at - 1])) continue;
    }
    // A "y" after a consonant sounds as a vowel in English ("symptoms"
    // had no vowel before its break and broke between letters as
    // "sympto-ms", Q015); it counts as the vowel before a break, never as
    // the vowel after one. A Turkish "y" always has a vowel before it.
    var vowelBefore = false;
    for (var k = 0; k < at; k++) {
      if (_isVowel(word[k]) ||
          (k > 0 && 'yY'.contains(word[k]) && !_isVowel(word[k - 1]))) {
        vowelBefore = true;
      }
    }
    if (vowelBefore) out.add(at);
  }
  return out.toList()..sort();
}

final _mark = RegExp(r'\p{M}', unicode: true);

bool _canSplit(String word, int p) {
  final u = word.codeUnitAt(p);
  if (u >= 0xDC00 && u <= 0xDFFF) return false;
  if (_mark.hasMatch(word[p]) || u == 0x200D || u == 0x2060) return false;
  return true;
}

int _nextSplit(String word, int from) {
  for (var p = from + 1; p < word.length; p++) {
    if (_canSplit(word, p)) return p;
  }
  return word.length;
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
String breakableCodes(
  String text, {
  bool Function(String part)? only,
  bool Function(String word)? isCode,
}) => text.replaceAllMapped(RegExp('[^ \t\n\r\u200B]+'), (m) {
  final word = m[0]!;
  if (!(isCode ?? isCodeWord)(word)) return word;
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

/// The parts of a word after each of its own hyphens and slashes.
final _ownParts = RegExp(
  '[^-/\u2010\u2013]+[-/\u2010\u2013]*|[-/\u2010\u2013]+',
);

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

  /// Whether [word] stays whole on a line [max] wide with text before and
  /// after it (U051): the line breaker breaks a word whose advance alone
  /// fits by a few pixels when words come before and after it ("An /
  /// cestryDNA," in OpenDyslexic at 232 dp), so the word is laid out as in
  /// a paragraph.
  ///
  /// A word with a hyphen or slash of its own must fit whole as well
  /// ("finger-prick" is drawn smaller, as before U051, not broken at the
  /// person's size), but in a paragraph the breaker may still put its
  /// first part at the end of a line: so each part is laid out on its own
  /// ("de-" and "duplicated,"). A code is laid out whole.
  ///
  /// The line is looked up at the word's second character, not its first
  /// (Q015): when the word starts a line, its first offset is also the end
  /// of the line before, and the web engine answers with that line, so on
  /// the web every word that needed a line of its own was taken for a
  /// broken one and the text was drawn smaller than it had to be (in About
  /// at 2× text "bilinmiyor" shrank to share a line with "a "). Inside the
  /// word both engines name the line that holds it.
  bool onLine(String word, TextScaler scaler, double max) {
    if (widest([word], scaler) > max) return false;
    final parts = isCodeWord(word)
        ? [word]
        : [for (final m in _ownParts.allMatches(word)) m[0]!];
    for (final text in parts) {
      // One character cannot break inside.
      if (text.length < 2) continue;
      final painter = TextPainter(
        text: TextSpan(text: 'a $text a', style: style),
        textDirection: textDirection,
        textScaler: scaler,
        locale: locale,
      )..layout(maxWidth: max);
      final line = painter.getLineBoundary(const TextPosition(offset: 3));
      painter.dispose();
      if (line.start > 2 || line.end < 2 + text.length) return false;
    }
    return true;
  }

  bool allOnLine(List<String> words, TextScaler scaler, double max) =>
      words.every((w) => onLine(w, scaler, max));

  /// The largest factor, at most [own] (the person's), at which the widest
  /// of [words] fits a line [max] wide; with [inText], at which each stays
  /// whole on such a line with more text after it ([onLine], U051).
  ///
  /// The search stops once the factor is below [least] (a floor the caller
  /// raises it to anyway): a word far wider than the line is not laid out
  /// 80 times for nothing (U051 review).
  double fit(
    List<String> words,
    TextScaler base,
    double own,
    double max, {
    bool inText = false,
    double least = 0,
  }) {
    if (words.isEmpty) return own;
    bool fits(TextScaler s) =>
        inText ? allOnLine(words, s, max) : widest(words, s) <= max;
    if (fits(base)) return own;
    final width = widest(words, base);
    var factor = width > max ? own * max / width : own;
    // As in [wholeWordScaler]: glyph widths do not scale exactly.
    for (var i = 0; i < 80; i++) {
      if (factor < least || fits(TextScaler.linear(factor))) break;
      factor *= 0.99;
    }
    return factor;
  }
}

/// A [Text] that wraps between words and never inside one (U042): when a
/// single word is wider than the space, the whole text is drawn just small
/// enough for that word to fit; otherwise at the person's text size. Never
/// below [wordFloor] of it: a word that does not fit there breaks between
/// syllables, with a hyphen ([wholeWordLayout], U051). A screen reader
/// reads the text as given, without the breaks.
class WholeWordText extends StatelessWidget {
  const WholeWordText(
    this.data, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.codes = false,
    this.isCode,
    this.textKey,
  }) : assert(!codes || maxLines == null),
       assert(isCode == null || codes);

  final String data;
  final TextStyle? style;
  final TextAlign? textAlign;

  /// When set, the text is also drawn just small enough to wrap onto at
  /// most this many lines (U044, the compact rail). It is never cut, and
  /// it keeps [wholeWordScaler]'s rule (no floor: the rail's line budget).
  final int? maxLines;

  /// The text holds codes (an ID, an rsID, an ISO time, a unit): they are
  /// never drawn below [codeFloor] of the person's size and break at
  /// sensible points instead ([wholeCodeLayout], U050). Its prose words
  /// stay whole as in any [WholeWordText].
  final bool codes;

  /// Which words are codes, with [codes] ([isCodeWord] when null): a file
  /// name is one whatever its letters ([fileNameWords], U051).
  final bool Function(String word)? isCode;

  /// The key of the [Text] it draws, where tests and tools look for it.
  final Key? textKey;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final style = DefaultTextStyle.of(context).style.merge(this.style);
      final base = MediaQuery.textScalerOf(context);
      final direction = Directionality.of(context);
      final locale = Localizations.maybeLocaleOf(context);
      final (:scaler, :text) = codes
          ? wholeCodeLayout(
              text: data,
              style: style,
              base: base,
              maxWidth: constraints.maxWidth,
              textDirection: direction,
              locale: locale,
              isCode: isCode,
            )
          : maxLines != null
          ? (
              scaler: wholeWordScaler(
                text: data,
                style: style,
                base: base,
                maxWidth: constraints.maxWidth,
                textDirection: direction,
                locale: locale,
                maxLines: maxLines,
              ),
              text: data,
            )
          : wholeWordLayout(
              text: data,
              style: style,
              base: base,
              maxWidth: constraints.maxWidth,
              textDirection: direction,
              locale: locale,
            );
      return Text(
        text,
        key: textKey,
        // A screen reader reads the text as given, without the break
        // points or hyphens added here (U050 review, U051).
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

/// The words of a text that shows the file name [name] that are codes: the
/// name (each of its parts, if it has spaces), whatever its letters, and
/// any other code. For [WholeWordText.isCode] (U051, U050 FU-2): a long
/// name breaks at its own `_ - .` and spaces, never with a hyphen that is
/// not in it. [name] as shown: plain, or as [unbrokenFileName] gives it.
bool Function(String word) fileNameWords(String name) {
  final plain = name.replaceAll('\u2060', '');
  // Each part, and the whole name: with no-break spaces it is one word.
  final parts = {
    plain,
    ...plain.split(RegExp('[ \u00A0]+')).where((p) => p.isNotEmpty),
  };
  return (w) {
    if (isCodeWord(w)) return true;
    final core = w
        .replaceAll('\u2060', '')
        .replaceAll(RegExp('^[("\'“«]+'), '')
        .replaceAll(RegExp('[)"\'”»,.;:!?]+\$'), '');
    return parts.contains(core);
  };
}
