import 'package:flutter/material.dart';

import '../constants/app_colors.dart';

/// Purple gradient with the soft circular accents used on splash/login.
class GradientBackground extends StatelessWidget {
  const GradientBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: AppColors.splashGradient),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: -150,
            right: -120,
            child: _Circle(
              size: 380,
              color: Colors.white.withValues(alpha: 0.07),
            ),
          ),
          Positioned(
            bottom: -260,
            left: -80,
            right: -80,
            child: _Circle(
              size: 520,
              color: AppColors.pinkSoft.withValues(alpha: 0.85),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _Circle extends StatelessWidget {
  const _Circle({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}
