import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../constants/app_dimensions.dart';
import '../constants/app_typography.dart';
import 'coin_icon.dart';
import 'pressable_scale.dart';

/// Gold pill with the diamond balance; tap to buy more.
class CoinChip extends StatelessWidget {
  const CoinChip({
    super.key,
    required this.coins,
    this.onTap,
    this.compact = false,
  });

  final int coins;
  final VoidCallback? onTap;

  /// Without the plus, for a crowded bar on a small phone.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: Container(
        height: 42,
        padding: const EdgeInsets.fromLTRB(AppDimensions.md, 0, 10, 0),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFFF8E1), Color(0xFFFFE59A)],
          ),
          borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
          border: Border.all(color: const Color(0xFFF7D36B)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x38B7791F),
              blurRadius: 14,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CoinIcon(size: 19),
            const SizedBox(width: 7),
            Text(
              '$coins',
              style: AppTypography.bodyBold.copyWith(
                color: AppColors.onGold,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (!compact) ...[
              const SizedBox(width: 7),
              Container(
                width: 20,
                height: 20,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  gradient: AppColors.buttonGradient,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.add_rounded,
                  size: 15,
                  color: Colors.white,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
