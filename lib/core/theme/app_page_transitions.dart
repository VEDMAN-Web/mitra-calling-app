import 'package:flutter/material.dart';

import '../router/app_router.dart';

/// Android page change: the new page slides in while the old one moves back
/// a little. The partner profile (its photo grows out of the card) and the
/// start screens fade instead. Only moves and fades, so it stays smooth on
/// cheap phones.
class AppPageTransitions extends PageTransitionsBuilder {
  const AppPageTransitions();

  static const _fading = {
    AppRoutes.splash,
    AppRoutes.login,
    AppRoutes.home,
    AppRoutes.profileDetails,
  };

  static final _slideIn = Tween(
    begin: const Offset(1, 0),
    end: Offset.zero,
  ).chain(CurveTween(curve: Curves.easeOutCubic));
  static final _moveBack = Tween(
    begin: Offset.zero,
    end: const Offset(-0.24, 0),
  ).chain(CurveTween(curve: Curves.easeOutCubic));

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (_fading.contains(route.settings.name)) {
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: child,
      );
    }
    return SlideTransition(
      position: _moveBack.animate(secondaryAnimation),
      child: SlideTransition(
        position: _slideIn.animate(animation),
        child: child,
      ),
    );
  }
}
