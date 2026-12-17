import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'core/analytics/analytics_route_observer.dart';
import 'core/config/app_dependencies.dart';
import 'core/config/splash_duration.dart';
import 'core/constants/app_colors.dart';
import 'core/constants/app_dimensions.dart';
import 'core/constants/app_strings.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/formatters.dart';
import 'core/widgets/state_views.dart';
import 'data/models/wallet_models.dart';
import 'features/call/bloc/call_bloc.dart';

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
  late final StreamSubscription<GiftReceivedEvent> _giftReceived;
  late final StreamSubscription<PartnerNotificationEvent> _notifications;
  OverlayEntry? _giftPopup;
  Timer? _giftPopupTimer;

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
    _giftReceived = widget.dependencies.wallet.giftReceivedEvents.listen(
      _showGiftPopup,
    );
    _notifications = widget.dependencies.wallet.notifications.listen(
      _showNotificationNotice,
    );
  }

  void _dismissGiftPopup() {
    _giftPopupTimer?.cancel();
    _giftPopupTimer = null;
    _giftPopup?.remove();
    _giftPopup = null;
  }

  void _showGiftPopup(GiftReceivedEvent gift) {
    final overlay = _navigatorKey.currentState?.overlay;
    if (overlay == null) return;
    _dismissGiftPopup();
    final entry = OverlayEntry(
      builder: (context) => SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Material(
              color: Colors.transparent,
              child: Container(
                key: const Key('gift-received-popup'),
                constraints: const BoxConstraints(maxWidth: 420),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  gradient: AppColors.giftBonusGradient,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.purpleDeep.withValues(alpha: 0.25),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Text(gift.emoji, style: const TextStyle(fontSize: 28)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppStrings.giftPopupTitle(
                              gift.emoji,
                              gift.giftName,
                            ),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: AppColors.white,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            [
                              if (gift.bonusInr > 0)
                                AppStrings.giftPopupBonus(
                                  Formatters.inr(gift.bonusInr),
                                ),
                              if (gift.from.isNotEmpty) 'from ${gift.from}',
                            ].join(' • '),
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white.withValues(alpha: 0.92),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: _dismissGiftPopup,
                      icon: const Icon(
                        Icons.close_rounded,
                        color: AppColors.white,
                        size: 18,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    _giftPopup = entry;
    overlay.insert(entry);
    _giftPopupTimer = Timer(const Duration(seconds: 4), _dismissGiftPopup);
  }

  void _showNotificationNotice(PartnerNotificationEvent event) {
    final target = _navigatorKey.currentContext;
    if (target == null || !target.mounted) return;
    switch (event.type) {
      case PartnerNotificationEvent.payoutAccountRejected:
        final reason = event.reason;
        final msg = reason != null && reason.isNotEmpty
            ? '${AppStrings.payoutRejectedNotice}: $reason'
            : (event.message ?? AppStrings.payoutRejectedNotice);
        AppSnackbar.error(target, msg);
      case PartnerNotificationEvent.withdrawalPaid:
        AppSnackbar.show(
          target,
          event.message ?? AppStrings.withdrawalPaidNotice,
        );
      case PartnerNotificationEvent.withdrawalRejected:
        final reason = event.reason;
        final msg = reason != null && reason.isNotEmpty
            ? '${AppStrings.withdrawalRejectedNotice} ($reason)'
            : (event.message ?? AppStrings.withdrawalRejectedNotice);
        AppSnackbar.error(target, msg);
    }
  }

  /// Back in the foreground: the OS may have dropped the chat socket.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) widget.dependencies.socket.resume();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _dismissGiftPopup();
    _unauthorized.cancel();
    _giftReceived.cancel();
    _notifications.cancel();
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
        RepositoryProvider.value(value: deps.callEngine),
        RepositoryProvider.value(value: deps.calls),
        RepositoryProvider.value(value: deps.callPermissions),
      ],
      // One CallBloc for the whole app: one call, one engine, one set of
      // call listeners, and the call screens opened only from here.
      child: BlocProvider(
        create: (_) => CallBloc(
          repository: deps.calls,
          engine: deps.callEngine,
          permissions: deps.callPermissions,
        ),
        child: CallScreensListener(
          navigatorKey: _navigatorKey,
          child: MaterialApp(
            navigatorKey: _navigatorKey,
            title: AppStrings.appTitle,
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            initialRoute: AppRoutes.splash,
            onGenerateRoute: AppRouter.onGenerateRoute,
            navigatorObservers: [AnalyticsRouteObserver()],
          ),
        ),
      ),
    );
  }
}

/// Opens and closes the call screens as the call moves through its phases,
/// and shows call notices (missed, ended, errors).
///
/// Only this widget pushes call routes, so a call can never open two
/// screens.
class CallScreensListener extends StatelessWidget {
  const CallScreensListener({
    super.key,
    required this.navigatorKey,
    required this.child,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  static bool _isCallRoute(Route<dynamic> route) =>
      route.settings.name == AppRoutes.incomingCall ||
      route.settings.name == AppRoutes.videoCall;

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: [
        BlocListener<CallBloc, CallState>(
          listenWhen: (p, c) => p.phase != c.phase,
          listener: (context, state) {
            final navigator = navigatorKey.currentState;
            if (navigator == null) return;
            switch (state.phase) {
              case CallPhase.ringing:
                navigator.pushNamed(AppRoutes.incomingCall);
              case CallPhase.connecting:
                navigator.pushReplacementNamed(AppRoutes.videoCall);
              case CallPhase.active:
                break;
              case CallPhase.idle:
                navigator.popUntil((route) => !_isCallRoute(route));
            }
          },
        ),
        BlocListener<CallBloc, CallState>(
          listenWhen: (p, c) => p.noticeId != c.noticeId && c.notice != null,
          listener: (context, state) {
            final target = navigatorKey.currentContext;
            if (target == null || !target.mounted) return;
            AppSnackbar.show(
              target,
              state.notice!,
              isError: state.noticeIsError,
            );
          },
        ),
      ],
      child: child,
    );
  }
}
