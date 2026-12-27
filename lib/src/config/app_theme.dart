import 'package:flutter/foundation.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

class AppColors {
  static const primaryColor = Color(0xFF7C4DFF);
  static const secondaryLight = Color(0xFF00BFA5);
  static const secondaryDark = Color(0xFF03DAC6);
  static const lavender = Color(0xFFA78BFA);

  static const lightBg = Color(0xFFF9F9FC);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightSurfaceAlt = Color(0xFFF4F4F9);
  static const lightText = Color(0xFF181822);
  static const lightTextSecondary = Color(0xFF646478);
  static const lightOutline = Color(0x2418182A);

  static const darkBg = Color(0xFF000000);
  static const darkSurface = Color(0xFF000000);
  static const darkSurfaceElevated = Color(0xFF060609);
  static const darkSurfaceAlt = Color(0xFF0B0B10);
  static const darkText = Color(0xFFF2F2F7);
  static const darkTextSecondary = Color(0xFF8E8E9E);
  static const darkOutline = Color(0x2EFFFFFF);
}

class AppTheme {
  static final _baseInputDecoration = InputDecorationTheme(
    filled: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(21),
      borderSide: BorderSide.none,
    ),
    hintStyle: const TextStyle(
      fontWeight: FontWeight.w500,
    ),
  );

  static final _baseTextTheme = GoogleFonts.nunitoTextTheme(
    const TextTheme(
      headlineSmall:
          TextStyle(fontSize: 23, fontWeight: FontWeight.w800, height: 1.25),
      titleLarge: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
      titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      bodyLarge:
          TextStyle(fontSize: 15.5, height: 1.5, fontWeight: FontWeight.w400),
      bodyMedium: TextStyle(fontSize: 14.8, height: 1.48),
      bodySmall: TextStyle(fontSize: 12.5, height: 1.35),
      labelLarge: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
    ),
  );

  static const _snackBarTheme = SnackBarThemeData(
    behavior: SnackBarBehavior.floating,
    showCloseIcon: true,
    insetPadding: kIsWeb
        ? EdgeInsets.only(bottom: 150, left: 16, right: 16)
        : EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
    ),
  );

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: AppColors.lightBg,
      dividerColor: const Color(0x1818182A),
      textTheme: _baseTextTheme.apply(
        bodyColor: AppColors.lightText,
        displayColor: AppColors.lightText,
      ),
      snackBarTheme: _snackBarTheme.copyWith(
        backgroundColor: const Color(0xFF181822),
        contentTextStyle: const TextStyle(color: Colors.white),
        closeIconColor: Colors.white70,
      ),
      colorScheme: const ColorScheme.light(
        primary: AppColors.primaryColor,
        onPrimary: Colors.white,
        secondary: AppColors.secondaryLight,
        onSecondary: Colors.white,
        surface: AppColors.lightSurface,
        onSurface: AppColors.lightText,
        onSurfaceVariant: AppColors.lightTextSecondary,
        outline: AppColors.lightOutline,
        outlineVariant: Color(0x1A18182A),
        error: Color(0xFFDC2626),
        onError: Colors.white,
        surfaceContainerHighest: AppColors.lightSurfaceAlt,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.lightBg,
        foregroundColor: AppColors.lightText,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
      ),
      cardTheme: CardThemeData(
        color: AppColors.lightSurface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
      ),
      drawerTheme: const DrawerThemeData(
        backgroundColor: AppColors.lightBg,
        surfaceTintColor: Colors.transparent,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.lightSurface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.lightSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: Color(0x1C18182A)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: AppColors.lightSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0x1C18182A)),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: Color(0x1418182A),
        thickness: 1,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return AppColors.lightTextSecondary;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.primaryColor;
          }
          return Colors.white;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.primaryColor;
          }
          return const Color(0x5218182A);
        }),
        trackOutlineWidth: WidgetStateProperty.all(1.5),
      ),
      inputDecorationTheme: _baseInputDecoration.copyWith(
        fillColor: AppColors.lightSurface,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(21),
          borderSide: const BorderSide(color: Color(0x2418182A), width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(21),
          borderSide:
              const BorderSide(color: AppColors.primaryColor, width: 1.4),
        ),
        hintStyle: const TextStyle(
          color: Color(0xFF8A8A9C),
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.darkBg,
      dividerColor: const Color(0x1FFFFFFF),
      textTheme: _baseTextTheme.apply(
        bodyColor: AppColors.darkText,
        displayColor: AppColors.darkText,
      ),
      snackBarTheme: _snackBarTheme.copyWith(
        backgroundColor: const Color(0xFF101016),
        contentTextStyle: const TextStyle(color: Colors.white),
        closeIconColor: Colors.white70,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(Radius.circular(14)),
          side: BorderSide(color: Colors.white.withAlpha(36)),
        ),
      ),
      colorScheme: const ColorScheme.dark(
        primary: AppColors.primaryColor,
        onPrimary: Colors.white,
        secondary: AppColors.secondaryDark,
        onSecondary: Color(0xFF000000),
        surface: AppColors.darkSurface,
        onSurface: AppColors.darkText,
        onSurfaceVariant: AppColors.darkTextSecondary,
        outline: AppColors.darkOutline,
        outlineVariant: Color(0x1EFFFFFF),
        error: Color(0xFFEF9A9A),
        onError: Color(0xFF141414),
        surfaceContainerHighest: AppColors.darkSurfaceAlt,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.darkBg,
        foregroundColor: AppColors.darkText,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
      ),
      cardTheme: CardThemeData(
        color: AppColors.darkSurface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
      ),
      drawerTheme: const DrawerThemeData(
        backgroundColor: AppColors.darkBg,
        surfaceTintColor: Colors.transparent,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.darkSurfaceElevated,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.darkSurfaceElevated,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: Color(0x30FFFFFF)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: AppColors.darkSurfaceElevated,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0x30FFFFFF)),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: Color(0x1AFFFFFF),
        thickness: 1,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return const Color(0xFFD4D4DE);
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.primaryColor;
          }
          return Colors.black;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.lavender;
          }
          return const Color(0x73FFFFFF);
        }),
        trackOutlineWidth: WidgetStateProperty.all(1.5),
      ),
      inputDecorationTheme: _baseInputDecoration.copyWith(
        fillColor: AppColors.darkBg,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(21),
          borderSide: const BorderSide(color: Color(0x2EFFFFFF), width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(21),
          borderSide:
              const BorderSide(color: AppColors.lavender, width: 1.4),
        ),
        hintStyle: const TextStyle(
          color: Color(0xFF777785),
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
