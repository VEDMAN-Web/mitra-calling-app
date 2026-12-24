import 'package:flutter/material.dart';

/// Whether small endless effects (soft pulses, drifting) may run.
///
/// Off by default and switched on in `main()`, so nothing loops in tests.
/// The system's "remove animations" setting always wins.
class LoopingMotion {
  LoopingMotion._();

  static bool enabled = false;

  static bool of(BuildContext context) =>
      enabled && !MediaQuery.disableAnimationsOf(context);
}

/// A soft ring that keeps growing out from behind [child] (e.g. the Accept
/// button). Paints only itself; [child] is never rebuilt.
class PulseHalo extends StatefulWidget {
  const PulseHalo({
    super.key,
    required this.child,
    required this.color,
    this.spread = 0.5,
    this.period = const Duration(milliseconds: 1800),
    this.always = false,
  });

  final Widget child;
  final Color color;

  /// How far the ring grows, as a share of the child's size.
  final double spread;
  final Duration period;

  /// Runs whatever [LoopingMotion] says. The ringing screen needs this: the
  /// frame it keeps asking for is what removes the screen (and stops the
  /// ringtone) when the app goes to the background.
  final bool always;

  @override
  State<PulseHalo> createState() => _PulseHaloState();
}

class _PulseHaloState extends State<PulseHalo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.period,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.always && !LoopingMotion.of(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _HaloPainter(_controller, widget.color, widget.spread),
    child: widget.child,
  );
}

class _HaloPainter extends CustomPainter {
  _HaloPainter(this.t, this.color, this.spread) : super(repaint: t);

  final Animation<double> t;
  final Color color;
  final double spread;

  @override
  void paint(Canvas canvas, Size size) {
    if (t.value == 0) return;
    final r = size.shortestSide / 2;
    canvas.drawCircle(
      size.center(Offset.zero),
      r * (1 + spread * t.value),
      Paint()..color = color.withValues(alpha: 0.5 * (1 - t.value)),
    );
  }

  @override
  bool shouldRepaint(_HaloPainter old) =>
      old.color != color || old.spread != spread;
}
