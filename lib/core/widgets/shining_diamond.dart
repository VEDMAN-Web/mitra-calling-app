import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../constants/app_images.dart';
import 'looping_motion.dart';

/// The diamond artwork on a slowly turning burst of light, with sparkles.
class ShiningDiamond extends StatefulWidget {
  const ShiningDiamond({
    super.key,
    required this.size,
    this.rays = const Color(0xFFFFD24A),
  });

  /// Side of the diamond; the light around it is twice as wide.
  final double size;
  final Color rays;

  @override
  State<ShiningDiamond> createState() => _ShiningDiamondState();
}

class _ShiningDiamondState extends State<ShiningDiamond>
    with SingleTickerProviderStateMixin {
  late final AnimationController _turn = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
    value: 0.03,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    LoopingMotion.of(context) ? _turn.repeat() : _turn.stop();
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    return RepaintBoundary(
      child: CustomPaint(
        painter: _BurstPainter(_turn, widget.rays),
        foregroundPainter: _SparklePainter(_turn),
        child: SizedBox.square(
          dimension: size * 1.5,
          child: Center(
            child: Image.asset(
              AppImages.diamondIcon,
              width: size,
              height: size,
              fit: BoxFit.contain,
              cacheWidth: (size * MediaQuery.devicePixelRatioOf(context))
                  .round(),
            ),
          ),
        ),
      ),
    );
  }
}

class _BurstPainter extends CustomPainter {
  _BurstPainter(this.turn, this.color) : super(repaint: turn);

  final Animation<double> turn;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width * 0.66;
    final box = Rect.fromCircle(center: Offset.zero, radius: r);
    canvas.translate(size.width / 2, size.height / 2);
    canvas.drawCircle(
      Offset.zero,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [color.withValues(alpha: 0.55), color.withValues(alpha: 0)],
        ).createShader(box),
    );
    canvas.rotate(turn.value * 2 * math.pi);
    final ray = Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: 0.5),
          color.withValues(alpha: 0.22),
          color.withValues(alpha: 0),
        ],
        stops: const [0, 0.55, 1],
      ).createShader(box);
    final path = Path();
    const count = 12;
    for (var i = 0; i < count; i++) {
      final a = i * 2 * math.pi / count;
      path
        ..moveTo(0, 0)
        ..lineTo(r * math.cos(a - 0.11), r * math.sin(a - 0.11))
        ..lineTo(r * math.cos(a + 0.11), r * math.sin(a + 0.11))
        ..close();
    }
    canvas.drawPath(path, ray);
  }

  @override
  bool shouldRepaint(_BurstPainter old) => old.color != color;
}

/// Small four-pointed stars that twinkle one after the other.
class _SparklePainter extends CustomPainter {
  _SparklePainter(this.turn) : super(repaint: turn);

  final Animation<double> turn;

  static const _stars = [
    (Offset(0.17, 0.3), 0.075, 0.0),
    (Offset(0.85, 0.24), 0.095, 0.4),
    (Offset(0.8, 0.78), 0.065, 0.7),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    for (final (at, radius, phase) in _stars) {
      final light =
          0.5 + 0.5 * math.sin((turn.value * 7 + phase) * 2 * math.pi);
      final c = Offset(at.dx * size.width, at.dy * size.height);
      final r = size.width * radius * (0.55 + 0.45 * light);
      canvas.drawPath(
        Path()
          ..moveTo(c.dx, c.dy - r)
          ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
          ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
          ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
          ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
          ..close(),
        Paint()..color = Colors.white.withValues(alpha: 0.6 + 0.4 * light),
      );
    }
  }

  @override
  bool shouldRepaint(_SparklePainter old) => false;
}
