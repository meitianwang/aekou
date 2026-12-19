import 'package:flutter/material.dart';

class AekouTheme {
  AekouTheme._();

  // Brand accent: cyan-teal
  static const _accent = Color(0xFF00E5CC);
  static const _accentDim = Color(0xFF00A896);

  // Surface hierarchy (darkest → lightest)
  static const _background = Color(0xFF0D0D0D);
  static const _surface = Color(0xFF141414);
  static const _surfaceContainer = Color(0xFF1A1A1A);
  static const _surfaceContainerHigh = Color(0xFF242424);
  static const _surfaceBright = Color(0xFF2E2E2E);

  // Text & borders
  static const _onSurface = Color(0xFFE8E8E8);
  static const _onSurfaceVariant = Color(0xFF9E9E9E);
  static const _outline = Color(0xFF404040);
  static const _outlineVariant = Color(0xFF2A2A2A);

  // Semantic
  static const _error = Color(0xFFFF5252);
  static const _errorContainer = Color(0xFF3D1414);
  static const _onError = Color(0xFFFFFFFF);
  static const _onErrorContainer = Color(0xFFFFB4AB);

  static final dark = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: const ColorScheme.dark(
      primary: _accent,
      onPrimary: Color(0xFF003330),
      primaryContainer: Color(0xFF004D47),
      onPrimaryContainer: Color(0xFF70F7E3),
      secondary: _accentDim,
      onSecondary: Color(0xFF00332D),
      secondaryContainer: Color(0xFF004D44),
      onSecondaryContainer: Color(0xFF70DBCB),
      tertiary: Color(0xFF8ECFF2),
      onTertiary: Color(0xFF003549),
      surface: _surface,
      onSurface: _onSurface,
      onSurfaceVariant: _onSurfaceVariant,
      surfaceContainerLowest: _background,
      surfaceContainerLow: _surface,
      surfaceContainer: _surfaceContainer,
      surfaceContainerHigh: _surfaceContainerHigh,
      surfaceContainerHighest: _surfaceBright,
      surfaceBright: _surfaceBright,
      outline: _outline,
      outlineVariant: _outlineVariant,
      error: _error,
      onError: _onError,
      errorContainer: _errorContainer,
      onErrorContainer: _onErrorContainer,
      inverseSurface: _onSurface,
      onInverseSurface: _background,
      inversePrimary: Color(0xFF006B61),
    ),
    scaffoldBackgroundColor: _background,
    cardTheme: CardThemeData(
      color: _surfaceContainer,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      margin: EdgeInsets.zero,
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: _surfaceContainerHigh,
      indicatorColor: _accent.withValues(alpha: 0.15),
      selectedIconTheme: const IconThemeData(color: _accent, size: 24),
      unselectedIconTheme: const IconThemeData(color: _onSurfaceVariant, size: 24),
      selectedLabelTextStyle: const TextStyle(
        color: _accent,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
      unselectedLabelTextStyle: const TextStyle(
        color: _onSurfaceVariant,
        fontSize: 12,
        fontWeight: FontWeight.w400,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: _surfaceContainerHigh,
      indicatorColor: _accent.withValues(alpha: 0.15),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return const IconThemeData(color: _accent);
        }
        return const IconThemeData(color: _onSurfaceVariant);
      }),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return const TextStyle(color: _accent, fontSize: 12, fontWeight: FontWeight.w500);
        }
        return const TextStyle(color: _onSurfaceVariant, fontSize: 12);
      }),
      surfaceTintColor: Colors.transparent,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: _surfaceContainerHigh,
      foregroundColor: _onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
    dividerTheme: const DividerThemeData(
      color: _outlineVariant,
      thickness: 1,
      space: 1,
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: _accent,
      inactiveTrackColor: _outline,
      thumbColor: _accent,
      overlayColor: _accent.withValues(alpha: 0.12),
      trackHeight: 3,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: _accent,
        foregroundColor: const Color(0xFF003330),
        disabledBackgroundColor: _outline,
        disabledForegroundColor: _onSurfaceVariant,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: _onSurface,
        side: const BorderSide(color: _outline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: _onSurfaceVariant,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return _accent.withValues(alpha: 0.15);
          }
          return Colors.transparent;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return _accent;
          return _onSurfaceVariant;
        }),
        side: WidgetStateProperty.all(const BorderSide(color: _outline)),
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: _surfaceContainer,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _accent),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      hintStyle: const TextStyle(color: _onSurfaceVariant),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: _accent,
      linearTrackColor: _outline,
    ),
    textTheme: const TextTheme(
      titleLarge: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.3, color: _onSurface),
      titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: _onSurface),
      titleSmall: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: _onSurface),
      bodyLarge: TextStyle(fontSize: 16, fontWeight: FontWeight.w400, color: _onSurface),
      bodyMedium: TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: _onSurface),
      bodySmall: TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: _onSurfaceVariant),
      labelLarge: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: _onSurface),
      labelMedium: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: _onSurfaceVariant),
      labelSmall: TextStyle(fontSize: 10, fontWeight: FontWeight.w500, letterSpacing: 0.5, color: _onSurfaceVariant),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: _surfaceBright,
        borderRadius: BorderRadius.circular(4),
      ),
      textStyle: const TextStyle(color: _onSurface, fontSize: 12),
    ),
  );

  // Force dark-only for studio aesthetic
  static final light = dark;
}
