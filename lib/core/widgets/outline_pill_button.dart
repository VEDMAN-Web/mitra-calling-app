import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../constants/app_dimensions.dart';
import '../constants/app_typography.dart';

class OutlinePillButton extends StatelessWidget {
  const OutlinePillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.borderRadius,
  });

  /// Shared height of the login buttons.
  static const double height = 54;

  final String label;
  final VoidCallback? onPressed;

  /// Corner radius; defaults to the full pill shape.
  final double? borderRadius;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(
      borderRadius ?? AppDimensions.radiusPill,
    );
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: radius,
        border: Border.all(color: const Color(0xFFE5D5F1), width: 1.5),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          onTap: onPressed,
          child: Center(
            child: Text(
              label,
              style: AppTypography.button.copyWith(
                fontSize: 15,
                color: AppColors.heading,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
