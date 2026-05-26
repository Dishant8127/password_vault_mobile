// lib/theme/app_theme.dart
// Premium dark theme for PasswordVault Mobile

import 'package:flutter/material.dart';

class AppTheme {
  // ── Colors ──────────────────────────────────────────────────────
  static const Color background    = Color(0xFF0A0E1A);
  static const Color surface       = Color(0xFF111827);
  static const Color surfaceCard   = Color(0xFF1A2235);
  static const Color surfaceBorder = Color(0xFF2D3748);
  static const Color primary       = Color(0xFF6C63FF);
  static const Color primaryLight  = Color(0xFF8B85FF);
  static const Color accent        = Color(0xFF00D9FF);
  static const Color success       = Color(0xFF10B981);
  static const Color warning       = Color(0xFFF59E0B);
  static const Color error         = Color(0xFFEF4444);
  static const Color textPrimary   = Color(0xFFF1F5F9);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted     = Color(0xFF475569);

  // Category colors
  static const Map<String, Color> categoryColors = {
    'Personal':      Color(0xFF6C63FF),
    'Work':          Color(0xFF3B82F6),
    'Finance':       Color(0xFF10B981),
    'Social Media':  Color(0xFFEC4899),
    'Shopping':      Color(0xFFF59E0B),
    'Entertainment': Color(0xFF8B5CF6),
    'Education':     Color(0xFF06B6D4),
    'Other':         Color(0xFF64748B),
    'All':           Color(0xFF6C63FF),
  };

  static Color getCategoryColor(String category) =>
      categoryColors[category] ?? categoryColors['Other']!;

  // ── Theme ────────────────────────────────────────────────────────
  static ThemeData get dark => ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: background,
    colorScheme: const ColorScheme.dark(
      surface: surface,
      primary: primary,
      secondary: accent,
      error: error,
      onPrimary: Colors.white,
      onSurface: textPrimary,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: background,
      foregroundColor: textPrimary,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: textPrimary,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
      ),
    ),
    cardTheme: CardThemeData(
      color: surfaceCard,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: surfaceBorder, width: 1),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: surfaceBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: surfaceBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: primary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: error),
      ),
      labelStyle: const TextStyle(color: textSecondary),
      hintStyle: const TextStyle(color: textMuted),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        minimumSize: const Size(double.infinity, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        elevation: 0,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: primary),
    ),
    iconTheme: const IconThemeData(color: textSecondary),
    dividerTheme: const DividerThemeData(color: surfaceBorder, thickness: 1),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: surfaceCard,
      contentTextStyle: const TextStyle(color: textPrimary),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      behavior: SnackBarBehavior.floating,
    ),
    bottomNavigationBarTheme: const BottomNavigationBarThemeData(
      backgroundColor: surface,
      selectedItemColor: primary,
      unselectedItemColor: textMuted,
    ),
  );
}
