/// Design tokens shared in meaning with the Build Lab (packages/ui/src/tokens.css):
/// protection / burden / function / confidence roles. Meaning never relies on
/// colour alone; widgets pair every role colour with an icon and a text label.
library;

import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';

import '../../domain/settings/appearance.dart';
import '../widgets/sheet_parts.dart' show wholeErrorLines;
import 'palettes.dart';

export 'palettes.dart';

/// Back and close icons without a semantic label of their own (R016); the
/// IconButton's tooltip ("Back" / "Geri") is the one name.
final ActionIconThemeData kUnlabelledActionIcons = ActionIconThemeData(
  backButtonIconBuilder: (_) => Icon(switch (defaultTargetPlatform) {
    TargetPlatform.iOS ||
    TargetPlatform.macOS => Icons.arrow_back_ios_new_rounded,
    _ => Icons.arrow_back,
  }),
  closeButtonIconBuilder: (_) => const Icon(Icons.close),
);

@immutable
class HealthRoleColors extends ThemeExtension<HealthRoleColors> {
  const HealthRoleColors({
    required this.protection,
    required this.burden,
    required this.function,
    required this.confidence,
    required this.synthetic,
  });

  final Color protection;
  final Color burden;
  final Color function;
  final Color confidence;
  final Color synthetic;

  static const light = HealthRoleColors(
    protection: Color(0xFF0F7F74),
    burden: Color(0xFFB4541A),
    function: Color(0xFF6A4BC4),
    confidence: Color(0xFF2F5BD3),
    synthetic: Color(0xFF8A5A00),
  );

  static const dark = HealthRoleColors(
    protection: Color(0xFF3FD1BF),
    burden: Color(0xFFF59A5B),
    function: Color(0xFFB49CFF),
    confidence: Color(0xFF7AA2FF),
    synthetic: Color(0xFFF3C35B),
  );

  @override
  HealthRoleColors copyWith({
    Color? protection,
    Color? burden,
    Color? function,
    Color? confidence,
    Color? synthetic,
  }) {
    return HealthRoleColors(
      protection: protection ?? this.protection,
      burden: burden ?? this.burden,
      function: function ?? this.function,
      confidence: confidence ?? this.confidence,
      synthetic: synthetic ?? this.synthetic,
    );
  }

  @override
  HealthRoleColors lerp(ThemeExtension<HealthRoleColors>? other, double t) {
    if (other is! HealthRoleColors) return this;
    return HealthRoleColors(
      protection: Color.lerp(protection, other.protection, t)!,
      burden: Color.lerp(burden, other.burden, t)!,
      function: Color.lerp(function, other.function, t)!,
      confidence: Color.lerp(confidence, other.confidence, t)!,
      synthetic: Color.lerp(synthetic, other.synthetic, t)!,
    );
  }
}

/// Calm clinical look (docs/DESIGN.md): one muted teal accent, near-white
/// surfaces, hairline borders instead of shadows. Colour never judges a value.
/// Light and dark tones of each accent (AccentChoice). The light tone is
/// at least 4.5:1 on white, the dark tone at least 4.5:1 on the dark surface.
const Map<AccentChoice, (Color, Color)> accentTones = {
  AccentChoice.teal: (Color(0xFF1F6F78), Color(0xFF7FC4CB)),
  AccentChoice.blue: (Color(0xFF1F5FA8), Color(0xFF8DB8F0)),
  AccentChoice.purple: (Color(0xFF6A4BA8), Color(0xFFC2AEF2)),
  AccentChoice.green: (Color(0xFF2E6B3A), Color(0xFF8FCB9B)),
  AccentChoice.graphite: (Color(0xFF3F4A55), Color(0xFFB5C0CA)),
};

/// The Standard look's tokens for [brightness] and [accentChoice]: the
/// same roles a named palette fills (also used for its Settings preview).
PaletteTokens standardTokens(
  Brightness brightness,
  AccentChoice accentChoice, {
  bool highContrast = false,
}) {
  final dark = brightness == Brightness.dark;
  final tones = accentTones[accentChoice]!;
  return PaletteTokens(
    brightness: brightness,
    surface: dark ? const Color(0xFF101819) : const Color(0xFFF6F8F8),
    card: dark ? const Color(0xFF172224) : const Color(0xFFFFFFFF),
    containerHigh: dark ? const Color(0xFF1D2B2D) : const Color(0xFFEEF2F2),
    // High contrast: pure ink, and edges as dark as the outline text.
    ink: highContrast
        ? (dark ? Colors.white : Colors.black)
        : (dark ? const Color(0xFFE6EEEE) : const Color(0xFF1B2B2E)),
    outline: highContrast
        ? (dark ? const Color(0xFFD5E0E1) : const Color(0xFF2C3A3C))
        : (dark ? const Color(0xFF8AA0A3) : const Color(0xFF5A6D70)),
    primary: dark ? tones.$2 : tones.$1,
    onPrimary: dark ? const Color(0xFF06292D) : Colors.white,
    // Field boundaries need 3:1 against the surface (WCAG 1.4.11).
    fieldEdge: dark ? const Color(0xFF6C8386) : const Color(0xFF7B8E90),
    hairline: highContrast
        ? (dark ? const Color(0xFFB8C8CA) : const Color(0xFF3E4F52))
        : (dark ? const Color(0xFF2B3A3D) : const Color(0xFFDDE4E4)),
  );
}

