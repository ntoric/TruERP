import 'package:flutter/material.dart';

/// Brand + neutral tokens mirrored from `frontend/app/globals.css` and the
/// Crimson ramp in `frontend/lib/colorThemes.ts`.
abstract final class Brand {
  static const crimson50 = Color(0xFFFCEDEF);
  static const crimson100 = Color(0xFFF9DCE0);
  static const crimson200 = Color(0xFFF3B6BF);
  static const crimson400 = Color(0xFFEA4A5A);
  static const crimson500 = Color(0xFFF0140A);
  static const crimson600 = Color(0xFFD4031A);
  static const crimson700 = Color(0xFFB8002E);
  static const crimson800 = Color(0xFF8F0026);
  static const crimson900 = Color(0xFF5C0012);
  static const crimson950 = Color(0xFF4A0010);

  static const bgLight = Color(0xFFF4F4F5);
  static const surfaceLight = Color(0xFFFFFFFF);
  static const textLight = Color(0xFF3F3638);
  static const mutedLight = Color(0xFF6F6466);
  static const borderLight = Color(0xFFEBE9EA);

  static const bgDark = Color(0xFF0B0A0B);
  static const surfaceDark = Color(0xFF161314);
  static const textDark = Color(0xFFECE4E5);
  static const mutedDark = Color(0xFFB3A6A8);
  static const borderDark = Color(0xFF2C2627);

  /// Scarlet → Red → Crimson, the gradient of the logo tile.
  static const gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [crimson500, crimson600, crimson700],
    stops: [0, 0.45, 1],
  );

  /// Calmer version of [gradient] for large areas in dark mode.
  static const gradientDark = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [crimson700, crimson800, crimson900],
    stops: [0, 0.45, 1],
  );

  /// Filled buttons and selected controls (`button-gradient` on the web).
  static const buttonGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [crimson600, crimson700],
  );

  static LinearGradient hero(Brightness b) =>
      b == Brightness.dark ? gradientDark : gradient;
}

/// Semantic status colours used by chips, amounts and badges.
abstract final class StatusColors {
  static const success = Color(0xFF0E7A4E);
  static const warning = Color(0xFFB45309);
  static const danger = Color(0xFFC2183A);
  static const info = Color(0xFF2563EB);
  static const neutral = Color(0xFF71717A);
  static const confirmed = Color(0xFF0F766E);
  static const processing = Color(0xFF7C3AED);

  /// [c] as a foreground: lightened in dark mode so it stays readable.
  static Color on(BuildContext context, Color c) {
    if (Theme.of(context).brightness == Brightness.light) return c;
    final hsl = HSLColor.fromColor(c);
    return hsl
        .withLightness(0.7)
        .withSaturation(hsl.saturation.clamp(0.0, 0.75))
        .toColor();
  }
}

abstract final class Spacing {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
}

abstract final class Radii {
  static const control = 14.0;
  static const card = 20.0;
  static const sheet = 28.0;
}

/// Durations and curves shared by every animation, so motion feels like one
/// system.
abstract final class Motion {
  static const fast = Duration(milliseconds: 160);
  static const medium = Duration(milliseconds: 280);
  static const slow = Duration(milliseconds: 480);
  static const curve = Curves.easeOutCubic;
}

/// Wine-tinted depth (`--shadow-*` on the web).
abstract final class Shadows {
  static List<BoxShadow> soft(Brightness b) => b == Brightness.dark
      ? const []
      : [
          BoxShadow(
            color: Brand.crimson900.withValues(alpha: 0.05),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
          BoxShadow(
            color: Brand.crimson900.withValues(alpha: 0.06),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ];

  static List<BoxShadow> floating(Brightness b) => [
    BoxShadow(
      color: b == Brightness.dark
          ? Colors.black.withValues(alpha: 0.5)
          : Brand.crimson900.withValues(alpha: 0.14),
      blurRadius: 32,
      offset: const Offset(0, 12),
    ),
  ];

  static List<BoxShadow> accent = [
    BoxShadow(
      color: Brand.crimson600.withValues(alpha: 0.28),
      blurRadius: 20,
      offset: const Offset(0, 8),
    ),
  ];
}

/// Layout breakpoints used by the responsive shell and grids.
abstract final class Breakpoints {
  static const compact = 600.0;
  static const expanded = 1024.0;

  static bool isCompact(BuildContext c) => MediaQuery.sizeOf(c).width < compact;
  static bool isExpanded(BuildContext c) =>
      MediaQuery.sizeOf(c).width >= expanded;

  /// Column count for card grids at the current width.
  static int columns(
    BuildContext c, {
    int compactCols = 2,
    int mediumCols = 3,
    int expandedCols = 4,
  }) {
    final w = MediaQuery.sizeOf(c).width;
    if (w >= expanded) return expandedCols;
    if (w >= compact) return mediumCols;
    return compactCols;
  }
}
