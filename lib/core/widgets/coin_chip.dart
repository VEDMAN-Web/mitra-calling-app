import 'package:flutter/material.dart';

import '../../data/models/diamond_package_model.dart';
import '../constants/app_colors.dart';
import '../constants/app_dimensions.dart';
import '../constants/app_typography.dart';
import 'coin_icon.dart';
import 'looping_motion.dart';
import 'pressable_scale.dart';

/// Gold button with the diamond balance; tap to buy more. A light runs over
/// it every few seconds and the plus gives a little jump.
class CoinChip extends StatefulWidget {
  const CoinChip({
    super.key,
    required this.coins,
    this.onTap,
    this.compact = false,
  });

  final int coins;
  final VoidCallback? onTap;

  /// Smaller and without the plus, for a crowded bar on a small phone.
  final bool compact;

  @override
  State<CoinChip> createState() => _CoinChipState();
}

class _CoinChipState extends State<CoinChip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2800),
  );

  late final Animation<double> _jump = TweenSequence<double>([
    TweenSequenceItem(tween: ConstantTween(1), weight: 24),
    TweenSequenceItem(
      tween: Tween<double>(
        begin: 1,
        end: 1.22,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 8,
    ),
    TweenSequenceItem(
      tween: Tween<double>(
        begin: 1.22,
        end: 1,
      ).chain(CurveTween(curve: Curves.elasticOut)),
      weight: 30,
    ),
    TweenSequenceItem(tween: ConstantTween(1), weight: 38),
  ]).animate(_loop);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (LoopingMotion.of(context)) {
      _loop.repeat();
    } else {
      _loop.reset();
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final compact = widget.compact;
    final height = compact ? 42.0 : 50.0;
    return PressableScale(
      onTap: widget.onTap,
      child: RepaintBoundary(
        child: Container(
          height: height,
          padding: EdgeInsets.fromLTRB(11, 0, compact ? 12 : 6, 0),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
            border: Border.all(color: Colors.white, width: 2),
          ),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFFFF0AE), Color(0xFFFFD24A), Color(0xFFFFB92E)],
            ),
            borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
            boxShadow: const [
              BoxShadow(
                color: Color(0x73F59E0B),
                blurRadius: 18,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: CustomPaint(
            painter: _LightPainter(_loop),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CoinIcon(size: compact ? 20 : 26),
                SizedBox(width: compact ? 5 : 7),
                Text(
                  DiamondPackageModel.groupThousands('${widget.coins}'),
                  style: AppTypography.sectionTitle.copyWith(
                    color: AppColors.onGold,
                    fontSize: compact ? 16 : 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (!compact) ...[
                  const SizedBox(width: 9),
                  ScaleTransition(
                    scale: _jump,
                    child: Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        gradient: AppColors.buttonGradient,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.add_rounded,
                        size: 25,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The band of light, during the first part of every loop.
class _LightPainter extends CustomPainter {
  _LightPainter(this.t) : super(repaint: t);

  final Animation<double> t;

  static const double _share = 0.34;

  @override
  void paint(Canvas canvas, Size size) {
    if (t.value == 0 || t.value > _share) return;
    final box = Rect.fromLTRB(-11, 0, size.width + 6, size.height);
    canvas.clipRRect(RRect.fromRectAndRadius(box, const Radius.circular(100)));
    final width = size.height * 0.7;
    final x = box.left - width + (box.width + 2 * width) * (t.value / _share);
    final band = Rect.fromLTWH(x - width / 2, 0, width, size.height);
    canvas
      ..skew(-0.35, 0)
      ..translate(size.height * 0.17, 0)
      ..drawRect(
        band,
        Paint()
          ..shader = const LinearGradient(
            colors: [Color(0x00FFFFFF), Color(0xCCFFFFFF), Color(0x00FFFFFF)],
          ).createShader(band),
      );
  }

  @override
  bool shouldRepaint(_LightPainter old) => false;
}
