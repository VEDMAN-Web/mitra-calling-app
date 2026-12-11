import 'package:flutter/material.dart';

import '../analytics/analytics_service.dart';

/// Gives any tappable child a subtle press-down scale effect.
class PressableScale extends StatefulWidget {
  const PressableScale({
    super.key,
    required this.child,
    required this.onTap,
    this.scale = 0.97,
    this.analyticsName,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double scale;

  /// Fixed name (never user text) logged as a `button_click` on tap.
  final String? analyticsName;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;

  void _set(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap == null
          ? null
          : () {
              final name = widget.analyticsName;
              if (name != null) AnalyticsService.instance.logButtonClick(name);
              widget.onTap!();
            },
      child: AnimatedScale(
        scale: _pressed ? widget.scale : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}
