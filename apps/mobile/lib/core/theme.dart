import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Warna SajiTepat — sama dengan web agar produk terasa satu.
class AppColors {
  static const bg = Color(0xFFF7F4EE);
  static const surface = Colors.white;
  static const surface2 = Color(0xFFFBF9F5);
  static const ink = Color(0xFF18231E);
  static const ink2 = Color(0xFF46534C);
  static const muted = Color(0xFF7B857F);
  static const line = Color(0xFFECE6DB);
  static const line2 = Color(0xFFF3EEE6);
  static const brand = Color(0xFF1E7A4E);
  static const brand700 = Color(0xFF0F5135);
  static const brand50 = Color(0xFFEAF4EE);
  static const brand100 = Color(0xFFD3EADC);
  static const brand900 = Color(0xFF0A3523);
  static const accent = Color(0xFFE8743B);
  static const accent50 = Color(0xFFFDF1E8);
  static const accent100 = Color(0xFFFADCC8);
  static const accent700 = Color(0xFFB5521F);
  static const lineStrong = Color(0xFFDCD4C6);
  static const warn = Color(0xFFB7791F);
  static const warn50 = Color(0xFFFBF3E2);
  static const danger = Color(0xFFC2412F);
  static const danger50 = Color(0xFFFBEBE8);
  static const info50 = Color(0xFFEAF1F8);
  static const infoInk = Color(0xFF2F5F8F);
  // warna data
  static const produced = Color(0xFF55799C);
  static const sold = Color(0xFF1E7A4E);
  static const unsold = Color(0xFFD9A23A);
  static const wasted = Color(0xFFC2412F);
  static const stockout = Color(0xFF7E5BB5);
  static const stockout50 = Color(0xFFF2EDFA);
}

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.brand,
      primary: AppColors.brand,
      secondary: AppColors.accent,
      surface: AppColors.surface,
      error: AppColors.danger,
    ),
    scaffoldBackgroundColor: AppColors.bg,
  );
  final text = GoogleFonts.plusJakartaSansTextTheme(base.textTheme).apply(bodyColor: AppColors.ink, displayColor: AppColors.ink);
  final border = OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.lineStrong));
  return base.copyWith(
    textTheme: text.copyWith(
      headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.3),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: GoogleFonts.plusJakartaSans(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.ink),
      iconTheme: const IconThemeData(color: AppColors.ink),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: AppColors.line)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(borderSide: const BorderSide(color: AppColors.brand, width: 1.6)),
      errorBorder: border.copyWith(borderSide: const BorderSide(color: AppColors.danger)),
      labelStyle: const TextStyle(color: AppColors.muted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: AppColors.ink2,
        side: const BorderSide(color: AppColors.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, fontSize: 14),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.surface,
      height: 72,
      elevation: 0,
      indicatorColor: AppColors.brand50,
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => GoogleFonts.plusJakartaSans(
          fontSize: 12,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600,
          color: s.contains(WidgetState.selected) ? AppColors.brand : AppColors.muted)),
      iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: s.contains(WidgetState.selected) ? AppColors.brand : AppColors.muted)),
    ),
    chipTheme: base.chipTheme.copyWith(
      side: const BorderSide(color: AppColors.line),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      labelStyle: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600, fontSize: 13, color: AppColors.ink2),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.ink,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      contentTextStyle: GoogleFonts.plusJakartaSans(color: Colors.white, fontWeight: FontWeight.w600),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.line2, space: 1),
  );
}
