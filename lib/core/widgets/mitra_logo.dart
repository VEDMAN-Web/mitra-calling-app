import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../constants/app_strings.dart';
import '../constants/app_typography.dart';
import 'crush_mark.dart';

/// The logo and the app's name side by side.
class MitraLogo extends StatelessWidget {
  const MitraLogo({
    super.key,
    this.fontSize = 56,
    this.color = AppColors.white,
  });

  final double fontSize;

  /// Wordmark color (white by default; dark on the light headers).
  final Color color;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CrushMark(size: fontSize * 1.36, onDark: color == AppColors.white),
          SizedBox(width: fontSize * 0.3),
          Text(
            AppStrings.appName,
            style: AppTypography.logo.copyWith(
              fontSize: fontSize,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
