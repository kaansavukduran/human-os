import 'package:flutter/material.dart';

/// The most an icon beside text grows with the person's text size (U050,
/// Q011 FU-3): twice its own size. Text may grow further; an icon past
/// this only takes room from the words beside it.
const double maxIconGrowth = 2.0;

/// How much an icon beside text grows at [scaler], the person's text size:
/// as much as the text, between 1 (never smaller than designed) and
/// [maxIconGrowth].
double iconGrowth(TextScaler scaler) {
  const at = 24.0;
  final g = scaler.scale(at) / at;
  if (g.isNaN || g < 1) return 1;
  return g > maxIconGrowth ? maxIconGrowth : g;
}

/// An icon that sits beside text and has a size of its own ([size] at 1×):
/// it grows with the person's text size, within [iconGrowth]'s limits, so
/// a 2× line stays balanced (U050). Icons without a size of their own grow
/// through the theme ([buildHumanOsTheme]'s `iconGrowth`), and an icon
/// that stands alone (an icon button, the navigation, a decoration) keeps
/// its size.
class TextIcon extends StatelessWidget {
  const TextIcon(this.icon, {super.key, required this.size, this.color});

  final IconData icon;

  /// The size at 1× text.
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Icon(
    icon,
    size: size * iconGrowth(MediaQuery.textScalerOf(context)),
    color: color,
    // Never scaled twice, whatever an icon theme above says.
    applyTextScaling: false,
  );
}
