import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../constants/app_strings.dart';
import '../constants/app_typography.dart';

class MitraLogo extends StatelessWidget {
  const MitraLogo({
    super.key,
    this.fontSize = 56,
    this.heartColor = AppColors.pinkLight,
    this.name = AppStrings.appName,
    this.color = AppColors.white,
  });

  final double fontSize;
  final Color heartColor;

  /// Wordmark text (the app name by default).
  final String name;

  /// Wordmark color (white by default; dark on the light headers).
  final Color color;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            name,
            style: AppTypography.logo.copyWith(
              fontSize: fontSize,
              color: color,
            ),
          ),
          SizedBox(width: fontSize * 0.06),
          Padding(
            padding: EdgeInsets.only(bottom: fontSize * 0.08),
            child: Icon(
              Icons.favorite_border_rounded,
              size: fontSize * 0.95,
              color: heartColor,
            ),
          ),
        ],
      ),
    );
  }
}
