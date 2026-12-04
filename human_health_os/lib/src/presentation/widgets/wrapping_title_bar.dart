import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'whole_words.dart';

/// An app bar whose title keeps the person's text size (U041): a long
/// title wraps onto more lines and the bar grows to hold them, instead of
/// being drawn smaller or cut. It wraps only between words (U042): when one
/// word alone is wider than the bar, the title is drawn just small enough
/// for that word to fit ([WholeWordText]), never broken inside it.
///
/// Since U051 the title is never drawn below 0.8 of the person's size; a
/// word wider than the bar there breaks between syllables. The bar is
/// chrome, though: it never takes more than half the window, or the page
/// under it has no room (at 3× text in a wide font the import page's bar
/// filled the window). A title taller than that at the floor is drawn just
/// small enough to fit in half the window, as before U051.
class WrappingTitleBar extends StatelessWidget implements PreferredSizeWidget {
  const WrappingTitleBar({
    super.key,
    required this.title,
    this.height,
    this.shown,
    this.scaler,
  });

  final String title;

  /// The bar's height; [WrappingTitleBar.of] measures it.
  final double? height;

  /// The title as drawn and its text size, when [WrappingTitleBar.of]
  /// drew it smaller than [WholeWordText] would, to keep the bar to half
  /// the window.
  final String? shown;
  final TextScaler? scaler;

  /// Measures [title] at the app bar's title style and the text size of
  /// [context], for a bar as wide as the window with a back button.
  static WrappingTitleBar of(BuildContext context, String title) {
    final theme = Theme.of(context);
    final style =
        theme.appBarTheme.titleTextStyle ?? theme.textTheme.titleLarge;
    // The back button (56) and the title spacing on both sides (16 each).
    final width = math.max(
      48.0,
      MediaQuery.sizeOf(context).width -
          kToolbarHeight -
          2 * NavigationToolbar.kMiddleSpacing,
    );
    final direction = Directionality.of(context);
    final locale = Localizations.maybeLocaleOf(context);
    double heightOf(String text, TextScaler scaler) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: direction,
        locale: locale,
        textScaler: scaler,
      )..layout(maxWidth: width);
      final h = painter.height + 16;
      painter.dispose();
      return h;
    }

    // As the title is drawn (WholeWordText): whole words, never below the
    // word floor (U051).
    var (:scaler, :text) = wholeWordLayout(
      text: title,
      style: style,
      base: MediaQuery.textScalerOf(context),
      maxWidth: width,
      textDirection: direction,
      locale: locale,
    );
    var height = heightOf(text, scaler);
    final most = math.max(
      kToolbarHeight,
      MediaQuery.sizeOf(context).height / 2,
    );
    if (height <= most) {
      return WrappingTitleBar(
        title: title,
        height: math.max(kToolbarHeight, height),
      );
    }
    // Chrome keeps to half the window: smaller, in steps, until it fits.
    final size = style?.fontSize ?? 14.0;
    var factor = scaler.scale(size) / size;
    for (var i = 0; i < 80 && height > most; i++) {
      factor *= 0.97;
      scaler = TextScaler.linear(factor);
      text = hyphenateWide(
        title,
        style: style,
        scaler: scaler,
        max: width,
        textDirection: direction,
        locale: locale,
        skip: isCodeWord,
      );
      height = heightOf(text, scaler);
    }
    return WrappingTitleBar(
      title: title,
      height: math.max(kToolbarHeight, height),
      shown: text,
      scaler: scaler,
    );
  }

  @override
  Size get preferredSize => Size.fromHeight(height ?? kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    // AppBar caps its title's text size at 1.34×; this title keeps the
    // person's own size, and wraps between words instead of AppBar's one
    // line with an ellipsis.
    final scaler = MediaQuery.textScalerOf(context);
    return AppBar(
      toolbarHeight: preferredSize.height,
      title: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: scaler),
          child: switch ((shown, this.scaler)) {
            (final shown?, final own?) => Text(
              shown,
              textScaler: own,
              semanticsLabel: shown == title ? null : title,
              softWrap: true,
              overflow: TextOverflow.visible,
            ),
            _ => WholeWordText(title),
          },
        ),
      ),
    );
  }
}
