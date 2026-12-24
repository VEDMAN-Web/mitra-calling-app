import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'core/analytics/analytics_route_observer.dart';
import 'core/analytics/analytics_service.dart';
import 'core/config/app_dependencies.dart';
import 'core/config/force_update_service.dart';
import 'core/facebook/facebook_events.dart';
import 'core/config/splash_duration.dart';
import 'core/constants/app_colors.dart';
import 'core/constants/app_dimensions.dart';
import 'core/constants/app_strings.dart';
import 'core/notifications/push_notification_service.dart';
import 'core/router/app_router.dart';
import 'core/services/sound_service.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/formatters.dart';
import 'core/widgets/force_update_dialog.dart';
import 'core/widgets/state_views.dart';
import 'data/models/wallet_models.dart';
import 'features/call/bloc/call_bloc.dart';

class MitraPartnerApp extends StatefulWidget {
  const MitraPartnerApp({
    super.key,
    required this.dependencies,
    this.splashDuration = const Duration(seconds: 2),
    this.forceUpdateCheck,
  });

  final AppDependencies dependencies;

  /// Minimum time the splash shows.
  final Duration splashDuration;

  /// Optional override (used by tests) for startup force-update checks.
  final Future<ForceUpdateRequirement?> Function()? forceUpdateCheck;

  @override
  State<MitraPartnerApp> createState() => _MitraPartnerAppState();
}

