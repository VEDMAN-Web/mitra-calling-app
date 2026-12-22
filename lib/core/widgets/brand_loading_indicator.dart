import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../constants/app_colors.dart';

/// Smooth themed circular gradient loader matching the app's purple/pink
/// palette and gradients.
class BrandLoadingIndicator extends StatefulWidget {
  const BrandLoadingIndicator({super.key, this.size = 36});

  final double size;

  @override
  State<BrandLoadingIndicator> createState() => _BrandLoadingIndicatorState();
}

class _BrandLoadingIndicatorState extends State<BrandLoadingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stroke = (widget.size * 0.11).clamp(2.5, 4.5);
    final coreSize = widget.size * 0.34;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final t = _controller.value;
          final pulse = 0.8 + 0.2 * math.sin(t * 2 * math.pi);
          return Stack(
            alignment: Alignment.center,
            children: [
              Transform.rotate(
                angle: t * 2 * math.pi,
                child: CustomPaint(
                  size: Size.square(widget.size),
                  painter: _GradientArcPainter(strokeWidth: stroke),
                ),
              ),
              Transform.scale(
                scale: pulse,
                child: Container(
                  width: coreSize,
                  height: coreSize,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: AppColors.buttonGradient,
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.pink.withValues(alpha: 0.35),
                        blurRadius: widget.size * 0.22,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _GradientArcPainter extends CustomPainter {
  const _GradientArcPainter({required this.strokeWidth});

  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final insetRect = rect.deflate(strokeWidth / 2);

    final trackPaint = Paint()
      ..color = AppColors.avatarRing.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawArc(insetRect, 0, 2 * math.pi, false, trackPaint);

    final arcPaint = Paint()
      ..shader = const SweepGradient(
        colors: [
          Color(0x009B27C9),
          AppColors.purpleBright,
          AppColors.pink,
          AppColors.pinkDeep,
        ],
        stops: [0.0, 0.45, 0.8, 1.0],
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = strokeWidth;
    canvas.drawArc(insetRect, 0.2, 1.65 * math.pi, false, arcPaint);
  }

  @override
  bool shouldRepaint(_GradientArcPainter oldDelegate) =>
      oldDelegate.strokeWidth != strokeWidth;
}
