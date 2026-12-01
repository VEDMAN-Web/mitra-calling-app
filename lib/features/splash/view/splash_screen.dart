import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/config/splash_duration.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/widgets/mitra_logo.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../../data/repositories/partner_repository.dart';
import '../bloc/splash_bloc.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) => SplashBloc(
        displayDuration: ctx.read<SplashDuration>().value,
        authRepository: ctx.read<AuthRepository>(),
        partnerRepository: ctx.read<PartnerRepository>(),
      )..add(const SplashStarted()),
      child: BlocListener<SplashBloc, SplashState>(
        listenWhen: (_, s) => s.status == SplashStatus.completed,
        listener: (context, state) =>
            Navigator.of(context).pushReplacementNamed(state.nextRoute),
        child: const AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: Scaffold(body: _SplashBody()),
        ),
      ),
    );
  }
}

class _SplashBody extends StatelessWidget {
  const _SplashBody();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: AppColors.splashGradient),
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth;
          final h = c.maxHeight;
          return Stack(
            children: [
              // Soft bubbles.
              Positioned(
                left: w * 0.55,
                top: h * 0.09,
                child: _Bubble(size: w * 0.62, alpha: 0.08),
              ),
              Positioned(
                left: -w * 0.32,
                top: h * 0.28,
                child: _Bubble(size: w * 0.43, alpha: 0.05),
              ),
              // Bottom waves.
              Positioned(
                left: -w * 0.3,
                right: -w * 0.15,
                top: h * 0.8,
                height: h * 0.5,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFFC23FB0), Color(0xFFF07BD3)],
                    ),
                    borderRadius: BorderRadius.all(Radius.elliptical(600, 260)),
                  ),
                ),
              ),
              Positioned(
                left: w * 0.12,
                right: -w * 0.4,
                top: h * 0.832,
                height: h * 0.5,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color(0xFFB34AD6),
                    borderRadius: BorderRadius.all(Radius.elliptical(500, 240)),
                  ),
                ),
              ),
              SafeArea(
                child: SizedBox(
                  width: w,
                  child: Column(
                    children: [
                      const Spacer(flex: 52),
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: 1),
                        duration: const Duration(milliseconds: 900),
                        curve: Curves.easeOutBack,
                        builder: (context, t, child) => Opacity(
                          opacity: t.clamp(0.0, 1.0),
                          child: Transform.scale(
                            scale: 0.8 + 0.2 * t,
                            child: child,
                          ),
                        ),
                        child: const Column(
                          children: [
                            MitraLogo(fontSize: 62),
                            SizedBox(height: 22),
                            PartnerBadge(fontSize: 15),
                          ],
                        ),
                      ),
                      const Spacer(flex: 13),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 24),
                        child: Text(
                          AppStrings.splashTagline,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 18,
                            height: 1.55,
                            fontWeight: FontWeight.w700,
                            color: AppColors.white,
                          ),
                        ),
                      ),
                      const Spacer(flex: 35),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 0, 24, 18),
                        child: Text(
                          AppStrings.splashFooter,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Colors.white.withValues(alpha: 0.85),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.size, required this.alpha});

  final double size;
  final double alpha;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: Colors.white.withValues(alpha: alpha),
    ),
  );
}
