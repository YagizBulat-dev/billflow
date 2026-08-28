import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_colors.dart';

class AppTextStyles {
  AppTextStyles._();

  static TextStyle _base({required bool isDark}) {
    final color = isDark ? AppColors.onSurfaceDark : AppColors.onSurfaceLight;
    return GoogleFonts.inter(color: color);
  }

  static TextStyle pageTitle(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return _base(isDark: isDark).copyWith(
      fontSize: 28,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.01,
      height: 36 / 28,
    );
  }

  static TextStyle metricLarge(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return _base(isDark: isDark).copyWith(
      fontSize: 32,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.02,
      height: 40 / 32,
    );
  }

  static TextStyle metricXLarge(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return _base(isDark: isDark).copyWith(
      fontSize: 36,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.02,
      height: 44 / 36,
    );
  }

  static TextStyle sectionLabel(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = isDark
        ? AppColors.onSurfaceVariantDark
        : AppColors.onSurfaceVariantLight;
    return GoogleFonts.inter(
      color: color,
      fontSize: 12,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.05,
      height: 16 / 12,
    );
  }

  static TextStyle bodyMain(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return _base(
      isDark: isDark,
    ).copyWith(fontSize: 14, fontWeight: FontWeight.w400, height: 20 / 14);
  }

  static TextStyle bodySecondary(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = isDark
        ? AppColors.onSurfaceVariantDark
        : AppColors.onSurfaceVariantLight;
    return GoogleFonts.inter(
      color: color,
      fontSize: 14,
      fontWeight: FontWeight.w400,
      height: 20 / 14,
    );
  }

  static TextStyle sidebarPrimary(BuildContext context) {
    return GoogleFonts.inter(
      color: Colors.white,
      fontSize: 14,
      fontWeight: FontWeight.w500,
      height: 20 / 14,
    );
  }

  static TextStyle sidebarSecondary(BuildContext context) {
    return GoogleFonts.inter(
      color: Colors.white,
      fontSize: 12,
      fontWeight: FontWeight.w400,
      height: 16 / 12,
    );
  }
}
