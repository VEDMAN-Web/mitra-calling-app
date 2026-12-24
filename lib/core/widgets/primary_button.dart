import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../constants/app_dimensions.dart';
import '../constants/app_typography.dart';

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.trailingIcon,
    this.isLoading = false,
    this.borderRadius,
    this.labelStyle,
    this.height,
    this.gradient,
  });

  static const double _radius = 19;

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// Optional icon after the label (e.g. an arrow).
  final IconData? trailingIcon;

  /// Shows a spinner instead of the label and disables taps.
  final bool isLoading;

  /// Corner radius; defaults to the soft square shape.
  final double? borderRadius;

  /// Label style; defaults to [AppTypography.button].
  final TextStyle? labelStyle;

  /// Button height; defaults to [AppDimensions.buttonHeight].
  final double? height;

  /// Background gradient; defaults to [AppColors.buttonGradient].
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius ?? _radius);
    return Container(
      height: height ?? AppDimensions.buttonHeight,
      decoration: BoxDecoration(
        gradient: gradient ?? AppColors.buttonGradient,
        borderRadius: radius,
        border: Border.all(color: Colors.white.withValues(alpha: 0.5)),
        boxShadow: [
          BoxShadow(
            color: AppColors.pinkDeep.withValues(alpha: 0.34),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          onTap: isLoading ? null : onPressed,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(width: AppDimensions.md),
              if (isLoading)
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.6,
                    color: Colors.white,
                  ),
                )
              else ...[
                if (icon != null) ...[
                  Icon(icon, color: Colors.white, size: 20),
                  const SizedBox(width: AppDimensions.sm),
                ],
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: labelStyle ?? AppTypography.button,
                    ),
                  ),
                ),
                if (trailingIcon != null) ...[
                  const SizedBox(width: AppDimensions.sm),
                  Icon(trailingIcon, color: Colors.white, size: 20),
                ],
              ],
              const SizedBox(width: AppDimensions.md),
            ],
          ),
        ),
      ),
    );
  }
}