ThemeData buildHumanOsTheme(
  Brightness brightness, {
  AccentChoice accentChoice = AccentChoice.teal,
  PaletteChoice palette = PaletteChoice.standard,
  bool highContrast = false,
  bool compact = false,
  String? fontFamily,
  bool wideSpacing = false,
  bool reduceMotion = false,
  double iconGrowth = 1.0,
}) {
  // A named palette brings its own brightness and tokens (U031); the
  // accent choice applies to Standard only.
  final named = tokensFor(palette, highContrast: highContrast);
  if (named != null) brightness = named.brightness;
  final dark = brightness == Brightness.dark;
  final tones = accentTones[accentChoice]!;
  final teal = named == null && accentChoice == AccentChoice.teal;
  // One seeded scheme per theme, reused for every role taken from it.
  final seeded = ColorScheme.fromSeed(
    seedColor: named?.primary ?? tones.$1,
    brightness: brightness,
  );
  final t =
      named ??
      standardTokens(brightness, accentChoice, highContrast: highContrast);
  final accent = t.primary;
  final surface = t.surface;
  final card = t.card;
  final hairline = t.hairline;
  final ink = t.ink;
  final containerHigh = t.containerHigh;
  final containerHighest =
      named?.containerHigh ??
      (dark ? const Color(0xFF223234) : const Color(0xFFE8EDED));
  // A named palette's container is its accent laid lightly over the card,
  // with ink on it.
  final namedContainer = named == null
      ? null
      : Color.alphaBlend(named.primary.withValues(alpha: 0.24), named.card);
  final scheme = seeded.copyWith(
    primary: accent,
    onPrimary: t.onPrimary,
    primaryContainer:
        namedContainer ??
        (!teal
            ? seeded.primaryContainer
            : dark
            ? const Color(0xFF1C3A3E)
            : const Color(0xFFD9ECEE)),
    onPrimaryContainer:
        named?.ink ??
        (!teal
            ? seeded.onPrimaryContainer
            : dark
            ? const Color(0xFFCDEBEE)
            : const Color(0xFF0E3A40)),
    surface: surface,
    onSurface: ink,
    // Secondary text (labels, helper lines) comes from the palette's muted
    // token, never from the seed: at least 4.5:1 on surface and card (A001).
    onSurfaceVariant: t.outline,
    surfaceContainerLowest: card,
    surfaceContainerLow: card,
    surfaceContainer: card,
    surfaceContainerHigh: containerHigh,
    surfaceContainerHighest: containerHighest,
    outline: t.outline,
    outlineVariant: hairline,
    tertiaryContainer: containerHighest,
    onTertiaryContainer: ink,
    error: t.error,
    onError: named == null ? null : (dark ? named.surface : Colors.white),
  );
  final base = ThemeData(brightness: brightness, useMaterial3: true);
  final styled = base.textTheme
      .apply(bodyColor: ink, displayColor: ink, fontFamily: fontFamily)
      .copyWith(
        // The chosen font too (U051): rebuilt from the base theme, these
        // lost it, so headings and "Read from …" lines stayed in Roboto.
        headlineSmall: base.textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
          color: ink,
          fontFamily: fontFamily,
        ),
        titleMedium: base.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
          color: ink,
          fontFamily: fontFamily,
        ),
        titleSmall: base.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
          color: ink,
          fontFamily: fontFamily,
        ),
      );
  // Wide spacing: more room between letters, words and lines (WCAG 1.4.12
  // text-spacing values as a guide).
  // The base theme carries colours only; sizes come from the Material type
  // scale, so spacing is measured against each style's real size.
  final scale = Typography.material2021().englishLike;
  TextStyle? spaced(TextStyle? s, TextStyle? size) {
    final px = s?.fontSize ?? size?.fontSize ?? 14;
    return s?.copyWith(
      letterSpacing: px * 0.12,
      wordSpacing: px * 0.16,
      height: 1.5,
    );
  }

  final text = !wideSpacing
      ? styled
      : styled.copyWith(
          displayLarge: spaced(styled.displayLarge, scale.displayLarge),
          displayMedium: spaced(styled.displayMedium, scale.displayMedium),
          displaySmall: spaced(styled.displaySmall, scale.displaySmall),
          headlineLarge: spaced(styled.headlineLarge, scale.headlineLarge),
          headlineMedium: spaced(styled.headlineMedium, scale.headlineMedium),
          headlineSmall: spaced(styled.headlineSmall, scale.headlineSmall),
          titleLarge: spaced(styled.titleLarge, scale.titleLarge),
          titleMedium: spaced(styled.titleMedium, scale.titleMedium),
          titleSmall: spaced(styled.titleSmall, scale.titleSmall),
          bodyLarge: spaced(styled.bodyLarge, scale.bodyLarge),
          bodyMedium: spaced(styled.bodyMedium, scale.bodyMedium),
          bodySmall: spaced(styled.bodySmall, scale.bodySmall),
          labelLarge: spaced(styled.labelLarge, scale.labelLarge),
          labelMedium: spaced(styled.labelMedium, scale.labelMedium),
          labelSmall: spaced(styled.labelSmall, scale.labelSmall),
        );
  // Field boundaries need 3:1 against the surface (WCAG 1.4.11); card
  // outlines stay hairline.
  final fieldEdge = t.fieldEdge;
  final navIndicator =
      namedContainer ??
      (!teal
          ? seeded.secondaryContainer
          : dark
          ? const Color(0xFF2E5F66)
          : const Color(0xFFBFE0E3));
  final radius = BorderRadius.circular(12);
  // Icons beside text grow with it (U050, Q011 FU-3). [iconGrowth] is the
  // person's text size limited to 1…2 (`text_icon.dart`): an icon without
  // a size of its own (a ListTile's, one in a row of text) and a button's
  // icon next to its label. Icon buttons, the top bar, the navigation and
  // the fields' own icons keep Material's fixed sizes. At 1× nothing is set.
  final grows = iconGrowth != 1.0;
  final buttonIcon = grows ? 18 * iconGrowth : null;
  final theme = ThemeData(
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        for (final p in TargetPlatform.values)
          p: MotionAwareTransitions(reduce: reduceMotion, platform: p),
      },
    ),
    colorScheme: scheme,
    useMaterial3: true,
    visualDensity: compact ? VisualDensity.compact : VisualDensity.standard,
    // Every icon button, checkbox and radio gets a 48 × 48 target on every
    // platform (U062): Flutter's desktop default (shrink-wrapped, 40 × 40)
    // also applied in a desktop browser and on Windows, macOS and Linux.
    materialTapTargetSize: MaterialTapTargetSize.padded,
    scaffoldBackgroundColor: surface,
    textTheme: text,
    fontFamily: fontFamily,
    extensions: [dark ? HealthRoleColors.dark : HealthRoleColors.light],
    // The back and close icons carry no label of their own: the button's
    // tooltip already names it. Flutter adds the same word to the icon on
    // Android (also Android Chrome), so a screen reader read "Back Back"
    // (R016).
    actionIconTheme: kUnlabelledActionIcons,
    appBarTheme: AppBarTheme(
      backgroundColor: surface,
      foregroundColor: ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: card,
      surfaceTintColor: Colors.transparent,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: hairline),
      ),
    ),
    dividerTheme: DividerThemeData(color: hairline, space: 1, thickness: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: card,
      // Every field's own error line wraps in full (U055 review): Flutter
      // cuts an errorText after errorMaxLines lines with an ellipsis, and
      // after one when it is null; at 320 dp and 2x text a time format or a
      // "Nothing was saved" took more than the 3 or 4 lines fields asked for.
      errorMaxLines: wholeErrorLines,
      border: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: fieldEdge),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: fieldEdge),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: accent, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        iconSize: buttonIcon,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        iconSize: buttonIcon,
        side: BorderSide(color: hairline),
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        iconSize: buttonIcon,
      ),
    ),
    // An icon button takes its size from the ambient icon theme when its
    // own theme gives none (Material 3), so the grown default above would
    // grow every icon button outside the top bar. Keep them at Material's
    // 24 (U050 review).
    iconButtonTheme: grows
        ? IconButtonThemeData(style: IconButton.styleFrom(iconSize: 24))
        : null,
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: surface,
      indicatorColor: navIndicator,
      selectedIconTheme: IconThemeData(color: scheme.onPrimaryContainer),
      selectedLabelTextStyle: TextStyle(
        color: ink,
        fontWeight: FontWeight.w700,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: card,
      indicatorColor: navIndicator,
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 12,
          color: ink,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
        ),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
  );
  return grows
      ? theme.copyWith(
          iconTheme: theme.iconTheme.copyWith(size: 24 * iconGrowth),
        )
      : theme;
}

/// Page transitions that honour "less motion" (the app setting) and the
/// device's "remove animations": then a page simply appears; otherwise the
/// platform's usual transition. On iOS and macOS a still page keeps the
/// swipe-back gesture (R004).
class MotionAwareTransitions extends PageTransitionsBuilder {
  const MotionAwareTransitions({required this.reduce, required this.platform});

  final bool reduce;
  final TargetPlatform platform;

  PageTransitionsBuilder get _usual =>
      const PageTransitionsTheme().builders[platform] ??
      const ZoomPageTransitionsBuilder();

  bool get _cupertino =>
      platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;

  @override
  DelegatedTransitionBuilder? get delegatedTransition =>
      reduce ? null : _usual.delegatedTransition;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (reduce || (MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      if (_cupertino) {
        // Cupertino's builder brings the back gesture; finished animations
        // keep the page still.
        return const CupertinoPageTransitionsBuilder().buildTransitions(
          route,
          context,
          kAlwaysCompleteAnimation,
          kAlwaysDismissedAnimation,
          child,
        );
      }
      return child;
    }
    return _usual.buildTransitions(
      route,
      context,
      animation,
      secondaryAnimation,
      child,
    );
  }
}
