import 'package:flutter/material.dart';

/// The Crush Call logo: a video camera with a heart in it.
///
/// [body], [lens] and [heart] go from 0 to 1 and let the splash screen
/// bring the logo in piece by piece; elsewhere it is simply drawn whole.
class CrushMark extends StatelessWidget {
  const CrushMark({
    super.key,
    required this.size,
    this.body = 1,
    this.lens = 1,
    this.heart = 1,
    this.onDark = false,
  });

  /// Its width; the height is [ratio] times that.
  final double size;
  final double body;
  final double lens;
  final double heart;

  /// White camera, for purple backgrounds.
  final bool onDark;

  /// The artwork is drawn in a box 104 wide and 74 high.
  static const double ratio = 74 / 104;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(size, size * ratio),
    painter: _MarkPainter(body, lens, heart, onDark),
  );
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.body, this.lens, this.heart, this.onDark);

  final double body;
  final double lens;
  final double heart;
  final bool onDark;

  static final RRect _body = RRect.fromRectAndRadius(
    const Rect.fromLTWH(0, 0, 76, 74),
    const Radius.circular(25),
  );

  static final Path _lens = Path()
    ..moveTo(81, 32.5)
    ..cubicTo(81, 29.6, 82.2, 27, 84.5, 25.2)
    ..lineTo(95.5, 16.4)
    ..cubicTo(99, 13.7, 104, 16.1, 104, 20.6)
    ..lineTo(104, 53.4)
    ..cubicTo(104, 57.9, 99, 60.3, 95.5, 57.6)
    ..lineTo(84.5, 48.8)
    ..cubicTo(82.2, 47, 81, 44.4, 81, 41.5)
    ..close();

  static final Path _heart = Path()
    ..moveTo(38, 58)
    ..cubicTo(36, 58, 15.5, 45, 15.5, 31)
    ..cubicTo(15.5, 23.6, 21, 18.4, 27.4, 18.4)
    ..cubicTo(32, 18.4, 35.8, 20.8, 38, 24.8)
    ..cubicTo(40.2, 20.8, 44, 18.4, 48.6, 18.4)
    ..cubicTo(55, 18.4, 60.5, 23.6, 60.5, 31)
    ..cubicTo(60.5, 45, 40, 58, 38, 58)
    ..close();

  static const _pink = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFF7DBB), Color(0xFFF0268A), Color(0xFFA21CC9)],
    stops: [0, 0.5, 1],
  );

  static const _white = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFFFFF), Color(0xFFFFE3F2)],
  );

  void _scaled(Canvas canvas, double by, VoidCallback draw) {
    canvas
      ..save()
      ..translate(38, 37)
      ..scale(by)
      ..translate(-38, -37);
    draw();
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 104);
    if (lens > 0) {
      final fade = lens.clamp(0.0, 1.0);
      canvas
        ..save()
        // Slides out from behind the camera.
        ..translate(-30 * (1 - lens), 0)
        ..drawPath(
          _lens,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                const Color(0xFFFFE08A).withValues(alpha: fade),
                const Color(0xFFF7A90B).withValues(alpha: fade),
              ],
            ).createShader(_lens.getBounds()),
        )
        ..restore();
    }
    if (body <= 0) return;
    _scaled(
      canvas,
      body,
      () => canvas.drawRRect(
        _body,
        Paint()
          ..shader = (onDark ? _white : _pink).createShader(_body.outerRect),
      ),
    );
    if (heart <= 0) return;
    _scaled(
      canvas,
      heart,
      () => canvas.drawPath(
        _heart,
        Paint()
          ..shader = (onDark ? _pink : _white).createShader(_heart.getBounds()),
      ),
    );
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.body != body ||
      old.lens != lens ||
      old.heart != heart ||
      old.onDark != onDark;
}
