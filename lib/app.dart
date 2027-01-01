import 'core/analytics/analytics_route_observer.dart';
import 'core/payments/google_play_payments.dart';
import 'core/payments/payment_checkout.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/config/startup_popups.dart';
import 'core/call/real_call_engine.dart';
import 'core/localization/app_language.dart';
import 'core/media/image_picker_service.dart';
import 'core/network/api_service.dart';
import 'core/network/chat_socket_service.dart';
import 'core/permissions/permission_service.dart';
import 'core/network/dio_client.dart';
import 'core/network/token_manager.dart';
import 'core/router/app_router.dart';
import 'core/router/popup_route_observer.dart';
import 'core/theme/app_theme.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/chat_repository.dart';
import 'data/repositories/free_call_repository.dart';
import 'data/repositories/diamond_repository.dart';
import 'data/repositories/discover_repository.dart';
import 'data/repositories/locale_repository.dart';
import 'data/repositories/permission_repository.dart';
import 'data/repositories/profile_repository.dart';
import 'data/repositories/real_call_repository.dart';
import 'data/repositories/safety_repository.dart';
import 'data/repositories/wallet_repository.dart';
import 'features/home/home_actions.dart';
import 'features/locale/bloc/locale_bloc.dart';
import 'features/wallet/bloc/wallet_bloc.dart';

/// Lets the network layer send the user back to Login from anywhere.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

/// The saved token was rejected (401): it is already cleared, so go to Login
/// and drop every screen behind it. Does nothing if already on Login/Splash.
@visibleForTesting
void handleSessionExpired() {
  final navigator = appNavigatorKey.currentState;
  if (navigator == null) return;
  String? current;
  navigator.popUntil((route) {
    current = route.settings.name;
    return true;
  });
  if (current == AppRoutes.login || current == AppRoutes.splash) return;
  navigator.pushNamedAndRemoveUntil(AppRoutes.login, (_) => false);
}

class MitraApp extends StatelessWidget {
  const MitraApp({
    super.key,
    required this.prefs,
    this.apiService,
    this.permissionService,
    this.imagePickerService,
    this.paymentCheckout,
    this.callEngine,
    this.startupPopups = const StartupPopups(),
  });

  final SharedPreferences prefs;

  /// Optional override (used by tests).
  final ApiService? apiService;

  /// Optional override (used by tests).
  final PermissionService? permissionService;

  /// Optional override (used by tests).
  final ImagePickerService? imagePickerService;

  /// Optional override (used by tests).
  final PaymentCheckout? paymentCheckout;

  /// Optional override (used by tests).
  final RealCallEngine? callEngine;

  /// Which popups Home opens with (tests can switch them off).
  final StartupPopups startupPopups;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) =>
          LocaleBloc(repository: LocaleRepository(prefs: prefs)),
      child: _AppBody(
        prefs: prefs,
        apiService: apiService,
        permissionService: permissionService,
        imagePickerService: imagePickerService,
        callEngine: callEngine,
        paymentCheckout: paymentCheckout,
        startupPopups: startupPopups,
      ),
    );
  }
}

class _AppBody extends StatelessWidget {
  const _AppBody({
    required this.prefs,
    required this.apiService,
    required this.permissionService,
    required this.imagePickerService,
    required this.callEngine,
    required this.paymentCheckout,
    required this.startupPopups,
  });

