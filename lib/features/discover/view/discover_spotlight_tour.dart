import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_typography.dart';

/// One step in the first-time Discover spotlight onboarding tooltip tour.
class _SpotlightStep {
  const _SpotlightStep({
    required this.targetKey,
    required this.icon,
    required this.title,
    required this.description,
    this.padding = 8,
    this.isCircle = true,
  });

  final GlobalKey targetKey;
  final IconData icon;
  final String title;
  final String description;
  final double padding;
  final bool isCircle;
}

/// Manages the one-time, theme-matched spotlight onboarding tooltips on the
/// Discover screen right after login & startup popups complete.
///
/// Highlights the 3 key Discover controls:
/// 1. Diamond balance / recharge chip
/// 2. Instant Video Call button (first card)
/// 3. Favorite heart button (first card)
class DiscoverSpotlightTour {
  DiscoverSpotlightTour._();

  static const String prefsKey = 'discover_spotlight_tour_seen';

  static final GlobalKey diamondChipKey = GlobalKey(
    debugLabel: 'spotlight_diamond_chip',
  );
  static final GlobalKey firstCallButtonKey = GlobalKey(
    debugLabel: 'spotlight_first_call',
  );
  static final GlobalKey firstFavoriteButtonKey = GlobalKey(
    debugLabel: 'spotlight_first_favorite',
  );

  static OverlayEntry? _entry;

  /// The tour is on screen.
  static final ValueNotifier<bool> visible = ValueNotifier(false);
  static bool _startupReady = false;
  static bool _discoverReady = false;
  static bool _checkedPrefs = false;
  static bool _alreadySeen = false;

  static bool get isShowing => visible.value;

  /// Marks that Home's startup popups (force update, purchase dialog,
  /// permissions sheet) have finished, and starts the tour if Discover is
  /// already loaded.
  static Future<void> onStartupPopupsFinished(
    BuildContext context, {
    required bool Function() canShow,
  }) async {
    _startupReady = true;
    await _maybeShow(context, canShow: canShow);
  }

  /// Marks that Discover profiles finished loading, and starts the tour if
  /// startup popups have already finished.
  static Future<void> onDiscoverLoaded(
    BuildContext context, {
    required bool Function() canShow,
  }) async {
    _discoverReady = true;
    await _maybeShow(context, canShow: canShow);
  }

  static Future<void> _maybeShow(
    BuildContext context, {
    required bool Function() canShow,
  }) async {
    if (isShowing || !_startupReady || !_discoverReady) return;
    if (!_checkedPrefs) {
      _checkedPrefs = true;
      try {
        final prefs = await SharedPreferences.getInstance();
        _alreadySeen = prefs.getBool(prefsKey) ?? false;
      } catch (_) {
        _alreadySeen = true;
      }
    }
    if (_alreadySeen || !context.mounted || !canShow()) return;

    // Wait briefly so card FadeSlideIn animations settle before measuring rects.
    await Future<void>.delayed(const Duration(milliseconds: 450));
    if (!context.mounted || isShowing || _alreadySeen || !canShow()) return;

    final steps = <_SpotlightStep>[
      _SpotlightStep(
        targetKey: diamondChipKey,
        icon: Icons.diamond_rounded,
        title: 'Diamond Balance',
        description:
            'View your balance or tap here anytime to recharge diamonds for video calls and gifts.',
        padding: 6,
        isCircle: false,
      ),
      _SpotlightStep(
        targetKey: firstCallButtonKey,
        icon: Icons.videocam_rounded,
        title: 'Start Video Call',
        description:
            'Tap this button on any online partner card to start an instant video call.',
        padding: 8,
        isCircle: true,
      ),
      _SpotlightStep(
        targetKey: firstFavoriteButtonKey,
        icon: Icons.favorite_rounded,
        title: 'Save Favorites',
        description:
            'Tap the heart icon to save partners you like and find them easily later.',
        padding: 8,
        isCircle: true,
      ),
    ];

    // Keep only steps whose target widget is currently laid out on screen.
    final available = steps.where((s) => _rectFor(s.targetKey) != null).toList();
    if (available.isEmpty) return;

    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    visible.value = true;
    _alreadySeen = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(prefsKey, true);
    } catch (_) {}

