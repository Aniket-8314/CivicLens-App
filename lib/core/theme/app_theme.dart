import 'package:flutter/material.dart';

/// Material 3 Light & Dark themes for CivicLens.
///
/// Colors are aligned with the existing React + Tailwind dashboard
/// (slate-900 primary, blue-600 accent, semantic status colors).
class AppTheme {
  AppTheme._();

  static const Color primarySlate = Color(0xFF0F172A);
  static const Color accentBlue = Color(0xFF2563EB);
  static const Color successGreen = Color(0xFF10B981);
  static const Color warningAmber = Color(0xFFF59E0B);
  static const Color dangerRed = Color(0xFFE11D48);
  static const Color infoIndigo = Color(0xFF4F46E5);
  static const Color reopenOrange = Color(0xFFEA580C);

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: accentBlue,
      brightness: Brightness.light,
      primary: accentBlue,
      secondary: primarySlate,
      surface: Colors.white,
      error: dangerRed,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFFF8FAFC),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: primarySlate,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: accentBlue, width: 1.5),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accentBlue,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: accentBlue,
      brightness: Brightness.dark,
      primary: const Color(0xFF60A5FA),
      surface: const Color(0xFF1E293B),
      error: const Color(0xFFFB7185),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFF0F172A),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF0F172A),
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: const Color(0xFF1E293B),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFF334155)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF1E293B),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF475569)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF334155)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF60A5FA), width: 1.5),
        ),
      ),
    );
  }

  static Color statusColor(String status) {
    switch (status) {
      case 'Resolved':
        return successGreen;
      case 'In Progress':
        return warningAmber;
      case 'Acknowledged':
        return infoIndigo;
      case 'Reopened':
        return reopenOrange;
      case 'Withdrawn':
        return const Color(0xFF64748B);
      case 'Reported':
      default:
        return dangerRed;
    }
  }

  static Color categoryColor(String category) {
    switch (category) {
      case 'Road':
        return const Color(0xFF334155);
      case 'Water':
        return const Color(0xFF0284C7);
      case 'Electricity':
        return const Color(0xFFD97706);
      case 'Sanitation':
        return const Color(0xFF059669);
      default:
        return accentBlue;
    }
  }

  static IconData categoryIcon(String category) {
    switch (category) {
      case 'Road':
        return Icons.add_road_rounded;
      case 'Water':
        return Icons.water_drop_rounded;
      case 'Electricity':
        return Icons.bolt_rounded;
      case 'Sanitation':
        return Icons.cleaning_services_rounded;
      default:
        return Icons.report_problem_rounded;
    }
  }
}
