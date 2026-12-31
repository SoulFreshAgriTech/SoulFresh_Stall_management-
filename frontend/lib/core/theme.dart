import 'package:flutter/material.dart';

/// Colours used across the app. The first five are the brand colours; the
/// others are lighter or darker versions of them.
///
/// On the stall map, light green always means free and blue always means
/// booked.
class AppColors {
  static const ink = Color(0xFF002300);
  static const forest = Color(0xFF357904);
  static const mint = Color(0xFFA6D3BC);
  static const steel = Color(0xFF699BC9);
  static const royal = Color(0xFF255CB8);

  static const royalDeep = Color(0xFF1B4488);
  static const blueSoft = Color(0xFFE4EDF7);
  static const mintSoft = Color(0xFFE6F3EB);

  static const muted = Color(0xFF4B5F4E);
  static const ground = Color(0xFFF8FAF8);
  static const surface = Color(0xFFFFFFFF);
  static const line = Color(0xFFDCE5DF);

  static const free = Color(0xFF2C6603);
  static const freeSoft = Color(0xFFCFE8DA);
  static const freeEdge = Color(0xFF78B093);
  static const booked = royal;
  static const bookedDeep = royalDeep;
  static const closed = Color(0xFF5A6B5E);
  static const closedSoft = Color(0xFFE8EDE9);

  static const notice = blueSoft;
  static const noticeText = royalDeep;

  static const gateEdge = Color(0xFF47749E);
  static const block = Color(0xFFCAD6CE);
  static const blockEdge = Color(0xFF93A699);

  /// Only for errors and for cancelling or deleting.
  static const error = Color(0xFFB3261E);
  static const errorSoft = Color(0xFFFBE9E7);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.royal,
    primary: AppColors.royal,
    onPrimary: Colors.white,
    surface: AppColors.surface,
    onSurface: AppColors.ink,
    error: AppColors.error,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));

  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: width),
      );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: 'Mukta',
    scaffoldBackgroundColor: AppColors.ground,
    dividerColor: AppColors.line,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.ground,
      foregroundColor: AppColors.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: border(AppColors.line),
      enabledBorder: border(AppColors.line),
      focusedBorder: border(AppColors.royal, 2),
      errorBorder: border(AppColors.error),
      focusedErrorBorder: border(AppColors.error, 2),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: AppColors.surface,
      indicatorColor: AppColors.mintSoft,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.royal,
        foregroundColor: Colors.white,
        elevation: 0,
        minimumSize: const Size(64, 50),
        shape: shape,
        textStyle: const TextStyle(
            fontFamily: 'Mukta', fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.royalDeep,
        minimumSize: const Size(64, 50),
        shape: shape,
        side: const BorderSide(color: AppColors.line),
        textStyle: const TextStyle(
            fontFamily: 'Mukta', fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.muted,
        selectedBackgroundColor: AppColors.mintSoft,
        selectedForegroundColor: AppColors.forest,
        side: const BorderSide(color: AppColors.line),
      ),
    ),
    chipTheme: const ChipThemeData(
      backgroundColor: AppColors.surface,
      side: BorderSide(color: AppColors.line),
      shape: StadiumBorder(),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.ink,
    ),
  );
}
