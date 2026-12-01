import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'core/config/splash_duration.dart';
import 'core/constants/app_strings.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'data/repositories/chat_repository.dart';
import 'data/repositories/partner_repository.dart';

class MitraPartnerApp extends StatelessWidget {
  const MitraPartnerApp({
    super.key,
    this.partnerRepository,
    this.chatRepository,
    this.splashDuration = const Duration(seconds: 2),
  });

  /// Optional overrides (used by tests).
  final PartnerRepository? partnerRepository;
  final ChatRepository? chatRepository;

  /// How long the splash shows before Login.
  final Duration splashDuration;

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider(
          create: (_) => partnerRepository ?? PartnerRepository(),
        ),
        RepositoryProvider(create: (_) => chatRepository ?? ChatRepository()),
        RepositoryProvider.value(value: SplashDuration(splashDuration)),
      ],
      child: MaterialApp(
        title: AppStrings.appTitle,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        initialRoute: AppRoutes.splash,
        onGenerateRoute: AppRouter.onGenerateRoute,
      ),
    );
  }
}
