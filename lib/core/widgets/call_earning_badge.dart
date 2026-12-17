import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../constants/app_dimensions.dart';
import '../constants/app_strings.dart';
import '../utils/formatters.dart';

/// Compact live earning pill shown during a video call once `call:earning_credited`
/// arrives.
class CallEarningBadge extends StatelessWidget {
  const CallEarningBadge({super.key, required this.earnedPaise});

  final int earnedPaise;

  @override
  Widget build(BuildContext context) {
    if (earnedPaise <= 0) return const SizedBox.shrink();
    return Container(
      key: const Key('live-call-earning'),
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 8)],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.currency_rupee_rounded,
            size: 13,
            color: AppColors.white,
          ),
          const SizedBox(width: 4),
          Text(
            AppStrings.callEarned(Formatters.inrPaise(earnedPaise)),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: AppColors.white,
            ),
          ),
        ],
      ),
    );
  }
}