class _MitraPartnerAppState extends State<MitraPartnerApp>
    with WidgetsBindingObserver {
  final _navigatorKey = GlobalKey<NavigatorState>();
  final _callRouteObserver = CallRouteObserver();
  late final StreamSubscription<void> _unauthorized;
  late final StreamSubscription<GiftReceivedEvent> _giftReceived;
  late final StreamSubscription<PartnerNotificationEvent> _notifications;
  OverlayEntry? _giftPopup;
  Timer? _giftPopupTimer;
  ForceUpdateRequirement? _forceUpdate;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_checkForceUpdateOnce());
    // A rejected token anywhere sends the partner back to login.
    _unauthorized = widget.dependencies.client.onUnauthorized.listen((_) {
      PushNotificationService.instance.logout();
      widget.dependencies.chats.clearCache();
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

  Future<void> _checkForceUpdateOnce() async {
    final req = await (widget.forceUpdateCheck?.call() ??
        ForceUpdateService.checkOnce());
    if (!mounted || req == null) return;
    AnalyticsService.instance.logEvent('force_update_shown', {
      'installed_version': req.installedVersion,
      'min_version': req.minVersion,
    });
    FacebookEvents.instance.log('force_update_shown', {
      'installed_version': req.installedVersion,
      'min_version': req.minVersion,
    });
    setState(() => _forceUpdate = req);
  }

  void _dismissGiftPopup() {
    _giftPopupTimer?.cancel();
    _giftPopupTimer = null;
    _giftPopup?.remove();
    _giftPopup = null;
  }

  void _showGiftPopup(GiftReceivedEvent gift) {
    AnalyticsService.instance.logGiftReceived(
      giftId: gift.giftId,
      diamonds: gift.valueDiamonds,
      bonusInr: gift.bonusInr,
    );
    FacebookEvents.instance.giftReceived(
      giftId: gift.giftId,
      diamonds: gift.valueDiamonds,
      bonusInr: gift.bonusInr,
    );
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
                            AppStrings.giftSentTitle(
                              gift.from,
                              gift.emoji,
                              gift.giftName,
                            ),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: AppColors.white,
                            ),
                          ),
                          if (gift.bonusInr > 0) ...[
                            const SizedBox(height: 2),
                            Text(
                              AppStrings.giftBonusAmount(
                                Formatters.inr(gift.bonusInr),
                              ),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: Colors.white.withValues(alpha: 0.95),
                              ),
                            ),
                          ],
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
    if (event.type != PartnerNotificationEvent.giftReceived) {
      unawaited(widget.dependencies.sound.playNotificationTone());
    }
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
        RepositoryProvider<SoundService>.value(value: deps.sound),
      ],
      // One CallBloc for the whole app: one call, one engine, one set of
      // call listeners, and the call screens opened only from here.
      child: BlocProvider(
        create: (_) => CallBloc(
          repository: deps.calls,
          engine: deps.callEngine,
          permissions: deps.callPermissions,
          soundService: deps.sound,
        ),
        child: CallScreensListener(
          navigatorKey: _navigatorKey,
          routeObserver: _callRouteObserver,
          child: MaterialApp(
            navigatorKey: _navigatorKey,
            title: AppStrings.appTitle,
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            initialRoute: AppRoutes.splash,
            onGenerateRoute: AppRouter.onGenerateRoute,
            navigatorObservers: [AnalyticsRouteObserver(), _callRouteObserver],
            builder: (context, child) => ForceUpdateBarrier(
              requirement: _forceUpdate,
              onUpdatePressed: (req) async {
                AnalyticsService.instance.logEvent('force_update_clicked', {
                  'min_version': req.minVersion,
                });
                FacebookEvents.instance.log('force_update_clicked', {
                  'min_version': req.minVersion,
                });
                await ForceUpdateService.openStore(req.playStoreUrl);
              },
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tracks active navigator routes so ending a call pops both the call screen
/// and any dialogs/sheets opened on top of it.
class CallRouteObserver extends NavigatorObserver {
  final List<Route<dynamic>> _stack = [];

  static bool isCallRoute(Route<dynamic> route) =>
      route.settings.name == AppRoutes.incomingCall ||
      route.settings.name == AppRoutes.videoCall;

  bool get hasCallRoute => _stack.any(isCallRoute);

  /// The route directly underneath the lowest active call route, or `null`.
  Route<dynamic>? baseRouteBeforeCall() {
    final idx = _stack.indexWhere(isCallRoute);
    if (idx <= 0) return null;
    return _stack[idx - 1];
  }

  /// The current incoming-call route if present (used before replacing it).
  bool get hasDialogOverIncoming {
    final idx = _stack.indexWhere(
      (r) => r.settings.name == AppRoutes.incomingCall,
    );
    return idx != -1 && idx < _stack.length - 1;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _stack.add(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _stack.remove(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _stack.remove(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute != null) {
      final idx = _stack.indexOf(oldRoute);
      if (idx != -1) {
        if (newRoute != null) {
          _stack[idx] = newRoute;
        } else {
          _stack.removeAt(idx);
        }
        return;
      }
    }
    if (newRoute != null) _stack.add(newRoute);
  }
}

/// Opens and closes the call screens as the call moves through its phases,
/// shows call notices (missed, ended, errors), and ends any active/ringing
/// call when the app is backgrounded or killed.
///
/// Only this widget pushes call routes, so a call can never open two
/// screens.
class CallScreensListener extends StatefulWidget {
  const CallScreensListener({
    super.key,
    required this.navigatorKey,
    required this.child,
    this.routeObserver,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;
  final CallRouteObserver? routeObserver;

  @override
  State<CallScreensListener> createState() => _CallScreensListenerState();
}

class _CallScreensListenerState extends State<CallScreensListener>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.paused &&
        state != AppLifecycleState.detached) {
      return;
    }
    final bloc = context.read<CallBloc>();
    final callState = bloc.state;
    if (callState.isInCall) {
      bloc.add(const CallHangUpRequested());
    } else if (callState.phase == CallPhase.ringing &&
        !callState.isResponding) {
      bloc.add(const CallDeclineRequested());
    }
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: [
        BlocListener<CallBloc, CallState>(
          listenWhen: (p, c) => p.phase != c.phase,
          listener: (context, state) {
            final navigator = widget.navigatorKey.currentState;
            if (navigator == null) return;
            switch (state.phase) {
              case CallPhase.ringing:
                navigator.pushNamed(AppRoutes.incomingCall);
              case CallPhase.connecting:
                if (widget.routeObserver?.hasDialogOverIncoming ?? false) {
                  navigator.popUntil(
                    (r) =>
                        r.settings.name == AppRoutes.incomingCall || r.isFirst,
                  );
                }
                navigator.pushReplacementNamed(AppRoutes.videoCall);
              case CallPhase.active:
                break;
              case CallPhase.idle:
                final observer = widget.routeObserver;
                if (observer != null) {
                  if (!observer.hasCallRoute) break;
                  final base = observer.baseRouteBeforeCall();
                  navigator.popUntil(
                    (route) => route == base || route.isFirst,
                  );
                } else {
                  navigator.popUntil(
                    (route) => !CallRouteObserver.isCallRoute(route),
                  );
                }
            }
          },
        ),
        BlocListener<CallBloc, CallState>(
          listenWhen: (p, c) => p.noticeId != c.noticeId && c.notice != null,
          listener: (context, state) {
            final target = widget.navigatorKey.currentContext;
            if (target == null || !target.mounted) return;
            AppSnackbar.show(
              target,
              state.notice!,
              isError: state.noticeIsError,
            );
          },
        ),
      ],
      child: widget.child,
    );
  }
}
