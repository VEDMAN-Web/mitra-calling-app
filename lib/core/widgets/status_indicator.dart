import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../constants/app_dimensions.dart';
import '../constants/app_strings.dart';
import '../constants/app_typography.dart';

Color statusColor(bool isOnline) =>
    isOnline ? AppColors.online : AppColors.offline;

/// Small round Online (green) / Offline (grey) indicator.
class StatusDot extends StatelessWidget {
  const StatusDot({super.key, required this.isOnline, this.size = 12});

  final bool isOnline;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: statusColor(isOnline),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: size * 0.16),
      ),
    );
  }
}

/// Pill with a status dot and "Online" / "Offline" label (for light
/// backgrounds).
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.isOnline, this.onDark = false});

  final bool isOnline;

  /// Use over a photo / dark background: translucent white pill, white text.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final color = statusColor(isOnline);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.md,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: onDark
            ? Colors.black.withValues(alpha: 0.35)
            : color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            isOnline ? AppStrings.online : AppStrings.offline,
            style: AppTypography.caption.copyWith(
              color: onDark
                  ? Colors.white
                  : (isOnline ? AppColors.onlineText : AppColors.textSecondary),
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
