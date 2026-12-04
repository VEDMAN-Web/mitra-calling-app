import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/config/startup_popups.dart';
import 'core/call/real_call_engine.dart';
import 'core/media/image_picker_service.dart';
import 'core/media/ringtone_service.dart';
import 'core/network/api_service.dart';
import 'core/network/chat_socket_service.dart';
import 'core/permissions/permission_service.dart';
import 'core/network/dio_client.dart';
import 'core/network/token_manager.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/call_limit_repository.dart';
import 'data/repositories/chat_repository.dart';
import 'data/repositories/free_call_repository.dart';
import 'data/repositories/diamond_repository.dart';
import 'data/repositories/discover_repository.dart';
import 'data/repositories/permission_repository.dart';
import 'data/repositories/profile_repository.dart';
import 'data/repositories/real_call_repository.dart';
import 'data/repositories/wallet_repository.dart';
import 'features/home/home_actions.dart';
import 'features/incoming_call/bloc/incoming_call_bloc.dart';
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
    this.ringtoneService,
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
  final RingtoneService? ringtoneService;

  /// Which popups Home opens with (tests can switch them off).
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
        RepositoryProvider<RingtoneService>(
          create: (_) => ringtoneService ?? RingtoneService(),
          dispose: (service) => service.dispose(),
        ),
        RepositoryProvider(create: (_) => IncomingCallSession()),
        RepositoryProvider(create: (_) => CallLimitRepository(prefs: prefs)),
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
          create: (_) => AgoraRealCallEngine(),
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
        ),
      ],
      child: BlocProvider(
        create: (ctx) => WalletBloc(repository: ctx.read<WalletRepository>()),
        child: MaterialApp(
          navigatorKey: appNavigatorKey,
          title: 'Crush Call: Real Video Calls',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          initialRoute: AppRoutes.splash,
          onGenerateRoute: AppRouter.onGenerateRoute,
        ),
      ),
    );
  }
}
