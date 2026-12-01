import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../constants/app_dimensions.dart';

/// White bordered tile for a single metric. With [emoji] it reads
/// icon / value / label (dashboard KPIs); without it, label / value
/// (gift reward stats).
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.value,
    required this.label,
    this.emoji,
  });

  final String value;
  final String label;
  final String? emoji;

  @override
  Widget build(BuildContext context) {
    final valueText = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        value,
        style: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: AppColors.heading,
        ),
      ),
    );
    final labelText = Text(
      label,
      textAlign: TextAlign.center,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
    );
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: AppDimensions.sm,
        vertical: emoji != null ? 14 : 11,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: emoji != null
            ? [
                Text(emoji!, style: const TextStyle(fontSize: 18, height: 1)),
                const SizedBox(height: 10),
                valueText,
                const SizedBox(height: 2),
                labelText,
              ]
            : [labelText, const SizedBox(height: 4), valueText],
      ),
    );
  }
}
