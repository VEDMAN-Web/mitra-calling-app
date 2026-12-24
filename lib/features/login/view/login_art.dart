import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_images.dart';
import '../../../core/widgets/looping_motion.dart';

/// Login artwork: a video-call button with soft rings and four round photos
/// around it. Drawn on a fixed 390 x 300 board; the caller scales it to fit.
class LoginArt extends StatelessWidget {
  const LoginArt({super.key});

  static const Size size = Size(390, 300);

  /// Left, top, photo size and whether the rim is gold (else pink).
  static const _photos = [
    (24.0, 14.0, 88.0, false),
    (284.0, 4.0, 76.0, true),
    (16.0, 192.0, 70.0, false),
    (282.0, 184.0, 88.0, true),
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox.fromSize(
      size: size,
      child: Stack(
        children: [
          Positioned.fill(
            child: Center(
              child: Container(
                width: 246,
                height: 246,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.pinkDeep.withValues(alpha: 0.06),
                  border: Border.all(
                    color: AppColors.pinkDeep.withValues(alpha: 0.16),
                  ),
                ),
                child: Container(
                  width: 182,
                  height: 182,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.pinkDeep.withValues(alpha: 0.12),
                    border: Border.all(
                      color: AppColors.pinkDeep.withValues(alpha: 0.28),
                    ),
                  ),
                  child: const _PopIn(
                    child: PulseHalo(
                      color: AppColors.pinkDeep,
                      spread: 0.7,
                      period: Duration(milliseconds: 2400),
                      child: _VideoButton(),
                    ),
                  ),
                ),
              ),
            ),
          ),
          for (final (i, (left, top, size, gold)) in _photos.indexed)
            Positioned(
              left: left,
              top: top,
              child: _PopIn(
                delay: Duration(milliseconds: 120 + i * 90),
                child: _Face(
                  asset: AppImages.loginFaces[i],
                  size: size,
                  gold: gold,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _VideoButton extends StatelessWidget {
  const _VideoButton();

  @override
  Widget build(BuildContext context) => Container(
    width: 124,
    height: 124,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: AppColors.buttonGradient,
      border: Border.all(color: Colors.white.withValues(alpha: 0.6), width: 2),
      boxShadow: const [
        BoxShadow(
          color: Color(0x73F0268A),
          blurRadius: 36,
          offset: Offset(0, 16),
        ),
      ],
    ),
    child: const Icon(Icons.videocam_rounded, size: 62, color: Colors.white),
  );
}

class _Face extends StatelessWidget {
  const _Face({required this.asset, required this.size, required this.gold});

  final String asset;
  final double size;
  final bool gold;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: gold ? AppColors.goldGradient : AppColors.buttonGradient,
      boxShadow: const [
        BoxShadow(
          color: Color(0x3D7B2AB0),
          blurRadius: 22,
          offset: Offset(0, 10),
        ),
      ],
    ),
    child: Container(
      padding: const EdgeInsets.all(2.5),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
      ),
      child: ClipOval(child: Image.asset(asset, fit: BoxFit.cover)),
    ),
  );
}

/// Scales in once, with a small bounce.
class _PopIn extends StatelessWidget {
  const _PopIn({required this.child, this.delay = Duration.zero});

  final Widget child;
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    const grow = Duration(milliseconds: 460);
    final total = delay + grow;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: total,
      curve: Interval(
        delay.inMilliseconds / total.inMilliseconds,
        1,
        curve: Curves.easeOutBack,
      ),
      child: child,
      builder: (_, t, child) => Transform.scale(scale: t, child: child),
    );
  }
}
