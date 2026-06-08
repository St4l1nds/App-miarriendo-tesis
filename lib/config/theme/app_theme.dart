import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppTheme {
  static const Color primaryBlue = Color(0xFF3F51B5);
  static const Color secondaryViolet = Color(0xFF7E57C2);
  static const Color darkBlue = Color.fromARGB(255, 2, 4, 107);
  static const Color backgroundLight = Color(0xFFE8EAF6);
  static const Color statusRed = Color(0xFFE53935);
  static const Color appBarTitleColor = Color(0xFF0F172A);
  static const Color appBarSubtitleColor = Color(0xFF64748B);

  static TextTheme get _textTheme => GoogleFonts.ptSansTextTheme();

  static TextStyle appBarTitleStyle({
    Color color = appBarTitleColor,
    double fontSize = 24,
    FontWeight fontWeight = FontWeight.w800,
  }) {
    return GoogleFonts.ptSans(
      color: color,
      fontSize: fontSize,
      fontWeight: fontWeight,
      letterSpacing: 0,
      height: 1.05,
    );
  }

  static TextStyle appBarBadgeStyle({
    Color color = primaryBlue,
    double fontSize = 11.5,
  }) {
    return GoogleFonts.ptSans(
      color: color,
      fontSize: fontSize,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.55,
      height: 1,
    );
  }

  static TextStyle fabLabelStyle({
    Color color = Colors.white,
    double fontSize = 14.5,
  }) {
    return GoogleFonts.ptSans(
      color: color,
      fontSize: fontSize,
      fontWeight: FontWeight.w800,
      letterSpacing: 0.1,
      height: 1,
    );
  }

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primaryBlue,
        primary: primaryBlue,
        secondary: secondaryViolet,
        surface: backgroundLight,
        error: statusRed,
      ),
      scaffoldBackgroundColor: const Color(0xFFF5F6F8),
      textTheme: _textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: appBarTitleColor,
        surfaceTintColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 8,
        iconTheme: const IconThemeData(color: appBarTitleColor),
        actionsIconTheme: const IconThemeData(color: appBarTitleColor),
        titleTextStyle: appBarTitleStyle(fontSize: 22),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primaryBlue,
        foregroundColor: Colors.white,
        elevation: 8,
        extendedPadding: const EdgeInsets.symmetric(horizontal: 18),
        extendedTextStyle: fabLabelStyle(),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    );
  }
}
