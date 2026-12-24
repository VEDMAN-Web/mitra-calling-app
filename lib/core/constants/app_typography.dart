import 'package:flutter/material.dart';

import 'app_colors.dart';

class AppTypography {
  AppTypography._();

  /// Running text.
  static const String fontFamily = 'PlusJakartaSans';

  /// Titles, names, numbers and buttons.
  static const String displayFamily = 'Gabarito';

  /// Gabarito has no ₹: that sign comes from the text font.
  static const List<String> _fallback = [fontFamily];

  static const TextStyle logo = TextStyle(
    fontFamily: displayFamily,
    fontFamilyFallback: _fallback,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.4,
    color: AppColors.white,
    height: 1,
  );

  static const TextStyle tagline = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w600,
    color: Color(0xFFF3C8F5),
    height: 1.25,
  );

  static const TextStyle screenTitle = TextStyle(
    fontFamily: displayFamily,
    fontFamilyFallback: _fallback,
    fontSize: 29,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.3,
    height: 1.12,
    color: AppColors.heading,
  );

  static const TextStyle screenSubtitle = TextStyle(
    fontSize: 13.5,
    fontWeight: FontWeight.w500,
    height: 1.4,
    color: AppColors.textSecondary,
  );

  static const TextStyle sectionTitle = TextStyle(
    fontFamily: displayFamily,
    fontFamilyFallback: _fallback,
    fontSize: 19,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.1,
    color: AppColors.textPrimary,
  );

  static const TextStyle button = TextStyle(
    fontFamily: displayFamily,
    fontFamilyFallback: _fallback,
    fontSize: 17.5,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.1,
    color: AppColors.white,
  );

  static const TextStyle body = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 1.45,
    color: AppColors.textPrimary,
  );

  static const TextStyle bodyBold = TextStyle(
    fontFamily: displayFamily,
    fontFamilyFallback: _fallback,
    fontSize: 15.5,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  static const TextStyle caption = TextStyle(
    fontSize: 12.5,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );

  static const TextStyle captionSmall = TextStyle(
    fontSize: 11.5,
    fontWeight: FontWeight.w600,
    color: AppColors.textSecondary,
  );

  static const TextStyle navLabel = TextStyle(
    fontFamily: displayFamily,
    fontFamilyFallback: _fallback,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.1,
  );
}
