import 'package:flutter/material.dart';

import '../constants/app_dimensions.dart';
import '../constants/app_typography.dart';
import 'coin_icon.dart';

class CoinChip extends StatelessWidget {
  const CoinChip({super.key, required this.coins, this.onTap});

  final int coins;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppDimensions.md,
          vertical: 6,
        ),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
          border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CoinIcon(size: 16),
            const SizedBox(width: 6),
            Text(
              '$coins',
              style: AppTypography.bodyBold.copyWith(
                color: Colors.white,
                fontSize: 12,
              ),
            ),
            const SizedBox(width: 6),
            const Text(
              '+',
              style: TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
