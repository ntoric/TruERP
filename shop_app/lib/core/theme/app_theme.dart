import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'transitions.dart';
import 'tokens.dart';

abstract final class AppTheme {
  /// Tests turn this off so no font is fetched over the network.
  static bool useGoogleFonts = true;

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness b) {
    final dark = b == Brightness.dark;
    final bg = dark ? Brand.bgDark : Brand.bgLight;
    final surface = dark ? Brand.surfaceDark : Brand.surfaceLight;
    final text = dark ? Brand.textDark : Brand.textLight;
    final muted = dark ? Brand.mutedDark : Brand.mutedLight;
    final border = dark ? Brand.borderDark : Brand.borderLight;
    final heading = dark ? Brand.textDark : Brand.crimson950;
    final primary = dark ? Brand.crimson400 : Brand.crimson600;

    final scheme =
        ColorScheme.fromSeed(
          seedColor: Brand.crimson600,
          brightness: b,
        ).copyWith(
          primary: primary,
          onPrimary: Colors.white,
          primaryContainer: dark ? const Color(0xFF3A0610) : Brand.crimson50,
          onPrimaryContainer: dark ? Brand.crimson200 : Brand.crimson700,
          surface: surface,
          onSurface: text,
          onSurfaceVariant: muted,
          surfaceContainerLowest: surface,
          surfaceContainerLow: dark
              ? const Color(0xFF1B1819)
              : const Color(0xFFFAFAFA),
          surfaceContainer: dark
              ? const Color(0xFF201D1E)
              : const Color(0xFFF4F4F5),
          surfaceContainerHigh: dark
              ? const Color(0xFF262223)
              : const Color(0xFFEDEDEF),
          outline: border,
          outlineVariant: border,
          error: StatusColors.danger,
        );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: b,
    );
    final textTheme =
        (useGoogleFonts
                ? GoogleFonts.poppinsTextTheme(base.textTheme)
                : base.textTheme)
            .apply(bodyColor: text, displayColor: text);

    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(Radii.control),
      borderSide: BorderSide(color: border),
    );

    return base.copyWith(
      scaffoldBackgroundColor: bg,
      textTheme: textTheme.copyWith(
        titleLarge: textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          fontSize: 22,
          height: 1.25,
          letterSpacing: -0.4,
          color: heading,
        ),
        titleMedium: textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
          fontSize: 16,
          letterSpacing: -0.2,
          color: heading,
        ),
        titleSmall: textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
          color: heading,
        ),
        headlineSmall: textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.6,
          color: heading,
        ),
        bodyLarge: textTheme.bodyLarge?.copyWith(
          fontSize: 15,
          letterSpacing: 0,
        ),
        bodyMedium: textTheme.bodyMedium?.copyWith(
          fontSize: 14,
          letterSpacing: 0,
        ),
        bodySmall: textTheme.bodySmall?.copyWith(
          color: muted,
          letterSpacing: 0,
        ),
        labelSmall: textTheme.labelSmall?.copyWith(
          color: muted,
          letterSpacing: 0.2,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        toolbarHeight: 64,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          fontSize: 22,
          letterSpacing: -0.5,
          color: heading,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: dark ? 0 : 5,
        shadowColor: Brand.crimson900.withValues(alpha: 0.22),
        clipBehavior: Clip.antiAlias,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.card),
          side: dark ? BorderSide(color: border) : BorderSide.none,
        ),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: primary, width: 1.6),
        ),
        errorBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: StatusColors.danger),
        ),
        labelStyle: TextStyle(color: muted),
        hintStyle: TextStyle(color: muted.withValues(alpha: 0.8)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style:
            FilledButton.styleFrom(
              minimumSize: const Size(64, 54),
              foregroundColor: Colors.white,
              shadowColor: Brand.crimson600.withValues(alpha: 0.55),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(Radii.control),
              ),
              textStyle: textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
                fontSize: 15,
                letterSpacing: 0,
              ),
            ).copyWith(
              elevation: WidgetStateProperty.resolveWith(
                (s) => s.contains(WidgetState.disabled)
                    ? 0
                    : s.contains(WidgetState.pressed)
                    ? 2
                    : 6,
              ),
              backgroundBuilder: (_, states, child) => DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(Radii.control),
                  gradient: states.contains(WidgetState.disabled)
                      ? null
                      : Brand.buttonGradient,
                ),
                child: child,
              ),
            ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 54),
          backgroundColor: surface,
          side: BorderSide(color: border),
          foregroundColor: text,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.control),
          ),
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.control),
          ),
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      chipTheme: base.chipTheme.copyWith(
        side: BorderSide(color: border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        labelStyle: textTheme.labelMedium,
        backgroundColor: surface,
        selectedColor: scheme.primaryContainer,
        checkmarkColor: scheme.onPrimaryContainer,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(Radii.sheet),
          ),
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FluidPageTransitions(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      badgeTheme: const BadgeThemeData(
        backgroundColor: Brand.crimson600,
        textColor: Colors.white,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 10,
        shadowColor: Brand.crimson900.withValues(alpha: 0.35),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.control),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: primary),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.sheet),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? const Color(0xFF332C2E) : Brand.crimson950,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: Colors.white),
        actionTextColor: Brand.crimson200,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.control),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: muted,
        contentPadding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.control),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: scheme.primaryContainer,
          selectedForegroundColor: scheme.onPrimaryContainer,
          foregroundColor: text,
          backgroundColor: surface,
          side: BorderSide(color: border),
        ),
      ),
    );
  }
}

extension ThemeX on BuildContext {
  ThemeData get theme => Theme.of(this);
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
}
