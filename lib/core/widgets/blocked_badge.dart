import 'package:flutter/material.dart';

import '../constants/app_strings.dart';
import '../constants/app_typography.dart';

/// Compact "Blocked" badge shown wherever `isBlocked == true`.
class BlockedBadge extends StatelessWidget {
  const BlockedBadge({super.key, this.compact = false});

  final bool compact;

  static const Color _fg = Color(0xFFB3123B);
  static const Color _bg = Color(0xFFFFE9EE);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: _bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.block_rounded,
            size: compact ? 11 : 12,
            color: _fg,
          ),
          const SizedBox(width: 3),
          Text(
            AppStrings.blockedBadge,
            style: AppTypography.captionSmall.copyWith(
              color: _fg,
              fontSize: compact ? 10 : 11,
              fontWeight: FontWeight.w800,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}
