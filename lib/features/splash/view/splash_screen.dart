import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/crush_mark.dart';
import '../../../data/repositories/auth_repository.dart';
import '../bloc/splash_bloc.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) =>
          SplashBloc(authRepository: ctx.read<AuthRepository>())
            ..add(const SplashStarted()),
      child: BlocListener<SplashBloc, SplashState>(
        listenWhen: (_, s) => s.status == SplashStatus.completed,
        listener: (context, state) => Navigator.of(context)
            .pushReplacementNamed(
              state.isLoggedIn ? AppRoutes.home : AppRoutes.login,
            ),
        child: const PopScope(
          canPop: false,
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light,
            child: Scaffold(backgroundColor: _night, body: _SplashStage()),
          ),
        ),
      ),
    );
  }
}

/// Same as Android's own start screen, so the two join without a flash.
const Color _night = Color(0xFF2A0F4F);

/// The logo comes to life: the camera pops in, its lens slides out, the heart
/// appears and beats, sending out rings and little hearts, and the name rises
/// letter by letter. Plays once.
class _SplashStage extends StatefulWidget {
  const _SplashStage();

  @override
  State<_SplashStage> createState() => _SplashStageState();
}

class _SplashStageState extends State<_SplashStage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2800),
  )..forward();

  /// The part of the show between [from] and [to] (in ms), 0..1.
  double _t(int from, int to, [Curve curve = Curves.easeOutCubic]) =>
      curve.transform(((_c.value * 2800 - from) / (to - from)).clamp(0.0, 1.0));

  /// Two quick beats, like a heart.
  double get _beat {
    double pulse(int at) => math.sin(math.pi * _t(at, at + 260, Curves.linear));
    return 0.2 * pulse(1150) + 0.14 * pulse(1450) + 0.2 * pulse(2150);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        if (still) _c.value = 1;
        return Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(painter: _SkyPainter(_c.value)),
            Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CrushMark(
                        size: 150,
                        onDark: true,
                        body: _t(80, 640, Curves.easeOutBack),
                        lens: _t(480, 920, Curves.easeOutBack),
                        heart: _t(700, 1120, Curves.easeOutBack) + _beat,
                      ),
                      const SizedBox(height: 34),
                      _name(),
                      const SizedBox(height: 12),
                      Opacity(
                        opacity: _t(1700, 2200),
                        child: Text(
                          AppStrings.splashTagline,
                          textAlign: TextAlign.center,
                          style: AppTypography.body.copyWith(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.2,
                            color: const Color(0xFFF3C8F5),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _name() {
    const name = AppStrings.appName;
    return Semantics(
      label: name,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < name.length; i++)
            Builder(
              builder: (_) {
                final t = _t(850 + i * 60, 1350 + i * 60, Curves.easeOutBack);
                return Opacity(
                  opacity: t.clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset(0, 30 * (1 - t)),
                    child: Text(
                      name[i],
                      style: AppTypography.logo.copyWith(fontSize: 54),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

/// Purple night with two warm lights, rings from each heartbeat and small
/// hearts floating up.
class _SkyPainter extends CustomPainter {
  _SkyPainter(this.t);

  final double t;

  /// x (share of the width), start (share of the show), size, sway.
  static const _hearts = [
    (0.14, 0.34, 15.0, 9.0),
    (0.28, 0.52, 10.0, -7.0),
    (0.78, 0.40, 13.0, 8.0),
    (0.88, 0.58, 17.0, -9.0),
    (0.62, 0.64, 9.0, 6.0),
    (0.40, 0.70, 12.0, -8.0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_night, Color(0xFF4A1A7A), Color(0xFF7A1FA0)],
        ).createShader(rect),
    );
    void light(Offset at, double r, Color color) => canvas.drawCircle(
      at,
      r,
      Paint()
        ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: at, radius: r)),
    );
    final glow = Curves.easeOut.transform((t * 2).clamp(0.0, 1.0));
    light(
      Offset(size.width * 0.95, size.height * (0.14 + 0.04 * t)),
      size.width * 0.75,
      const Color(0xFFF0268A).withValues(alpha: 0.42 * glow),
    );
    light(
      Offset(size.width * 0.02, size.height * (0.86 - 0.05 * t)),
      size.width * 0.8,
      const Color(0xFF8B3DFF).withValues(alpha: 0.45 * glow),
    );

    final center = Offset(size.width / 2, size.height / 2 - 60);
    for (final at in const [0.41, 0.52, 0.77]) {
      final p = ((t - at) / 0.32).clamp(0.0, 1.0);
      if (p == 0 || p == 1) continue;
      canvas.drawCircle(
        center,
        70 + size.width * 0.42 * Curves.easeOut.transform(p),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4 * (1 - p)
          ..color = AppColors.pinkLight.withValues(alpha: 0.55 * (1 - p)),
      );
    }
    for (final (x, start, s, sway) in _hearts) {
      final p = ((t - start) / 0.42).clamp(0.0, 1.0);
      if (p == 0 || p == 1) continue;
      _smallHeart(
        canvas,
        Offset(
          size.width * x + sway * math.sin(p * math.pi * 2),
          size.height * (0.9 - 0.5 * p),
        ),
        s,
        AppColors.pinkLight.withValues(alpha: 0.7 * math.sin(p * math.pi)),
      );
    }
  }

  void _smallHeart(Canvas canvas, Offset c, double s, Color color) {
    final path = Path()
      ..moveTo(c.dx, c.dy + s * 0.9)
      ..cubicTo(
        c.dx - s * 1.6,
        c.dy - s * 0.2,
        c.dx - s * 0.8,
        c.dy - s * 1.2,
        c.dx,
        c.dy - s * 0.35,
      )
      ..cubicTo(
        c.dx + s * 0.8,
        c.dy - s * 1.2,
        c.dx + s * 1.6,
        c.dy - s * 0.2,
        c.dx,
        c.dy + s * 0.9,
      )
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SkyPainter old) => old.t != t;
}
