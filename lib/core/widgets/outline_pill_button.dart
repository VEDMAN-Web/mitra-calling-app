import 'package:flutter/material.dart';

import '../constants/app_dimensions.dart';
import '../constants/app_typography.dart';
import 'pressable_scale.dart';

/// Translucent white-outlined button for dark/purple backgrounds
/// ("Continue with Google", "View submitted profile").
class OutlinePillButton extends StatelessWidget {
  const OutlinePillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.height = AppDimensions.buttonHeight,
    this.borderRadius = AppDimensions.radiusMd,
    this.fillAlpha = 0.12,
  });

  final String label;
  final VoidCallback? onPressed;
  final double height;
  final double borderRadius;
  final double fillAlpha;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onPressed,
      analyticsName: label,
      child: Container(
        height: height,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: fillAlpha),
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(color: Colors.white.withValues(alpha: 0.7)),
        ),
        child: Text(label, style: AppTypography.button),
      ),
    );
  }
}

/// White-filled, pink-outlined button ("Later").
class OutlineAccentButton extends StatelessWidget {
  const OutlineAccentButton({
    super.key,
    required this.label,
    required this.onPressed,
    required this.color,
    this.height = 40,
  });

  final String label;
  final VoidCallback? onPressed;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onPressed,
      analyticsName: label,
      child: Container(
        height: height,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
          border: Border.all(color: color, width: 1.4),
        ),
        child: Text(
          label,
          style: AppTypography.button.copyWith(fontSize: 14, color: color),
        ),
      ),
    );
  }
}
