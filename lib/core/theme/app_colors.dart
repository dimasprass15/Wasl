import 'package:flutter/material.dart';

/// Clean and modern brand color palette for Wasl (by Tahseena)
/// Carefully harmonized for both Light & Dark modes.
class AppColors {
  // Brand Gradients & Accents (Derived from Wasl Logo)
  static const Color brandDarkNavy = Color(0xFF1E3A52); // Logo dark text & shadow
  static const Color brandOceanic = Color(0xFF2C5364);  // Logo deep oceanic teal
  static const Color brandTeal = Color(0xFF38A3A5);     // Mid teal tone
  static const Color brandMint = Color(0xFF5CBDB9);     // Vibrant cyan-mint highlight
  static const Color brandLightMint = Color(0xFFE6F7F6);// Soft ambient background tint
  static const Color brandGold = Color(0xFFE5C158);      // Luxury Gold Accent

  // Clean Neutral System - LIGHT MODE
  static const Color background = Color(0xFFF8FAFC);    // Crisp modern slate-50
  static const Color surface = Color(0xFFFFFFFF);       // Pure white card surfaces
  static const Color surfaceElevated = Color(0xFFFFFFFF);
  static const Color border = Color(0xFFE2E8F0);        // Subtle divider & border line
  static const Color borderLight = Color(0xFFF1F5F9);

  // Text Hierarchy - LIGHT MODE
  static const Color textPrimary = Color(0xFF0F172A);   // Slate 900 for sharp readability
  static const Color textSecondary = Color(0xFF475569); // Slate 600 for descriptions
  static const Color textMuted = Color(0xFF94A3B8);     // Slate 400 for metadata & hints

  // Clean Neutral System - DARK MODE
  static const Color backgroundDark = Color(0xFF090D16);    // Deep Obsidian Slate
  static const Color surfaceDark = Color(0xFF0F1626);       // Elevated Dark Card Surface
  static const Color surfaceElevatedDark = Color(0xFF151F36);// High elevation card surface
  static const Color borderDark = Color(0xFF1E2A40);        // Subtle Dark Border
  static const Color borderLightDark = Color(0xFF2A3854);

  // Text Hierarchy - DARK MODE
  static const Color textPrimaryDark = Color(0xFFF8FAFC);   // Bright slate-50
  static const Color textSecondaryDark = Color(0xFF94A3B8); // Slate 400
  static const Color textMutedDark = Color(0xFF64748B);     // Slate 500

  // Functional / Status Colors
  static const Color liveIndicator = Color(0xFF10B981); // Emerald green for Live status
  static const Color activeChip = Color(0xFFE0F2FE);
  static const Color activeChipDark = Color(0xFF064E3B);
  static const Color danger = Color(0xFFF43F5E);
  static const Color warning = Color(0xFFF59E0B);

  // Brand Linear Gradients
  static const LinearGradient logoGradient = LinearGradient(
    colors: [brandOceanic, brandTeal, brandMint],
    begin: Alignment.bottomLeft,
    end: Alignment.topRight,
  );

  static const LinearGradient subtleMeshGradient = LinearGradient(
    colors: [Color(0xFFFFFFFF), Color(0xFFF0FDFD), Color(0xFFF8FAFC)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  static const LinearGradient darkMeshGradient = LinearGradient(
    colors: [Color(0xFF090D16), Color(0xFF0D1424), Color(0xFF090D16)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  static const LinearGradient primaryButtonGradient = LinearGradient(
    colors: [brandDarkNavy, brandOceanic],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  static const LinearGradient darkButtonGradient = LinearGradient(
    colors: [brandTeal, brandOceanic],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );
}
