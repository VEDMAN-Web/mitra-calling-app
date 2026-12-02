import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';

/// A lock on a VIP card while VIP is locked: one circular frosted-glass
/// disc (the blur, tint and border all follow the circle) with the lock
/// centered in it. There is no rectangular layer: the card shows through
/// around the disc. It absorbs touches over the whole card, so the heart
/// and the call button under it cannot be tapped; the card's own tap (the
/// VIP dialog) still works, and Partner Details cannot be opened.
class VipLockedOverlay extends StatelessWidget {
  const VipLockedOverlay({super.key, this.verifying = false});

  /// The VIP status is being checked: the same disc with a spinner instead
  /// of the lock (never an unlocked card before the answer).
  final bool verifying;

  /// Width and height of the disc (equal, so it is a true circle).
  static const double diameter = 68;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: AbsorbPointer(
        child: Center(
          child: Container(
            width: diameter,
            height: diameter,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: AppColors.gold.withValues(alpha: 0.35),
                  blurRadius: 18,
                ),
              ],
            ),
            // The blur is clipped to the circle.
            child: ClipOval(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                child: Container(
                  key: const ValueKey('vip-locked-overlay'),
                  width: diameter,
                  height: diameter,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Colors.white.withValues(alpha: 0.42),
                        AppColors.goldLight.withValues(alpha: 0.26),
                        AppColors.vipDark.withValues(alpha: 0.34),
                      ],
                    ),
                    border: Border.all(
                      color: AppColors.goldLight.withValues(alpha: 0.9),
                      width: 1.5,
                    ),
                  ),
                  child: verifying
                      ? const SizedBox(
                          key: ValueKey('vip-verifying'),
                          width: 26,
                          height: 26,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(
                          Icons.lock_rounded,
                          key: ValueKey('vip-lock-icon'),
                          size: 30,
                          color: Colors.white,
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
