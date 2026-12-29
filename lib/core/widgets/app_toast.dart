import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../constants/app_dimensions.dart';
import '../constants/app_typography.dart';

/// Small themed pill toast. Only one is visible at a time; a new one
/// replaces the current one.
class AppToast {
  AppToast._();

  static OverlayEntry? _current;

  static void show(
    BuildContext context, {
    required String message,
    required IconData icon,
    Color iconColor = AppColors.pinkDeep,
    Color iconBackground = AppColors.pinkTint,
    double bottomInset = AppDimensions.bottomNavHeight,
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    _dismissCurrent();

    final bottomOffset =
        MediaQuery.paddingOf(context).bottom + bottomInset + AppDimensions.lg;

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _ToastView(
        message: message,
        icon: icon,
        iconColor: iconColor,
        iconBackground: iconBackground,
        bottomOffset: bottomOffset,
        onFinished: () {
          if (_current == entry) _dismissCurrent();
        },
      ),
    );
    _current = entry;
    overlay.insert(entry);
  }

  static void _dismissCurrent() {
    final entry = _current;
    _current = null;
    if (entry == null) return;
    if (entry.mounted) entry.remove();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (entry.mounted) entry.remove();
      entry.dispose();
    });
  }
}

class _ToastView extends StatefulWidget {
  const _ToastView({
    required this.message,
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.bottomOffset,
    required this.onFinished,
  });

  final String message;
  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final double bottomOffset;
  final VoidCallback onFinished;

  @override
  State<_ToastView> createState() => _ToastViewState();
}

class _ToastViewState extends State<_ToastView>
    with SingleTickerProviderStateMixin {
  static const _inMs = 350;
  static const _holdMs = 1700;
  static const _outMs = 300;

  late final AnimationController _controller =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: _inMs + _holdMs + _outMs),
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) widget.onFinished();
      });

  late final Animation<double> _appear = CurvedAnimation(
    parent: _controller,
    curve: const Interval(
      0,
      _inMs / (_inMs + _holdMs + _outMs),
      curve: Curves.easeOutBack,
    ),
  );

  late final Animation<double> _fadeOut = CurvedAnimation(
    parent: _controller,
    curve: const Interval(
      (_inMs + _holdMs) / (_inMs + _holdMs + _outMs),
      1,
      curve: Curves.easeIn,
    ),
  );

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: AppDimensions.pagePadding,
      right: AppDimensions.pagePadding,
      bottom: widget.bottomOffset,
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            final appear = _appear.value.clamp(0.0, 1.0);
            final visible = appear * (1 - _fadeOut.value);
            return Opacity(
              opacity: visible,
              child: Transform.translate(
                offset: Offset(0, (1 - _appear.value) * 24),
                child: Transform.scale(
                  scale: 0.9 + 0.1 * _appear.value,
                  child: child,
                ),
              ),
            );
          },
          child: Align(
            alignment: Alignment.bottomCenter,
            child: _ToastCard(
              message: widget.message,
              icon: widget.icon,
              iconColor: widget.iconColor,
              iconBackground: widget.iconBackground,
            ),
          ),
        ),
      ),
    );
  }
}

class _ToastCard extends StatelessWidget {
  const _ToastCard({
    required this.message,
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
  });

  final String message;
  final IconData icon;
  final Color iconColor;
  final Color iconBackground;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.fromLTRB(
          AppDimensions.sm,
          AppDimensions.sm,
          AppDimensions.lg,
          AppDimensions.sm,
        ),
        decoration: BoxDecoration(
          color: AppColors.navy,
          borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
          boxShadow: [
            BoxShadow(
              color: AppColors.purpleMid.withValues(alpha: 0.32),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: iconBackground,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 18, color: iconColor),
            ),
            const SizedBox(width: AppDimensions.md),
            Flexible(
              child: Text(
                message,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bodyBold.copyWith(
                  fontSize: 13,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
