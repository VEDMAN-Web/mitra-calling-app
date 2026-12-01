import 'package:flutter/material.dart';

import 'app_colors.dart';

class AppTypography {
  AppTypography._();

  static const String fontFamily = 'Roboto';

  static const TextStyle logo = TextStyle(
    fontFamily: fontFamily,
    fontWeight: FontWeight.w900,
    letterSpacing: -2,
    color: AppColors.white,
    height: 1,
  );

  /// Centered bar title ("Welcome", "Chats", "My profile").
  static const TextStyle appBarTitle = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w900,
    letterSpacing: -0.3,
    color: AppColors.heading,
  );

  /// Big page headline ("Create your profile", "Verify your identity").
  static const TextStyle headline = TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.8,
    height: 1.15,
    color: AppColors.heading,
  );

  static const TextStyle subtitle = TextStyle(
    fontSize: 14.5,
    height: 1.45,
    color: AppColors.textSecondary,
  );

  static const TextStyle sectionTitle = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w900,
    color: AppColors.heading,
  );

  static const TextStyle button = TextStyle(
    fontSize: 16.5,
    fontWeight: FontWeight.w800,
    color: AppColors.white,
  );

  static const TextStyle fieldLabel = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w800,
    color: AppColors.heading,
  );

  static const TextStyle field = TextStyle(
    fontSize: 15,
    color: AppColors.textPrimary,
  );

  static const TextStyle body = TextStyle(
    fontSize: 14,
    color: AppColors.textPrimary,
  );

  static const TextStyle rowTitle = TextStyle(
    fontSize: 14.5,
    fontWeight: FontWeight.w700,
    color: AppColors.heading,
  );

  static const TextStyle caption = TextStyle(
    fontSize: 11,
    color: AppColors.textSecondary,
  );

  static const TextStyle captionSmall = TextStyle(
    fontSize: 10.5,
    color: AppColors.textSecondary,
  );

  static const TextStyle amount = TextStyle(
    fontSize: 26,
    fontWeight: FontWeight.w800,
    color: AppColors.white,
    height: 1.1,
  );

  static const TextStyle navLabel = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w700,
  );
}
