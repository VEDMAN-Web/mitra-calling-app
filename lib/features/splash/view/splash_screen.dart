import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/router/app_router.dart';
import '../../../core/widgets/gradient_background.dart';
import '../../../core/widgets/mitra_logo.dart';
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
        child: Scaffold(
          body: GradientBackground(
            child: Center(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutBack,
                builder: (context, t, child) => Opacity(
                  opacity: t.clamp(0.0, 1.0),
                  child: Transform.scale(scale: 0.8 + 0.2 * t, child: child),
                ),
                child: const MitraLogo(fontSize: 56),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
