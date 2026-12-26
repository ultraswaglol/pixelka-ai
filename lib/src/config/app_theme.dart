import 'package:flutter/foundation.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

class AppColors {
  static const primaryColor = Color(0xFF7C4DFF);
  static const secondaryLight = Color(0xFF651FFF);
  static const secondaryDark = Color(0xFFB388FF);

  static const lightBg = Color(0xFFF6F6FA);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightSurfaceAlt = Color(0xFFEEEFF5);
  static const lightText = Color(0xFF191922);
  static const lightTextSecondary = Color(0xFF646478);
  static const lightOutline = Color(0xFFE0E0EC);

  static const darkBg = Color(0xFF000000);
  static const darkSurface = Color(0xFF111116);
  static const darkSurfaceAlt = Color(0xFF1B1B24);
  static const darkText = Color(0xFFECECF2);
  static const darkTextSecondary = Color(0xFF9898AA);
  static const darkOutline = Color(0xFF272734);
}

class AppTheme {
  static final _baseInputDecoration = InputDecorationTheme(
    filled: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(20),
      borderSide: BorderSide.none,
    ),
    hintStyle: const TextStyle(
      fontWeight: FontWeight.w500,
    ),
  );

  static final _baseTextTheme = GoogleFonts.nunitoTextTheme(
    const TextTheme(
      headlineSmall:
          TextStyle(fontSize: 23, fontWeight: FontWeight.w700, height: 1.25),
      titleLarge: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
      titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      bodyLarge:
          TextStyle(fontSize: 16, height: 1.5, fontWeight: FontWeight.w400),
      bodyMedium: TextStyle(fontSize: 15, height: 1.48),
      bodySmall: TextStyle(fontSize: 12.5, height: 1.35),
      labelLarge: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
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
      dividerColor: AppColors.lightOutline,
      textTheme: _baseTextTheme.apply(
        bodyColor: AppColors.lightText,
        displayColor: AppColors.lightText,
      ),
      snackBarTheme: _snackBarTheme.copyWith(
        backgroundColor: const Color(0xFF23232E),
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
        outlineVariant: AppColors.lightOutline,
        error: Color(0xFFD32F2F),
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
          borderRadius: BorderRadius.circular(16),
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
          borderRadius: BorderRadius.circular(20),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.lightOutline,
        thickness: 1,
      ),
      inputDecorationTheme: _baseInputDecoration.copyWith(
        fillColor: AppColors.lightSurface,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: const BorderSide(color: AppColors.lightOutline, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide:
              const BorderSide(color: AppColors.primaryColor, width: 1.4),
        ),
        hintStyle: const TextStyle(
          color: AppColors.lightTextSecondary,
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
      dividerColor: AppColors.darkOutline,
      textTheme: _baseTextTheme.apply(
        bodyColor: AppColors.darkText,
        displayColor: AppColors.darkText,
      ),
      snackBarTheme: _snackBarTheme.copyWith(
        backgroundColor: const Color(0xFF23232E),
        contentTextStyle: const TextStyle(color: Colors.white),
        closeIconColor: Colors.white70,
      ),
      colorScheme: const ColorScheme.dark(
        primary: AppColors.primaryColor,
        onPrimary: Colors.white,
        secondary: AppColors.secondaryDark,
        onSecondary: Color(0xFF141122),
        surface: AppColors.darkSurface,
        onSurface: AppColors.darkText,
        onSurfaceVariant: AppColors.darkTextSecondary,
        outline: AppColors.darkOutline,
        outlineVariant: AppColors.darkOutline,
        error: Color(0xFFEF9A9A),
        onError: Color(0xFF1E1E1E),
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
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      drawerTheme: const DrawerThemeData(
        backgroundColor: Color(0xFF0A0A0E),
        surfaceTintColor: Colors.transparent,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.darkSurface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.darkSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.darkOutline,
        thickness: 1,
      ),
      inputDecorationTheme: _baseInputDecoration.copyWith(
        fillColor: AppColors.darkSurface,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: const BorderSide(color: AppColors.darkOutline, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide:
              const BorderSide(color: AppColors.primaryColor, width: 1.4),
        ),
        hintStyle: const TextStyle(
          color: AppColors.darkTextSecondary,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
