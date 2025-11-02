import 'package:flutter/material.dart';

/// Sentinel Security Platform Theme
///
/// Design Language: Futuristic, Premium, Trustworthy
/// - Glass panels with blur effects
/// - Soft neon accents (cyan/blue)
/// - Dark theme focused (security aesthetic)
/// - 3D depth with shadows and elevation
/// - High contrast for accessibility
/// - Calm, non-alarming color palette
class SentinelTheme {
  // Core Brand Colors
  static const Color primaryCyan = Color(0xFF00E5FF);      // Bright cyan
  static const Color primaryBlue = Color(0xFF1E88E5);      // Deep blue
  static const Color accentGreen = Color(0xFF4CAF50);      // Success green
  static const Color warningAmber = Color(0xFFFF9800);     // Warning amber
  static const Color dangerRed = Color(0xFFF44336);        // Error red

  // Dark Theme Base Colors
  static const Color darkBackground = Color(0xFF0A0A0A);   // Deep black
  static const Color darkSurface = Color(0xFF1A1A1A);     // Dark gray
  static const Color darkPanel = Color(0xFF2A2A2A);       // Panel gray
  static const Color darkBorder = Color(0xFF3A3A3A);      // Border gray

  // Light Theme Base Colors (for future use)
  static const Color lightBackground = Color(0xFFF5F5F5);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightPanel = Color(0xFFF0F0F0);

  // Text Colors
  static const Color textPrimary = Color(0xFFFFFFFF);     // Pure white
  static const Color textSecondary = Color(0xFFB0B0B0);   // Light gray
  static const Color textTertiary = Color(0xFF808080);    // Medium gray
  static const Color textCyan = Color(0xFF00E5FF);        // Accent text

  /// Dark Theme Configuration (Primary Theme)
  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,

      // Color Scheme
      colorScheme: const ColorScheme.dark(
        primary: primaryCyan,
        primaryContainer: primaryBlue,
        secondary: accentGreen,
        tertiary: warningAmber,
        error: dangerRed,
        background: darkBackground,
        surface: darkSurface,
        surfaceVariant: darkPanel,
        outline: darkBorder,
        onPrimary: Colors.black,
        onSecondary: Colors.white,
        onSurface: textPrimary,
        onBackground: textPrimary,
      ),

