import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // Light Theme Colors (from HTML designs)
  static const Color primaryLight = Color(0xFF005252);
  static const Color primaryContainerLight = Color(0xFF1B6B6B);
  static const Color secondaryLight = Color(0xFF006A6A);
  static const Color backgroundLight = Color(0xFFF9F9FF);
  static const Color surfaceLight = Color(0xFFF6F7F9);
  static const Color surfaceVariantLight = Color(0xFFDBE2F9);
  static const Color onSurfaceLight = Color(0xFF141B2C);
  static const Color onSurfaceVariantLight = Color(0xFF3F4948);
  static const Color outlineLight = Color(0xFF6F7979);
  static const Color outlineVariantLight = Color(0xFFBEC9C8);
  static const Color errorLight = Color(0xFFBA1A1A);
  static const Color cardBorderLight = Color(0xFFEAECF0);

  // Dark Theme Colors (from README + HTML sidebar)
  static const Color primaryDark = Color(0xFF8BD3D2);
  static const Color primaryContainerDark = Color(0xFF1B6B6B);
  static const Color secondaryDark = Color(0xFF96EFEE);
  static const Color backgroundDark = Color(0xFF0B0E14);
  static const Color surfaceDark = Color(0xFF151A25);
  static const Color surfaceVariantDark = Color(0xFF232838);
  static const Color onSurfaceDark = Color(0xFFE4E7EC);
  static const Color onSurfaceVariantDark = Color(0xFF8B92A8);
  static const Color outlineDark = Color(0xFF565D75);
  static const Color outlineVariantDark = Color(0xFF232838);
  static const Color errorDark = Color(0xFFF87171);
  static const Color cardBorderDark = Color(0xFF232838);

  // Sidebar Colors
  static const Color sidebarBg = Color(0xFF0F1B2D);
  static const Color sidebarActive = Color(0xFF16283F);
  static const Color sidebarBorder = Color(0xFF1B6B6B);
  static const Color sidebarBgLight = Color(0xFFF8F9FC);
  static const Color sidebarActiveLight = Color(0xFFEEF0FF);

  // Status Colors (shared)
  static const Color success = Color(0xFF22C55E);
  static const Color warning = Color(0xFFF59E0B);
  static const Color danger = Color(0xFFF87171);
  static const Color info = Color(0xFF2DD4BF);

  // Bill-specific colors
  static const Color billAmber = Color(0xFFE8A33D);
  static const Color billAmberLight = Color(0xFFFDF1E0);
  static const Color billCoral = Color(0xFFE57373);
  static const Color billCoralLight = Color(0xFFFFEBEE);

  // AI / Purple accent
  static const Color aiAccent = Color(0xFFA855F7);
  static const Color aiAccentLight = Color(0xFFA855F7);

  // Chart Colors
  static const Color chartPrimary = Color(0xFF1B6B6B);
  static const Color chartSecondary = Color(0xFF4FA9A9);
  static const Color chartTertiary = Color(0xFF87CACA);
  static const Color chartQuaternary = Color(0xFFB9ECEE);

  // Status Badge Backgrounds
  static const Color paidBg = Color(0x1F22C55E);
  static const Color dueSoonBg = Color(0x1FF59E0B);
  static const Color overdueBg = Color(0x1FF87171);
  static const Color aiTagBg = Color(0x1FA855F7);
}
