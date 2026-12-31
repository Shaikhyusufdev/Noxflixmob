import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../widgets/glass_background.dart';

class AppTheme {
  // Deep OTT Black Theme
  static const Color background = Color(0xFF000000);
  static const Color surfaceDark = Color(0xD91C1C1E);
  static const Color surfaceCard = Color(0xD9262629);
  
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

  // Liquid glass tokens
  static const Color glassHighlight = Color(0x59FFFFFF); // upar ki chamak
  static const Color glassEdge = Color(0x26FFFFFF); // patli border
  static const double glassBlur = 18;

  static const LinearGradient neonGradient = LinearGradient(
    colors: [primaryNeon, accentPurple, secondaryNeon],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static List<BoxShadow> neonGlow([Color color = primaryNeon]) => [
        BoxShadow(
          color: color.withValues(alpha: 0.28),
          blurRadius: 18,
          spreadRadius: -4,
        ),
      ];

  static RoundedRectangleBorder _glassShape(double r) =>
      RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(r),
        side: const BorderSide(color: glassEdge),
      );

  static OutlineInputBorder _glassInput(Color c) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: c),
      );

  /// Neutral frosted glass card
  static BoxDecoration liquid([double r = 24]) => BoxDecoration(
        borderRadius: BorderRadius.circular(r),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.18),
            Colors.white.withValues(alpha: 0.07),
            Colors.white.withValues(alpha: 0.11),
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      );

  static ThemeData get darkTheme {
    return ThemeData(

      fontFamily: 'Grenze',
      brightness: Brightness.dark,
      scaffoldBackgroundColor: Colors.transparent,
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: GlassPageTransitions(),
      }),
      dialogTheme: DialogThemeData(
        backgroundColor: const Color(0xE61A2436),
        shape: _glassShape(24),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: const Color(0xE61A2436),
        shape: _glassShape(28),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.08),
        hintStyle: const TextStyle(color: textSecondary),
        border: _glassInput(glassEdge),
        enabledBorder: _glassInput(glassEdge),
        focusedBorder: _glassInput(primaryNeon),
      ),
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
        scrolledUnderElevation: 0,
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
      ),
    );
  }
}