      // App Bar Theme
      appBarTheme: const AppBarTheme(
        backgroundColor: darkBackground,
        foregroundColor: textPrimary,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w600,
          fontFamily: 'Inter',
        ),
      ),

      // Card Theme
      cardTheme: CardThemeData(
        color: darkSurface,
        shadowColor: primaryCyan.withOpacity(0.1),
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: darkBorder,
            width: 1,
          ),
        ),
      ),

      // Elevated Button Theme
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryCyan,
          foregroundColor: Colors.black,
          elevation: 4,
          shadowColor: primaryCyan.withOpacity(0.3),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            fontFamily: 'Inter',
          ),
        ),
      ),

      // Outlined Button Theme
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primaryCyan,
          side: const BorderSide(color: primaryCyan, width: 2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        ),
      ),

      // Text Button Theme
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primaryCyan,
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            fontFamily: 'Inter',
          ),
        ),
      ),

      // Input Decoration Theme
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: darkPanel,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: darkBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: darkBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: primaryCyan, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: dangerRed),
        ),
        labelStyle: const TextStyle(color: textSecondary),
        hintStyle: const TextStyle(color: textTertiary),
      ),

      // Chip Theme
      chipTheme: ChipThemeData(
        backgroundColor: darkPanel,
        selectedColor: primaryCyan.withOpacity(0.2),
        disabledColor: darkBorder,
        labelStyle: const TextStyle(color: textPrimary),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),

      // Progress Indicator Theme
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: primaryCyan,
        linearTrackColor: darkBorder,
        circularTrackColor: darkBorder,
      ),

      // Switch Theme
      switchTheme: SwitchThemeData(
        thumbColor: MaterialStateProperty.resolveWith((states) {
          if (states.contains(MaterialState.selected)) {
            return primaryCyan;
          }
          return textSecondary;
        }),
        trackColor: MaterialStateProperty.resolveWith((states) {
          if (states.contains(MaterialState.selected)) {
            return primaryCyan.withOpacity(0.3);
          }
          return darkBorder;
        }),
      ),

      // Slider Theme
      sliderTheme: SliderThemeData(
        activeTrackColor: primaryCyan,
        inactiveTrackColor: darkBorder,
        thumbColor: primaryCyan,
        overlayColor: primaryCyan.withOpacity(0.2),
      ),

      // Typography
      textTheme: const TextTheme(
        displayLarge: TextStyle(
          color: textPrimary,
          fontSize: 32,
          fontWeight: FontWeight.bold,
          fontFamily: 'Inter',
        ),
        displayMedium: TextStyle(
          color: textPrimary,
          fontSize: 28,
          fontWeight: FontWeight.w600,
          fontFamily: 'Inter',
        ),
        displaySmall: TextStyle(
          color: textPrimary,
          fontSize: 24,
          fontWeight: FontWeight.w600,
          fontFamily: 'Inter',
        ),
        headlineMedium: TextStyle(
          color: textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w500,
          fontFamily: 'Inter',
        ),
        titleLarge: TextStyle(
          color: textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w500,
          fontFamily: 'Inter',
        ),
        bodyLarge: TextStyle(
          color: textPrimary,
          fontSize: 16,
          fontWeight: FontWeight.normal,
          fontFamily: 'Inter',
        ),
        bodyMedium: TextStyle(
          color: textSecondary,
          fontSize: 14,
          fontWeight: FontWeight.normal,
          fontFamily: 'Inter',
        ),
        bodySmall: TextStyle(
          color: textTertiary,
          fontSize: 12,
          fontWeight: FontWeight.normal,
          fontFamily: 'Inter',
        ),
        labelLarge: TextStyle(
          color: textCyan,
          fontSize: 14,
          fontWeight: FontWeight.w500,
          fontFamily: 'Inter',
        ),
      ),

      // Icon Theme
      iconTheme: const IconThemeData(
        color: textSecondary,
        size: 24,
      ),

      // Bottom Navigation Bar Theme
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: darkSurface,
        selectedItemColor: primaryCyan,
        unselectedItemColor: textTertiary,
        type: BottomNavigationBarType.fixed,
        elevation: 8,
      ),

      // Drawer Theme
      drawerTheme: const DrawerThemeData(
        backgroundColor: darkSurface,
        surfaceTintColor: Colors.transparent,
      ),

      // Dialog Theme
      dialogTheme: DialogThemeData(
        backgroundColor: darkSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        titleTextStyle: const TextStyle(
          color: textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w600,
          fontFamily: 'Inter',
        ),
        contentTextStyle: const TextStyle(
          color: textSecondary,
          fontSize: 16,
          fontFamily: 'Inter',
        ),
      ),

      // Snackbar Theme
      snackBarTheme: SnackBarThemeData(
        backgroundColor: darkPanel,
        contentTextStyle: const TextStyle(
          color: textPrimary,
          fontFamily: 'Inter',
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// Light Theme Configuration (Future Use)
  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: const ColorScheme.light(
        primary: primaryBlue,
        secondary: accentGreen,
        background: lightBackground,
        surface: lightSurface,
      ),
      // TODO: Implement light theme details
    );
  }

}

/// Custom colors for Sentinel-specific UI elements
class SentinelColors {
  // Threat Level Colors
  static const Color threatHigh = Color(0xFFFF1744);     // Critical red
  static const Color threatMedium = Color(0xFFFF9800);   // Warning orange
  static const Color threatLow = Color(0xFFFFEB3B);      // Caution yellow
  static const Color threatNone = Color(0xFF4CAF50);     // Safe green

  // Sentinel Orb Colors
  static const Color orbCore = Color(0xFF00E5FF);        // Bright cyan core
  static const Color orbRing1 = Color(0xFF1E88E5);       // Blue ring
  static const Color orbRing2 = Color(0xFF3F51B5);       // Deep blue ring
  static const Color orbGlow = Color(0xFF00E5FF);        // Cyan glow

  // Status Colors
  static const Color statusScanning = Color(0xFF2196F3); // Blue
  static const Color statusProtected = Color(0xFF4CAF50); // Green
  static const Color statusThreat = Color(0xFFFF5722);   // Red-orange
  static const Color statusQuarantine = Color(0xFFFF9800); // Orange
  static const Color statusUpdate = Color(0xFF9C27B0);   // Purple
}

/// Gradient definitions for UI elements
class SentinelGradients {
  static const LinearGradient orbGradient = LinearGradient(
    colors: [
      Color(0xFF00E5FF),
      Color(0xFF1E88E5),
      Color(0xFF3F51B5),
    ],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient panelGradient = LinearGradient(
    colors: [
      Color(0xFF1A1A1A),
      Color(0xFF2A2A2A),
    ],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient buttonGradient = LinearGradient(
    colors: [
      Color(0xFF00E5FF),
      Color(0xFF1E88E5),
    ],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}