    // A call started meanwhile and dismissed the tour.
    if (!isShowing) return;
    if (!context.mounted) {
      visible.value = false;
      return;
    }

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _SpotlightOverlay(
        steps: available,
        onFinish: () => dismiss(),
      ),
    );
    _entry = entry;
    overlay.insert(entry);
  }

  /// Dismisses the overlay if currently visible (e.g. call starts / dispose).
  static void dismiss() {
    final entry = _entry;
    _entry = null;
    visible.value = false;
    if (entry == null) return;
    if (entry.mounted) entry.remove();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (entry.mounted) entry.remove();
      entry.dispose();
    });
  }

  /// Resets in-memory flags (useful for logout or unit tests).
  @visibleForTesting
  static void resetForTesting() {
    dismiss();
    _startupReady = false;
    _discoverReady = false;
    _checkedPrefs = false;
    _alreadySeen = false;
  }

  static Rect? _rectFor(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx == null) return null;
    final box = ctx.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return null;
    final offset = box.localToGlobal(Offset.zero);
    final rect = offset & box.size;
    if (rect.width <= 0 || rect.height <= 0) return null;
    return rect;
  }
}

class _SpotlightOverlay extends StatefulWidget {
  const _SpotlightOverlay({
    required this.steps,
    required this.onFinish,
  });

  final List<_SpotlightStep> steps;
  final VoidCallback onFinish;

  @override
  State<_SpotlightOverlay> createState() => _SpotlightOverlayState();
}

