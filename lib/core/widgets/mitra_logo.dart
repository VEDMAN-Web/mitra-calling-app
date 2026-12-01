import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../constants/app_strings.dart';
import '../constants/app_typography.dart';

/// "mitra♡" wordmark (same construction as the user app's logo).
class MitraLogo extends StatelessWidget {
  const MitraLogo({
    super.key,
    this.fontSize = 56,
    this.heartColor = AppColors.pinkLight,
  });

  final double fontSize;
  final Color heartColor;

  @override
  Widget build(BuildContext context) {
    // Scales down rather than overflowing on very narrow screens.
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            AppStrings.appName,
            style: AppTypography.logo.copyWith(fontSize: fontSize),
          ),
          SizedBox(width: fontSize * 0.04),
          Padding(
            padding: EdgeInsets.only(bottom: fontSize * 0.02),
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

/// Pink "Partner" pill shown under / beside the logo.
class PartnerBadge extends StatelessWidget {
  const PartnerBadge({super.key, this.fontSize = 15});

  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: fontSize * 0.8,
        vertical: fontSize * 0.22,
      ),
      decoration: BoxDecoration(
        color: AppColors.badgePink,
        borderRadius: BorderRadius.circular(fontSize),
      ),
      child: Text(
        AppStrings.partner,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
          color: AppColors.white,
        ),
      ),
    );
  }
}
