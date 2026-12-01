import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'core/config/app_dependencies.dart';
import 'core/config/splash_duration.dart';
import 'core/constants/app_strings.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/state_views.dart';

class MitraPartnerApp extends StatefulWidget {
  const MitraPartnerApp({
    super.key,
    required this.dependencies,
    this.splashDuration = const Duration(seconds: 2),
  });

  final AppDependencies dependencies;

  /// Minimum time the splash shows.
  final Duration splashDuration;

  @override
  State<MitraPartnerApp> createState() => _MitraPartnerAppState();
}

class _MitraPartnerAppState extends State<MitraPartnerApp>
    with WidgetsBindingObserver {
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final StreamSubscription<void> _unauthorized;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // A rejected token anywhere sends the partner back to login.
    _unauthorized = widget.dependencies.client.onUnauthorized.listen((_) {
      final navigator = _navigatorKey.currentState;
      if (navigator == null) return;
      navigator.pushNamedAndRemoveUntil(AppRoutes.login, (_) => false);
      final context = _navigatorKey.currentContext;
      if (context != null && context.mounted) {
        AppSnackbar.error(context, AppStrings.sessionExpired);
      }
    });
  }

  /// Back in the foreground: the OS may have dropped the chat socket.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) widget.dependencies.socket.resume();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _unauthorized.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final deps = widget.dependencies;
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: deps.auth),
        RepositoryProvider.value(value: deps.partners),
        RepositoryProvider.value(value: deps.chats),
        RepositoryProvider.value(value: deps.wallet),
        RepositoryProvider.value(value: deps.mediaPicker),
        RepositoryProvider.value(value: SplashDuration(widget.splashDuration)),
      ],
      child: MaterialApp(
        navigatorKey: _navigatorKey,
        title: AppStrings.appTitle,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        initialRoute: AppRoutes.splash,
        onGenerateRoute: AppRouter.onGenerateRoute,
      ),
    );
  }
}