  final SharedPreferences prefs;
  final ApiService? apiService;
  final PermissionService? permissionService;
  final ImagePickerService? imagePickerService;
  final RealCallEngine? callEngine;
  final PaymentCheckout? paymentCheckout;
  final StartupPopups startupPopups;

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider(create: (_) => TokenManager(prefs)),
        RepositoryProvider<ApiService>(
          create: (ctx) =>
              apiService ??
              ApiService(
                DioClient(
                  tokenManager: ctx.read<TokenManager>(),
                  onUnauthorized: handleSessionExpired,
                ),
              ),
        ),
        // The app's single chat socket (connected while Home is open).
        // Above every repository that listens to it.
        RepositoryProvider(
          create: (ctx) =>
              ChatSocketService(tokenManager: ctx.read<TokenManager>()),
          dispose: (socket) => socket.dispose(),
        ),
        RepositoryProvider(
          create: (ctx) => AuthRepository(
            apiService: ctx.read<ApiService>(),
            tokenManager: ctx.read<TokenManager>(),
          ),
        ),
        RepositoryProvider(
          create: (_) => PermissionRepository(
            service: permissionService ?? PermissionService(),
            prefs: prefs,
          ),
        ),
        RepositoryProvider(
          create: (ctx) => DiscoverRepository(
            apiService: ctx.read<ApiService>(),
            socket: ctx.read<ChatSocketService>(),
          ),
        ),
        RepositoryProvider(
          create: (_) => imagePickerService ?? ImagePickerService(),
        ),
        RepositoryProvider(create: (_) => FreeCallRepository(prefs: prefs)),
        RepositoryProvider.value(value: startupPopups),
        // Home's call flow and loaded chats, for screens opened on top of it.
        RepositoryProvider(create: (_) => HomeActions()),
        // Real (Agora) video calls: socket events + the media engine.
        RepositoryProvider(
          create: (ctx) => RealCallRepository(
            socket: ctx.read<ChatSocketService>(),
            tokenManager: ctx.read<TokenManager>(),
          ),
        ),
        RepositoryProvider<RealCallEngine>(
          create: (_) => callEngine ?? AgoraRealCallEngine(),
          dispose: (engine) => engine.dispose(),
        ),
        RepositoryProvider(
          create: (ctx) => ChatRepository(
            apiService: ctx.read<ApiService>(),
            socket: ctx.read<ChatSocketService>(),
          ),
        ),
        RepositoryProvider(
          create: (ctx) =>
              ProfileRepository(apiService: ctx.read<ApiService>()),
        ),
        RepositoryProvider(
          create: (ctx) => WalletRepository(apiService: ctx.read<ApiService>()),
        ),
        RepositoryProvider(
          create: (ctx) =>
              DiamondRepository(apiService: ctx.read<ApiService>()),
          dispose: (repo) => repo.dispose(),
        ),
        RepositoryProvider<PaymentCheckout>(
          create: (_) => paymentCheckout ?? RazorpayPaymentCheckout(),
        ),
        // Above every screen that sells diamonds; read as nullable there, so
        // a screen shown without it simply uses Razorpay.
        RepositoryProvider<PlayPayments>(
          create: (ctx) => GooglePlayPayments(
            userId: () => ctx.read<TokenManager>().userId,
            verify: ctx.read<DiamondRepository>().verifyGooglePlayPurchase,
          ),
        ),
        RepositoryProvider(
          create: (ctx) => SafetyRepository(apiService: ctx.read<ApiService>()),
          dispose: (repo) => repo.dispose(),
        ),
      ],
      child: BlocProvider(
        create: (ctx) => WalletBloc(repository: ctx.read<WalletRepository>()),
        child: BlocBuilder<LocaleBloc, LocaleState>(
          builder: (context, localeState) => MaterialApp(
            // A new key on language change remounts the whole app (routes,
            // screens, everything already on screen) so every string -
            // AppStrings is read fresh on every build - shows in the new
            // language at once, with no process restart.
            key: ValueKey(localeState.language),
            navigatorKey: appNavigatorKey,
            navigatorObservers: [
              AnalyticsRouteObserver(),
              PopupRouteObserver(),
              _UnfocusOnRouteChangeObserver(),
            ],
            title: 'Crush Call',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            locale: localeState.language.locale,
            supportedLocales: AppLanguage.values.map((l) => l.locale),
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            initialRoute: AppRoutes.splash,
            onGenerateRoute: AppRouter.onGenerateRoute,
          ),
        ),
      ),
    );
  }
}

/// Clears any active text field focus when routes change so `EditableText`
/// post-frame composing callbacks never run on a detached `RenderObject`.
class _UnfocusOnRouteChangeObserver extends NavigatorObserver {
  void _unfocus() => FocusManager.instance.primaryFocus?.unfocus();

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _unfocus();

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _unfocus();

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _unfocus();

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _unfocus();
}
