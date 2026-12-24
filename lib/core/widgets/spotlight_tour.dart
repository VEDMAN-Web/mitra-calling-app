import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../constants/app_strings.dart';

/// One highlighted target in a [SpotlightTourOverlay].
class SpotlightStep {
  const SpotlightStep({
    required this.targetKey,
    required this.title,
    required this.description,
    this.borderRadius = 18,
    this.padding = const EdgeInsets.all(6),
    this.scrollIntoView = false,
  });

  final GlobalKey targetKey;
  final String title;
  final String description;
  final double borderRadius;
  final EdgeInsets padding;

  /// When true, scrolls the target into view before measuring it.
  final bool scrollIntoView;
}

/// First-time coach-mark overlay: dims the screen, cuts out a softly glowing
/// spotlight around the current target, and shows a compact tooltip card with
/// Next / Back / Skip controls.
class SpotlightTourOverlay extends StatefulWidget {
  const SpotlightTourOverlay({
    super.key,
    required this.steps,
    required this.onFinish,
  });

  final List<SpotlightStep> steps;
  final VoidCallback onFinish;

  @override
  State<SpotlightTourOverlay> createState() => _SpotlightTourOverlayState();
}

class _SpotlightTourOverlayState extends State<SpotlightTourOverlay>
    with SingleTickerProviderStateMixin {
  final GlobalKey _overlayKey = GlobalKey();
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );
  late Animation<double> _progress = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );

  int _index = 0;
  Rect? _fromRect;
  Rect? _targetRect;
  double _fromRadius = 18;
  double _targetRadius = 18;
  bool _measuring = false;
  bool _finished = false;

  SpotlightStep get _step => widget.steps[_index];
  bool get _isLast => _index >= widget.steps.length - 1;

  @override
  void initState() {
    super.initState();
    _progress = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureCurrentStep());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _measureCurrentStep() async {
    if (!mounted || _finished || _measuring || widget.steps.isEmpty) return;
    _measuring = true;
    try {
      final step = _step;
      final targetCtx = step.targetKey.currentContext;
      if (targetCtx == null || !targetCtx.mounted) {
        _advanceOrFinish();
        return;
      }
      if (step.scrollIntoView) {
        await Scrollable.ensureVisible(
          targetCtx,
          alignment: 0.25,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
        if (!mounted || _finished) return;
      }
      final overlayBox =
          _overlayKey.currentContext?.findRenderObject() as RenderBox?;
      final targetBox =
          step.targetKey.currentContext?.findRenderObject() as RenderBox?;
      if (overlayBox == null ||
          !overlayBox.hasSize ||
          targetBox == null ||
          !targetBox.hasSize) {
        return;
      }
      final topLeft = targetBox.localToGlobal(
        Offset.zero,
        ancestor: overlayBox,
      );
      final raw = topLeft & targetBox.size;
      final padded = Rect.fromLTRB(
        raw.left - step.padding.left,
        raw.top - step.padding.top,
        raw.right + step.padding.right,
        raw.bottom + step.padding.bottom,
      );
      final bounds = Offset.zero & overlayBox.size;
      final clamped = Rect.fromLTRB(
        padded.left.clamp(4.0, bounds.width - 4.0),
        padded.top.clamp(4.0, bounds.height - 4.0),
        padded.right.clamp(4.0, bounds.width - 4.0),
        padded.bottom.clamp(4.0, bounds.height - 4.0),
      );
      setState(() {
        _fromRect = _currentAnimatedRect() ?? clamped;
        _targetRect = clamped;
        _fromRadius = _targetRadius;
        _targetRadius = step.borderRadius;
      });
      _controller.forward(from: 0);
    } finally {
      _measuring = false;
    }
  }

  Rect? _currentAnimatedRect() {
    if (_targetRect == null) return null;
    if (_fromRect == null) return _targetRect;
    return Rect.lerp(_fromRect, _targetRect, _progress.value);
  }

  void _goTo(int nextIndex) {
    if (_finished) return;
    if (nextIndex < 0 || nextIndex >= widget.steps.length) return;
    setState(() => _index = nextIndex);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureCurrentStep());
  }

  void _advanceOrFinish() {
    if (_isLast) {
      _finish();
    } else {
      _goTo(_index + 1);
    }
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    widget.onFinish();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.steps.isEmpty) return const SizedBox.shrink();
    final safePadding = MediaQuery.paddingOf(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _finish();
      },
      child: SizedBox.expand(
        key: _overlayKey,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            return AnimatedBuilder(
              animation: _progress,
              builder: (context, _) {
                final rect = _currentAnimatedRect();
                final radius =
                    _fromRadius +
                    (_targetRadius - _fromRadius) * _progress.value;
                return Stack(
                  key: const Key('spotlight-tour-overlay'),
                  children: [
                    // Absorbs background taps so the partner doesn't
                    // accidentally trigger buttons while reading tooltips.
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {},
                        child: CustomPaint(
                          painter: _SpotlightPainter(
                            spotlightRect: rect,
                            borderRadius: radius,
                            overlayColor: const Color(0xB8180A2B),
                          ),
                        ),
                      ),
                    ),
                    if (rect != null)
                      _buildTooltipCard(
                        size: size,
                        safePadding: safePadding,
                        targetRect: rect,
                      ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildTooltipCard({
    required Size size,
    required EdgeInsets safePadding,
    required Rect targetRect,
  }) {
    const horizontalMargin = 16.0;
    const arrowHeight = 9.0;
    const arrowWidth = 18.0;
    const gap = 10.0;

    final maxCardWidth = (size.width - horizontalMargin * 2).clamp(
      240.0,
      340.0,
    );
    final showBelow = targetRect.center.dy <= size.height * 0.52;

    // Horizontally center around the target, clamped within screen edges.
    final desiredLeft = targetRect.center.dx - maxCardWidth / 2;
    final cardLeft = desiredLeft.clamp(
      horizontalMargin,
      (size.width - horizontalMargin - maxCardWidth).clamp(
        horizontalMargin,
        double.infinity,
      ),
    );

    final arrowCenterX = targetRect.center.dx.clamp(
      cardLeft + 24.0,
      cardLeft + maxCardWidth - 24.0,
    );
    final arrowOffsetInCard = arrowCenterX - cardLeft - arrowWidth / 2;

    final cardContent = _TooltipCard(
      stepIndex: _index,
      totalSteps: widget.steps.length,
      title: _step.title,
      description: _step.description,
      isLast: _isLast,
      onSkip: _finish,
      onBack: _index > 0 ? () => _goTo(_index - 1) : null,
      onNext: _advanceOrFinish,
      arrowOffset: arrowOffsetInCard,
      arrowWidth: arrowWidth,
      arrowHeight: arrowHeight,
      arrowOnTop: showBelow,
    );

    if (showBelow) {
      final top = (targetRect.bottom + gap).clamp(
        safePadding.top + 8.0,
        size.height - safePadding.bottom - 140.0,
      );
      return Positioned(
        left: cardLeft,
        top: top,
        width: maxCardWidth,
        child: cardContent,
      );
    }

    final bottom = (size.height - targetRect.top + gap).clamp(
      safePadding.bottom + 8.0,
      size.height - safePadding.top - 140.0,
    );
    return Positioned(
      left: cardLeft,
      bottom: bottom,
      width: maxCardWidth,
      child: cardContent,
    );
  }
}

class _SpotlightPainter extends CustomPainter {
  const _SpotlightPainter({
    required this.spotlightRect,
    required this.borderRadius,
    required this.overlayColor,
  });

  final Rect? spotlightRect;
  final double borderRadius;
  final Color overlayColor;

  @override
  void paint(Canvas canvas, Size size) {
    final fullPath = Path()..addRect(Offset.zero & size);
    final rect = spotlightRect;
    if (rect == null) {
      canvas.drawPath(fullPath, Paint()..color = overlayColor);
      return;
    }
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(borderRadius));
    final cutout = Path()..addRRect(rrect);
    final dimPath = Path.combine(PathOperation.difference, fullPath, cutout);
    canvas.drawPath(dimPath, Paint()..color = overlayColor);

    // Soft glowing pink halo around the highlighted control.
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = AppColors.pink.withValues(alpha: 0.28)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = AppColors.white.withValues(alpha: 0.95),
    );
  }

  @override
  bool shouldRepaint(_SpotlightPainter old) =>
      old.spotlightRect != spotlightRect ||
      old.borderRadius != borderRadius ||
      old.overlayColor != overlayColor;
}

class _TooltipCard extends StatelessWidget {
  const _TooltipCard({
    required this.stepIndex,
    required this.totalSteps,
    required this.title,
    required this.description,
    required this.isLast,
    required this.onSkip,
    required this.onBack,
    required this.onNext,
    required this.arrowOffset,
    required this.arrowWidth,
    required this.arrowHeight,
    required this.arrowOnTop,
  });

  final int stepIndex;
  final int totalSteps;
  final String title;
  final String description;
  final bool isLast;
  final VoidCallback onSkip;
  final VoidCallback? onBack;
  final VoidCallback onNext;
  final double arrowOffset;
  final double arrowWidth;
  final double arrowHeight;
  final bool arrowOnTop;

  @override
  Widget build(BuildContext context) {
    final arrow = Padding(
      padding: EdgeInsets.only(left: arrowOffset),
      child: CustomPaint(
        size: Size(arrowWidth, arrowHeight),
        painter: _ArrowPainter(pointUp: arrowOnTop, color: AppColors.surface),
      ),
    );

    final card = Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: AppColors.purpleDeep.withValues(alpha: 0.30),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.iconTint,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${stepIndex + 1} / $totalSteps',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppColors.purpleMid,
                    ),
                  ),
                ),
                const Spacer(),
                if (!isLast)
                  GestureDetector(
                    key: const Key('tour-skip'),
                    onTap: onSkip,
                    behavior: HitTestBehavior.opaque,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      child: Text(
                        AppStrings.tourSkip,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.heading,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              description,
              style: const TextStyle(
                fontSize: 13,
                height: 1.4,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < totalSteps; i++) ...[
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        width: i == stepIndex ? 16 : 6,
                        height: 6,
                        decoration: BoxDecoration(
                          gradient: i == stepIndex
                              ? AppColors.buttonGradient
                              : null,
                          color: i == stepIndex ? null : AppColors.stepInactive,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      if (i != totalSteps - 1) const SizedBox(width: 4),
                    ],
                  ],
                ),
                const Spacer(),
                if (onBack != null) ...[
                  TextButton(
                    key: const Key('tour-back'),
                    onPressed: onBack,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      foregroundColor: AppColors.purpleMid,
                    ),
                    child: const Text(
                      AppStrings.tourBack,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: AppColors.buttonGradient,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      key: const Key('tour-next'),
                      onTap: onNext,
                      borderRadius: BorderRadius.circular(999),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: Text(
                          isLast ? AppStrings.tourDone : AppStrings.tourNext,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppColors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: arrowOnTop ? [arrow, card] : [card, arrow],
    );
  }
}

class _ArrowPainter extends CustomPainter {
  const _ArrowPainter({required this.pointUp, required this.color});

  final bool pointUp;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    if (pointUp) {
      path
        ..moveTo(0, size.height)
        ..lineTo(size.width / 2, 0)
        ..lineTo(size.width, size.height)
        ..close();
    } else {
      path
        ..moveTo(0, 0)
        ..lineTo(size.width / 2, size.height)
        ..lineTo(size.width, 0)
        ..close();
    }
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_ArrowPainter old) =>
      old.pointUp != pointUp || old.color != color;
}