class _SpotlightOverlayState extends State<_SpotlightOverlay>
    with SingleTickerProviderStateMixin {
  int _index = 0;

  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  )..forward();

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _next() {
    if (_index + 1 >= widget.steps.length) {
      widget.onFinish();
      return;
    }
    setState(() => _index++);
    _anim
      ..reset()
      ..forward();
  }

  @override
  Widget build(BuildContext context) {
    final step = widget.steps[_index];
    final targetRect = DiscoverSpotlightTour._rectFor(step.targetKey);
    if (targetRect == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _next());
      return const SizedBox.shrink();
    }

    final size = MediaQuery.sizeOf(context);
    final safe = MediaQuery.paddingOf(context);
    final padded = targetRect.inflate(step.padding);
    final spotlightRadius = step.isCircle
        ? padded.longestSide / 2
        : 22.0;

    final showBelow =
        padded.bottom + 210 < size.height - safe.bottom ||
        padded.top < size.height * 0.4;
    const horizontalMargin = 20.0;
    final cardWidth = (size.width - horizontalMargin * 2).clamp(240.0, 360.0);
    final targetCenterX = padded.center.dx.clamp(
      horizontalMargin + 26,
      size.width - horizontalMargin - 26,
    );
    final cardLeft = (size.width - cardWidth) / 2;
    final arrowOffset = (targetCenterX - cardLeft - 9).clamp(
      18.0,
      cardWidth - 36.0,
    );

    return Material(
      key: const ValueKey('discover-spotlight-overlay'),
      color: Colors.transparent,
      child: Stack(
        children: [
          // Dimmed barrier with crisp transparent cutout around the target.
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _next,
              child: CustomPaint(
                painter: _SpotlightHolePainter(
                  holeRect: padded,
                  radius: spotlightRadius,
                  isCircle: step.isCircle,
                  overlayColor: AppColors.purpleDeep.withValues(alpha: 0.72),
                  ringColor: AppColors.pinkLight,
                ),
              ),
            ),
          ),
          // Floating tooltip card with pointer arrow.
          Positioned(
            left: cardLeft,
            width: cardWidth,
            top: showBelow ? padded.bottom + 14 : null,
            bottom: showBelow ? null : (size.height - padded.top) + 14,
            child: AnimatedBuilder(
              animation: _anim,
              builder: (_, child) {
                final t = Curves.easeOutBack.transform(_anim.value);
                return Opacity(
                  opacity: _anim.value.clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset(0, (showBelow ? 10 : -10) * (1 - t)),
                    child: Transform.scale(
                      scale: 0.92 + 0.08 * t,
                      child: child,
                    ),
                  ),
                );
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showBelow)
                    Padding(
                      padding: EdgeInsets.only(left: arrowOffset),
                      child: const _ArrowTriangle(pointUp: true),
                    ),
                  _TooltipCard(
                    step: step,
                    index: _index,
                    total: widget.steps.length,
                    onSkip: widget.onFinish,
                    onNext: _next,
                  ),
                  if (!showBelow)
                    Padding(
                      padding: EdgeInsets.only(left: arrowOffset),
                      child: const _ArrowTriangle(pointUp: false),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TooltipCard extends StatelessWidget {
  const _TooltipCard({
    required this.step,
    required this.index,
    required this.total,
    required this.onSkip,
    required this.onNext,
  });

  final _SpotlightStep step;
  final int index;
  final int total;
  final VoidCallback onSkip;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final isLast = index + 1 >= total;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.surface,
            Color(0xFFFBF2FE),
          ],
        ),
        border: Border.all(
          color: AppColors.pinkSoft.withValues(alpha: 0.55),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.purpleDeep.withValues(alpha: 0.35),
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
                width: 34,
                height: 34,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppColors.buttonGradient,
                ),
                child: Icon(step.icon, size: 18, color: AppColors.white),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  step.title,
                  style: AppTypography.bodyBold.copyWith(
                    fontSize: 16,
                    color: AppColors.title,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                '${index + 1}/$total',
                style: AppTypography.caption.copyWith(
                  color: AppColors.purpleMid,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            step.description,
            textAlign: TextAlign.justify,
            style: AppTypography.body.copyWith(
              fontSize: 13.5,
              height: 1.42,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              // Step progress dots.
              Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(
                  total,
                  (i) => AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    margin: const EdgeInsets.only(right: 5),
                    width: i == index ? 16 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(3),
                      color: i == index ? AppColors.pinkDeep : AppColors.border,
                    ),
                  ),
                ),
              ),
              const Spacer(),
              TextButton(
                key: const ValueKey('spotlight-skip-button'),
                onPressed: onSkip,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.textSecondary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  'Skip',
                  style: AppTypography.caption.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 36,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: AppColors.buttonGradient,
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.pinkDeep.withValues(alpha: 0.30),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: ElevatedButton(
                    key: const ValueKey('spotlight-next-button'),
                    onPressed: onNext,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    child: Text(
                      isLast ? 'Got it' : 'Next',
                      style: AppTypography.button.copyWith(
                        fontSize: 13,
                        color: AppColors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ArrowTriangle extends StatelessWidget {
  const _ArrowTriangle({required this.pointUp});

  final bool pointUp;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(18, 9),
      painter: _ArrowPainter(pointUp: pointUp, color: AppColors.surface),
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
  bool shouldRepaint(covariant _ArrowPainter oldDelegate) =>
      oldDelegate.pointUp != pointUp || oldDelegate.color != color;
}

class _SpotlightHolePainter extends CustomPainter {
  const _SpotlightHolePainter({
    required this.holeRect,
    required this.radius,
    required this.isCircle,
    required this.overlayColor,
    required this.ringColor,
  });

  final Rect holeRect;
  final double radius;
  final bool isCircle;
  final Color overlayColor;
  final Color ringColor;

  @override
  void paint(Canvas canvas, Size size) {
    final bgPath = Path()..addRect(Offset.zero & size);
    final holePath = Path();
    if (isCircle) {
      final d = holeRect.longestSide;
      final circleRect = Rect.fromCenter(
        center: holeRect.center,
        width: d,
        height: d,
      );
      holePath.addOval(circleRect);
    } else {
      holePath.addRRect(
        RRect.fromRectAndRadius(holeRect, Radius.circular(radius)),
      );
    }

    final cutout = Path.combine(PathOperation.difference, bgPath, holePath);
    canvas.drawPath(cutout, Paint()..color = overlayColor);

    // Subtle glowing highlight ring around the spotlighted button.
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..color = ringColor;
    final glowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..color = ringColor.withValues(alpha: 0.30)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);

    if (isCircle) {
      final d = holeRect.longestSide;
      final circleRect = Rect.fromCenter(
        center: holeRect.center,
        width: d,
        height: d,
      );
      canvas.drawOval(circleRect, glowPaint);
      canvas.drawOval(circleRect, ringPaint);
    } else {
      final rrect = RRect.fromRectAndRadius(holeRect, Radius.circular(radius));
      canvas.drawRRect(rrect, glowPaint);
      canvas.drawRRect(rrect, ringPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _SpotlightHolePainter oldDelegate) =>
      oldDelegate.holeRect != holeRect ||
      oldDelegate.radius != radius ||
      oldDelegate.isCircle != isCircle ||
      oldDelegate.overlayColor != overlayColor;
}
