import 'package:flutter/material.dart';

/// Colors from the approved design (navy + teal + soft purple, blue-grey ground).
class AppColors {
  AppColors._();
  static const navy = Color(0xFF1D2B64);
  static const navyInk = Color(0xFF10183A);
  static const teal = Color(0xFF3BB8B2);
  static const tealDeep = Color(0xFF126B66);
  static const tealTint = Color(0xFFCFEDEA);
  static const tealSoft = Color(0xFFDDF1EF);
  static const blue = Color(0xFF2A4BA0);
  static const blueDeep = Color(0xFF24548F);
  static const skyTint = Color(0xFFD7E6F5);
  static const purple = Color(0xFF5B4BB0);
  static const purpleTint = Color(0xFFDED9F5);
  static const purpleSoft = Color(0xFFE6E2F7);
  static const orangeTint = Color(0xFFFCE6D4);
  static const orangeInk = Color(0xFF9A4A12);
  static const ground = Color(0xFFE8EEF5);
  static const line = Color(0xFFDCE4EE);
  static const lineSoft = Color(0xFFE6ECF3);
  static const ink = Color(0xFF17191E);
  static const inkSoft = Color(0xFF2B3550);
  static const muted = Color(0xFF5A6680);
  static const onNavyMuted = Color(0xFFB8C3E8);
  static const mint = Color(0xFF7FE0C9);
  static const red = Color(0xFFB42328);
  static const redTint = Color(0xFFFDE7E8);
  static const green = Color(0xFF157A55);
  static const greenTint = Color(0xFFE3F2EA);
  static const whatsapp = Color(0xFF1F7A4D);

  static const chart = [teal, Color(0xFF3D74B8), Color(0xFF7B6FC4), Color(0xFFA7DCD8), Color(0xFF7FB0E0), navy];
}

const appFont = 'IBMPlexSansArabic';

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.navy,
    primary: AppColors.navy,
    secondary: AppColors.teal,
    surface: Colors.white,
    error: AppColors.red,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: appFont);
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.ground,
    textTheme: base.textTheme.apply(bodyColor: AppColors.ink, displayColor: AppColors.ink, fontFamily: appFont),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.ground,
      foregroundColor: AppColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontFamily: appFont, fontSize: 20, fontWeight: FontWeight.w600, color: AppColors.ink),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: AppColors.line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: AppColors.line)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: AppColors.blue, width: 1.6)),
      labelStyle: const TextStyle(color: AppColors.muted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontFamily: appFont, fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.ink,
        minimumSize: const Size(0, 48),
        side: const BorderSide(color: AppColors.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontFamily: appFont, fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.navy,
      contentTextStyle: const TextStyle(fontFamily: appFont, color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      showDragHandle: true,
    ),
    dialogTheme: DialogThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
  );
}
