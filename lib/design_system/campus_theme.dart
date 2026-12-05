import 'package:flutter/material.dart';

import 'campus_tokens.dart';

abstract final class CampusTheme {
  static const headingFont = 'Plus Jakarta Sans';
  static const interfaceFont = 'Inter';

  static final ThemeData light = _build();

  static final ButtonStyle featuredButton = FilledButton.styleFrom(
    backgroundColor: CampusColors.lime,
    foregroundColor: CampusColors.forest,
  ).copyWith(
    side: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.focused)
          ? const BorderSide(color: CampusColors.forest, width: 3)
          : null,
    ),
  );

  static ThemeData _build() {
    final scheme = ColorScheme.fromSeed(
      seedColor: CampusColors.green,
      primary: CampusColors.green,
      onPrimary: CampusColors.surface,
      primaryContainer: CampusColors.mint,
      onPrimaryContainer: CampusColors.forest,
      secondary: CampusColors.emerald,
      onSecondary: CampusColors.surface,
      secondaryContainer: CampusColors.mint,
      onSecondaryContainer: CampusColors.forest,
      tertiary: CampusColors.forest,
      onTertiary: CampusColors.lime,
      tertiaryContainer: CampusColors.softLime,
      onTertiaryContainer: CampusColors.forest,
      surface: CampusColors.surface,
      onSurface: CampusColors.forest,
      onSurfaceVariant: CampusColors.secondaryText,
      surfaceContainerLowest: CampusColors.surface,
      surfaceContainerLow: CampusColors.canvas,
      surfaceContainer: CampusColors.canvas,
      surfaceContainerHigh: CampusColors.mint,
      surfaceContainerHighest: CampusColors.mint,
      outline: CampusColors.secondaryText,
      outlineVariant: CampusColors.border,
      error: CampusColors.danger,
      onError: CampusColors.surface,
      errorContainer: CampusColors.pink,
      onErrorContainer: CampusColors.danger,
      inverseSurface: CampusColors.forest,
      onInverseSurface: CampusColors.surface,
      inversePrimary: CampusColors.lime,
      surfaceTint: CampusColors.green,
    );
    const textTheme = TextTheme(
      displayLarge: TextStyle(
        fontFamily: headingFont,
        fontSize: 40,
        height: 48 / 40,
        fontWeight: FontWeight.w700,
      ),
      displayMedium: TextStyle(
        fontFamily: headingFont,
        fontSize: 36,
        height: 44 / 36,
        fontWeight: FontWeight.w700,
      ),
      displaySmall: TextStyle(
        fontFamily: headingFont,
        fontSize: 32,
        height: 40 / 32,
        fontWeight: FontWeight.w700,
      ),
      headlineLarge: TextStyle(
        fontFamily: headingFont,
        fontSize: 28,
        height: 36 / 28,
        fontWeight: FontWeight.w700,
      ),
      headlineMedium: TextStyle(
        fontFamily: headingFont,
        fontSize: 28,
        height: 36 / 28,
        fontWeight: FontWeight.w700,
      ),
      headlineSmall: TextStyle(
        fontFamily: headingFont,
        fontSize: 20,
        height: 28 / 20,
        fontWeight: FontWeight.w600,
      ),
      titleLarge: TextStyle(
        fontFamily: headingFont,
        fontSize: 20,
        height: 28 / 20,
        fontWeight: FontWeight.w600,
      ),
      titleMedium: TextStyle(
        fontFamily: headingFont,
        fontSize: 18,
        height: 26 / 18,
        fontWeight: FontWeight.w600,
      ),
      titleSmall: TextStyle(
        fontSize: 14,
        height: 20 / 14,
        fontWeight: FontWeight.w600,
      ),
      bodyLarge: TextStyle(fontSize: 16, height: 24 / 16),
      bodyMedium: TextStyle(fontSize: 16, height: 24 / 16),
      bodySmall: TextStyle(fontSize: 14, height: 20 / 14),
      labelLarge: TextStyle(
        fontSize: 14,
        height: 20 / 14,
        fontWeight: FontWeight.w600,
      ),
      labelMedium: TextStyle(
        fontSize: 12,
        height: 16 / 12,
        fontWeight: FontWeight.w500,
      ),
      labelSmall: TextStyle(
        fontSize: 12,
        height: 16 / 12,
        fontWeight: FontWeight.w500,
      ),
    );
    const shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(CampusRadius.control)),
    );
    const inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(CampusRadius.control)),
      borderSide: BorderSide(color: CampusColors.secondaryText),
    );
    final buttonStyle = ButtonStyle(
      shape: const WidgetStatePropertyAll(shape),
      minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(
          horizontal: CampusSpace.md,
          vertical: CampusSpace.xs,
        ),
      ),
      side: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? const BorderSide(color: CampusColors.forest, width: 3)
            : null,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: interfaceFont,
      textTheme: textTheme,
      scaffoldBackgroundColor: CampusColors.canvas,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      appBarTheme: const AppBarThemeData(
        backgroundColor: CampusColors.canvas,
        foregroundColor: CampusColors.forest,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: const CardThemeData(
        color: CampusColors.surface,
        elevation: 0.5,
        shadowColor: Color(0x2418392D),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(CampusRadius.card)),
        ),
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: CampusColors.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: CampusColors.mint,
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: CampusColors.surface,
        indicatorColor: CampusColors.mint,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: buttonStyle.copyWith(
          side: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.focused)
                ? const BorderSide(color: CampusColors.lime, width: 3)
                : null,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(style: buttonStyle),
      textButtonTheme: TextButtonThemeData(style: buttonStyle),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: CampusColors.surface,
        border: inputBorder,
        enabledBorder: inputBorder,
        disabledBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: CampusColors.border),
        ),
        focusedBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: CampusColors.green, width: 2),
        ),
        errorBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: CampusColors.danger),
        ),
        focusedErrorBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: CampusColors.danger, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: CampusSpace.md,
          vertical: CampusSpace.sm,
        ),
      ),
    );
  }
}
