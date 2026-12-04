import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'text_icon.dart';

enum StatusTone { ok, info, warn, muted }

const double _iconSize = 14;

/// Icon + text chip: state is never encoded by colour alone.
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.label, required this.tone});

  final String label;
  final StatusTone tone;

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
        final iconSize = _iconSize * iconGrowth(scaler);
        final line =
            TextPainter(
              text: TextSpan(text: label, style: style),
              textDirection: direction,
              textScaler: scaler,
            )..layout(
              maxWidth: math.max(
                0,
                constraints.maxWidth - 2 * 8 - 2 * 1 - iconSize - 4,
              ),
            );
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
              TextIcon(icon, size: _iconSize, color: color),
              const SizedBox(width: 4),
              Flexible(child: Text(label, style: style)),
            ],
          ),
        );
      },
    );
  }
}
