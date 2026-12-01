import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../constants/app_typography.dart';

class AppTheme {
  AppTheme._();

  static ThemeData get light => ThemeData(
    useMaterial3: true,
    fontFamily: AppTypography.fontFamily,
    scaffoldBackgroundColor: AppColors.background,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.purpleBright,
      primary: AppColors.pinkDeep,
      surface: AppColors.surface,
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: AppColors.pinkDeep,
    ),
    splashFactory: NoSplash.splashFactory,
  );
}
