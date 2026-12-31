import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppTheme {
  // Deep OTT Black Theme
  static const Color background = Color(0xFF090C10);
  static const Color surfaceDark = Color(0xFF121824);
  static const Color surfaceCard = Color(0xFF1A2232);
  
  // Neon Accents
  static const Color primaryNeon = Color(0xFF00E5FF); // Vibrant Cyan
  static const Color secondaryNeon = Color(0xFFFF007A); // Hot Pink / Magenta
  static const Color accentPurple = Color(0xFF8A2BE2); // Royal Violet
  static const Color accentGold = Color(0xFFFFC107);
  
  // Glass Text Colors
  static const Color textPrimary = Color(0xFFF1F5F9);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF64748B);

  // Glassmorphic Gradient Borders
  static LinearGradient glassBorderGradient = LinearGradient(
    colors: [
      primaryNeon.withOpacity(0.5),
      secondaryNeon.withOpacity(0.3),
      Colors.white.withOpacity(0.1),
    ],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static LinearGradient glassBackgroundGradient = LinearGradient(
    colors: [
      const Color(0xFF1E293B).withOpacity(0.6),
      const Color(0xFF0F172A).withOpacity(0.4),
    ],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static ThemeData get darkTheme {
    return ThemeData(

      fontFamily: 'Grenze',
      brightness: Brightness.dark,
      scaffoldBackgroundColor: background,
      primaryColor: primaryNeon,
      colorScheme: const ColorScheme.dark(
        primary: primaryNeon,
        secondary: secondaryNeon,
        surface: surfaceDark,
        background: background,
      ),
      textTheme: GoogleFonts.outfitTextTheme(ThemeData.dark().textTheme).copyWith(
        displayLarge: TextStyle(color: textPrimary, fontWeight: FontWeight.bold, fontSize: 28),
        titleLarge: TextStyle(color: textPrimary, fontWeight: FontWeight.w700, fontSize: 20),
        titleMedium: TextStyle(color: textPrimary, fontWeight: FontWeight.w600, fontSize: 16),
        bodyLarge: TextStyle(color: textPrimary, fontSize: 14),
        bodyMedium: TextStyle(color: textSecondary, fontSize: 13),
      ),
      iconTheme: const IconThemeData(color: textPrimary),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
      ),
    );
  }
}
