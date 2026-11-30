import 'package:flutter/material.dart';

import 'primary_button.dart';

/// A [PrimaryButton] whose pink gradient glides sideways forever.
///
/// The colour list starts and ends with the same colour and the gradient
/// repeats, so the loop has no visible seam. Only the gradient repaints
/// (inside a [RepaintBoundary]); the label is not rebuilt.
class AnimatedGradientButton extends StatefulWidget {
  const AnimatedGradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.height,
    this.borderRadius,
    this.labelStyle,
    this.isLoading = false,
    this.period = const Duration(milliseconds: 3200),
  });

  final String label;
  final VoidCallback? onPressed;
  final double? height;
  final double? borderRadius;
  final TextStyle? labelStyle;
  final bool isLoading;

  /// Time for the gradient to travel one full cycle.
  final Duration period;

  @override
  State<AnimatedGradientButton> createState() => _AnimatedGradientButtonState();
}

class _AnimatedGradientButtonState extends State<AnimatedGradientButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.period,
  );

  static const List<Color> _colors = [
    Color(0xFFFF63AD),
    Color(0xFFF0268A),
    Color(0xFFB83AD6),
    Color(0xFFF0268A),
    Color(0xFFFF63AD),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Respect the system "remove animations" setting.
    if (MediaQuery.disableAnimationsOf(context)) {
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
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => PrimaryButton(
          label: widget.label,
          onPressed: widget.onPressed,
          height: widget.height,
          borderRadius: widget.borderRadius,
          labelStyle: widget.labelStyle,
          isLoading: widget.isLoading,
          gradient: LinearGradient(
            colors: _colors,
            tileMode: TileMode.repeated,
            transform: _SlideTransform(_controller.value),
          ),
        ),
      ),
    );
  }
}

/// Slides a repeating gradient by [t] of its own width (t: 0 -> 1 is one
/// seamless loop).
class _SlideTransform extends GradientTransform {
  const _SlideTransform(this.t);

  final double t;

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * t, 0, 0);
}
