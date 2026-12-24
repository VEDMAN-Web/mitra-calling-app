import 'dart:ui';

import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../constants/app_dimensions.dart';

/// The app's frosted look. [card] is a plain, blur-free version for anything
/// that scrolls; [GlassBar] really blurs what is behind it and is meant for
/// one fixed bar per screen, so scrolling stays smooth on cheap phones.
class Glass {
  Glass._();

  static BoxDecoration card({double radius = AppDimensions.radiusLg}) =>
      BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFFFFF), Color(0xF2FFFFFF)],
        ),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: Colors.white, width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x142A0F4F),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      );

  /// Small see-through dark circle / pill over a photo or video.
  static BoxDecoration onPhoto({BoxShape shape = BoxShape.circle}) =>
      BoxDecoration(
        color: const Color(0x6B1E0A32),
        shape: shape,
        borderRadius: shape == BoxShape.circle
            ? null
            : BorderRadius.circular(AppDimensions.radiusPill),
        border: Border.all(color: const Color(0x47FFFFFF)),
      );
}

/// A fixed frosted bar: light over pages, [dark] over photos and videos.
class GlassBar extends StatelessWidget {
  const GlassBar({
    super.key,
    required this.child,
    this.dark = false,
    this.radius = 28,
    this.padding,
    this.blur = true,
  });

  final Widget child;
  final bool dark;
  final double radius;
  final EdgeInsetsGeometry? padding;

  /// Off over live camera video, where a blur would cost every frame.
  final bool blur;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? const [Color(0x52FFFFFF), Color(0x2EFFFFFF)]
              : const [Color(0xF0FFFFFF), Color(0xD9FFFFFF)],
        ),
        borderRadius: shape,
        border: Border.all(
          color: dark ? const Color(0x57FFFFFF) : Colors.white,
          width: 1.2,
        ),
      ),
      child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: [
          BoxShadow(
            color: dark ? const Color(0x33000000) : const Color(0x292A0F4F),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: blur
            ? BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: surface,
              )
            : surface,
      ),
    );
  }
}

/// Page background: off-white with two soft pastel lights. Never moves, so
/// it is painted once.
class SoftBackdrop extends StatelessWidget {
  const SoftBackdrop({
    super.key,
    required this.child,
    this.topLight = const Color(0xFFF9CDEE),
    this.sideLight = const Color(0xFFE2D3FF),
  });

  final Widget child;
  final Color topLight;
  final Color sideLight;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      RepaintBoundary(
        child: ColoredBox(
          color: AppColors.background,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(1.15, -1.1),
                radius: 0.95,
                colors: [topLight, topLight.withValues(alpha: 0)],
              ),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(-1.25, 0.15),
                  radius: 0.8,
                  colors: [sideLight, sideLight.withValues(alpha: 0)],
                ),
              ),
            ),
          ),
        ),
      ),
      child,
    ],
  );
}

