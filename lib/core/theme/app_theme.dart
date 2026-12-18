import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

class AppPalette {
  // Тёплая приглушённая красная шкала: белый/чёрный как основа и мягкий
  // «капиллярный» красный только для акцента, статуса и ключевых цифр.
  static const primary = Color(0xFFB85A5A);
  static const primaryDeep = Color(0xFF994444);
  static const pink = Color(0xFFBF7777);
  static const mint = Color(0xFFBC6B6B);
  static const amber = Color(0xFFA56A54);
  static const danger = Color(0xFFB54D4D);

  static const lightSurface = Color(0xFFFFFFFF);
  static const lightSurfaceRaised = Color(0xFFF6F2F1);
  static const lightOutline = Color(0xFFDED6D3);
  static const lightOutlineVariant = Color(0xFFEEE8E6);

  static const darkSurface = Color(0xFF161414);
  static const darkSurfaceRaised = Color(0xFF211D1D);
  static const darkOutline = Color(0xFF3A3332);
  static const darkOutlineVariant = Color(0xFF292424);

  static const lightBackground = [
    Color(0xFFFFFFFF),
    Color(0xFFFFFFFF),
    Color(0xFFFDFBFB),
  ];

  static const darkBackground = [
    Color(0xFF0B0A0A),
    Color(0xFF0D0C0C),
    Color(0xFF100E0E),
  ];
}

class AppTheme {
  static ThemeData lightTheme = _build(Brightness.light);
  static ThemeData darkTheme = _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final scheme = ColorScheme(
      brightness: brightness,
      primary: isDark ? const Color(0xFFE09393) : AppPalette.primary,
      onPrimary: isDark ? const Color(0xFF231515) : Colors.white,
      secondary: isDark ? const Color(0xFFD9A09A) : AppPalette.primaryDeep,
      onSecondary: isDark ? const Color(0xFF231515) : Colors.white,
      error: isDark ? const Color(0xFFE29B9B) : AppPalette.danger,
      onError: isDark ? const Color(0xFF231515) : Colors.white,
      surface: isDark ? AppPalette.darkSurface : AppPalette.lightSurface,
      onSurface: isDark ? const Color(0xFFF3EFED) : const Color(0xFF1E1918),
      surfaceContainerHighest: isDark
          ? AppPalette.darkSurfaceRaised
          : AppPalette.lightSurfaceRaised,
      outline: isDark ? AppPalette.darkOutline : AppPalette.lightOutline,
      outlineVariant: isDark
          ? AppPalette.darkOutlineVariant
          : AppPalette.lightOutlineVariant,
      shadow: Colors.black,
      scrim: Colors.black,
      inverseSurface: isDark ? const Color(0xFFF3EFED) : const Color(0xFF1E1918),
      onInverseSurface: isDark ? const Color(0xFF1E1918) : Colors.white,
      inversePrimary: isDark ? AppPalette.primary : const Color(0xFFE09393),
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: Colors.transparent,
      splashFactory: NoSplash.splashFactory,
      visualDensity: VisualDensity.standard,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
    );

    final textTheme = base.textTheme
        .apply(
          bodyColor: scheme.onSurface,
          displayColor: scheme.onSurface,
        )
        .copyWith(
          displayLarge: base.textTheme.displayLarge?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -1.6,
          ),
          headlineLarge: base.textTheme.headlineLarge?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -1.0,
          ),
          headlineMedium: base.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.7,
          ),
          titleLarge: base.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
          titleMedium: base.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
          labelLarge: base.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        );

    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark
            ? const Color(0xFF1F1B1B)
            : AppPalette.lightSurfaceRaised,
        hintStyle: TextStyle(
          color: scheme.onSurface.withValues(alpha: 0.42),
          fontWeight: FontWeight.w500,
        ),
        labelStyle: TextStyle(color: scheme.onSurface.withValues(alpha: 0.62)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(
            color: scheme.primary.withValues(alpha: 0.72),
            width: 1.4,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor:
            isDark ? const Color(0xFF2A2424) : const Color(0xFF241E1E),
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        insetPadding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: 0.8),
        thickness: 1,
        space: 1,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: isDark
            ? const Color(0xFF1B1818)
            : Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: Colors.transparent,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 54),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: scheme.primary,
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
