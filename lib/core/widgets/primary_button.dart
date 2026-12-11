import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../constants/app_dimensions.dart';
import '../constants/app_typography.dart';
import 'pressable_scale.dart';

/// Pink gradient call-to-action ("Start registration →", "Continue →").
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.leading,
    this.showArrow = false,
    this.isLoading = false,
    this.height = AppDimensions.buttonHeight,
    this.borderRadius = AppDimensions.radiusMd,
    this.gradient = AppColors.buttonGradient,
    this.labelStyle,
  });

  final String label;
  final VoidCallback? onPressed;

  /// Optional widget before the label (e.g. the ⚡ on Quick Login).
  final Widget? leading;

  /// Adds the trailing "→".
  final bool showArrow;

  /// Shows a spinner instead of the label and ignores taps.
  final bool isLoading;
  final double height;
  final double borderRadius;
  final Gradient gradient;
  final TextStyle? labelStyle;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !isLoading;
    return PressableScale(
      onTap: enabled ? onPressed : null,
      analyticsName: label,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: onPressed == null ? 0.55 : 1,
        child: Container(
          height: height,
          decoration: BoxDecoration(
            gradient: gradient,
            borderRadius: BorderRadius.circular(borderRadius),
            boxShadow: [
              BoxShadow(
                color: AppColors.pinkDeep.withValues(alpha: 0.25),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: AppDimensions.lg),
          child: isLoading
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.6,
                    color: Colors.white,
                  ),
                )
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (leading != null) ...[
                        leading!,
                        const SizedBox(width: 6),
                      ],
                      Text(label, style: labelStyle ?? AppTypography.button),
                      if (showArrow) ...[
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.arrow_forward_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ],
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
