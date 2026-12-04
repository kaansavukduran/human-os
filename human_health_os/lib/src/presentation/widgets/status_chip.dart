import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'text_icon.dart';
import 'whole_words.dart';

enum StatusTone { ok, info, warn, muted }

/// Icon + text chip: state is never encoded by colour alone.
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.label, required this.tone});

  final String label;
  final StatusTone tone;

  /// The icon's size at 1× text (it grows with the text, U050).
  static const double iconSize = 14;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (IconData icon, Color color) = switch (tone) {
      StatusTone.ok => (Icons.check_circle_outline, scheme.primary),
      StatusTone.info => (Icons.info_outline, scheme.outline),
      StatusTone.warn => (Icons.warning_amber_outlined, scheme.error),
      StatusTone.muted => (Icons.radio_button_unchecked, scheme.outline),
    };
    final style = Theme.of(context).textTheme.labelSmall
        ?.copyWith(color: color, fontWeight: FontWeight.w600);
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        // A pill on one line. When the label wraps (2× text on a phone),
        // a pill's ends become a near-circle whose arcs cut across the
        // first and last lines, so a wrapped chip is a rounded rectangle
        // whose corners stay inside the padding (Q014).
        final grownIcon = iconSize * iconGrowth(scaler);
        final room = math.max(
          0.0,
          constraints.maxWidth - 2 * 8 - 2 * 1 - grownIcon - 4,
        );
        // Words stay whole (U042): a word wider than the room is drawn
        // just small enough to fit ("Kullanılabilir" broke inside), but
        // never below the word floor; there it breaks between syllables
        // with a hyphen (U051, Q014 R-2).
        final (scaler: labelScaler, text: shown) = wholeWordLayout(
          text: label,
          style: style,
          base: scaler,
          maxWidth: room,
          textDirection: direction,
          locale: Localizations.maybeLocaleOf(context),
        );
        final line = TextPainter(
          text: TextSpan(text: shown, style: style),
          textDirection: direction,
          textScaler: labelScaler,
        )..layout(maxWidth: room);
        final wraps = line.computeLineMetrics().length > 1;
        line.dispose();
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(wraps ? 8 : 999),
            border: Border.all(color: color),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextIcon(icon, size: iconSize, color: color),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  shown,
                  semanticsLabel: shown == label ? null : label,
                  style: style,
                  textScaler: labelScaler,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
