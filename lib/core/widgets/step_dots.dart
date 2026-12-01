import 'package:flutter/material.dart';

import '../constants/app_colors.dart';

/// Registration progress: long pink pills for reached steps, small lavender
/// dots for the rest.
class StepDots extends StatelessWidget {
  const StepDots({super.key, required this.count, required this.active});

  final int count;

  /// How many leading steps are highlighted.
  final int active;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i < active ? 17 : 7,
            height: 7,
            decoration: BoxDecoration(
              color: i < active ? AppColors.badgePink : AppColors.stepInactive,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
      ],
    );
  }
}
