import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app.dart';
import '../../../core/analytics/analytics_service.dart';
import '../../../core/call/real_call_engine.dart';
import '../../../core/config/startup_popups.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/network/chat_socket_service.dart';
import '../../../core/network/token_manager.dart';
import '../../../core/notifications/message_notification_service.dart';
import '../../../core/permissions/permission_service.dart';
import '../../../core/widgets/app_bottom_nav.dart';
import '../../../data/models/profile_model.dart';
import '../../../data/repositories/chat_repository.dart';
import '../../../data/repositories/diamond_repository.dart';
import '../../../data/repositories/discover_repository.dart';
import '../../../data/repositories/free_call_repository.dart';
import '../../../data/repositories/permission_repository.dart';
import '../../../data/repositories/profile_repository.dart';
import '../../../data/repositories/real_call_repository.dart';
import '../../chat_details/open_partner_chat.dart';
import '../../chats/bloc/chats_bloc.dart';
import '../../chats/view/chats_screen.dart';
import '../../discover/bloc/discover_bloc.dart';
import '../../discover/bloc/discover_video_call_bloc.dart';
import '../../discover/view/discover_screen.dart';
import '../../discover/view/partner_busy_dialog.dart';
import '../../discover/view/partner_offline_dialog.dart';
import '../../message_notification/bloc/message_notification_bloc.dart';
import '../../message_notification/view/message_notification_banner.dart';
import '../../partner_safety/view/partner_safety_sheet.dart';
import '../../reels/bloc/reels_bloc.dart';
import '../../reels/view/reels_screen.dart';
import '../../video_call/view/call_limit_dialog.dart';
import '../../video_call/view/diamonds_ran_out_dialog.dart';
import '../../video_call/view/video_call_screen.dart';
import '../../permissions/view/permissions_sheet.dart';
import '../../profile/bloc/profile_bloc.dart';
import '../../profile/view/profile_screen.dart';
import '../../real_call/bloc/real_call_bloc.dart';
import '../../real_call/view/real_call_screen.dart';
import '../../recorded_call/recorded_call_scheduler.dart';
import '../../recorded_call/view/incoming_recorded_call_screen.dart';
import '../../../core/payments/payment_checkout.dart';
import '../../wallet/bloc/diamond_bloc.dart';
import '../../wallet/view/wallet_screen.dart';
import '../bloc/home_bloc.dart';
import '../home_actions.dart';
import 'exit_app_dialog.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => HomeBloc()),
        BlocProvider(
          create: (ctx) => DiscoverBloc(
            repository: ctx.read<DiscoverRepository>(),
            statusChanges: ctx.read<DiscoverRepository>().partnerStatusChanges,
            reconnected: ctx.read<DiscoverRepository>().reconnected,
          )..add(const DiscoverLoaded()),
        ),
        // Reels tab: loaded the first time the tab is opened.
        BlocProvider(
          create: (ctx) =>
              ReelsBloc(repository: ctx.read<DiscoverRepository>()),
        ),
        BlocProvider(
          create: (ctx) =>
              ChatsBloc(repository: ctx.read<ChatRepository>())
                ..add(const ChatsLoaded()),
        ),
        // Video calls from a Discover card's video icon.
        BlocProvider(
          create: (ctx) => DiscoverVideoCallBloc(
            repository: ctx.read<DiscoverRepository>(),
            freeCall: ctx.read<FreeCallRepository>(),
          ),
        ),
        // Real (Agora) video calls with partners who are real and free.
        BlocProvider(
          create: (ctx) {
            final discoverCalls = ctx.read<DiscoverVideoCallBloc>();
            return RealCallBloc(
              repository: ctx.read<RealCallRepository>(),
              engine: ctx.read<RealCallEngine>(),
              permissions: PermissionService(),
              // A video call is on or being fetched: decline incoming calls.
              isOtherCallActive: () =>
                  discoverCalls.state.videoCall != null ||
                  discoverCalls.state.checkingProfile != null,
            );
          },
        ),
        // Diamond balance and packs of the Coins tab, shared with the
        // Discover header chip. (Moved up from WalletScreen unchanged; Home
        // is only built after login, so the token is already stored.)
        BlocProvider(
          create: (ctx) =>
              DiamondBloc(
                  repository: ctx.read<DiamondRepository>(),
                  checkout: ctx.read<PaymentCheckout>(),
                )
                ..add(const DiamondBalanceRequested())
                ..add(const DiamondPackagesRequested()),
        ),
        BlocProvider(
          create: (ctx) =>
              ProfileBloc(repository: ctx.read<ProfileRepository>())
                ..add(const ProfileLoaded()),
        ),
        // Fake "new message" notifications from Exclusive partners (the
        // Discover list already loaded), never while a call is on.
        BlocProvider(
          create: (ctx) {
            final exclusive = ctx.read<DiscoverBloc>();
            final discoverCalls = ctx.read<DiscoverVideoCallBloc>();
            return MessageNotificationBloc(
              partners: () => exclusive.state.profiles,
              isCallActive: () => discoverCalls.state.isCallActive,
              // System notifications in the background (phones only).
              background: !kIsWeb && (Platform.isAndroid || Platform.isIOS)
                  ? MessageNotificationService(
                      onTap: (partner) {
                        final navContext = appNavigatorKey.currentContext;
                        if (navContext == null || !navContext.mounted) return;
                        unawaited(
                          openPartnerChat(
                            navContext,
                            partnerId: partner.id,
                            name: partner.name,
                            avatar: partner.imageUrl ?? '',
                            rootNavigator: true,
                          ),
                        );
                      },
                    )
                  : null,
              // Each message shown: POST /api/chats/message.
              chats: ctx.read<ChatRepository>(),
            );
          },
        ),
      ],
      child: const _HomeView(),
    );
  }
}

class _HomeView extends StatefulWidget {
  const _HomeView();

  @override
  State<_HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<_HomeView> with WidgetsBindingObserver {
  late final HomeActions _homeActions = context.read<HomeActions>();

  /// The "Diamonds Ran Out" dialog is open (never shown twice at once).
  bool _ranOutDialogOpen = false;

  /// The real (Agora) call screen.
  Route<void>? _realCallRoute;

  /// The video call (recorded video) screen.
  Route<void>? _videoCallRoute;
  bool _openingNotificationChat = false;

  /// Who the last real call was with, read by the "Call ended" SnackBar's
  /// Report/Block action; set from the state just before it ends.
  ProfileModel? _lastCallPartner;

  /// Bumped each time the "Call ended" SnackBar is (re)shown, so its forced
  /// dismiss below never closes a later one shown within the same 3 s.
  int _callEndedSnackbarToken = 0;

  /// Automatic incoming recorded-video calls.
  late final RecordedCallScheduler _recordedCalls = RecordedCallScheduler(
    onDue: _ringRecordedCall,
  );
  final Random _random = Random();

  /// The ringing screen of a recorded-video call; null when not ringing.
  Route<void>? _incomingRoute;
  ModalRoute<Object?>? _homeRoute;
  bool _appActive = true;
  bool _schedulerInitialized = false;
  bool _awaitingDiscoverReentry = false;
  bool _wasAwayFromDiscover = false;
  bool _checkingIncomingRecordedCall = false;

  bool get _onDiscoverScreen =>
      context.read<HomeBloc>().state.tabIndex == 0 &&
      (_homeRoute?.isCurrent ?? true);

  /// Starts the automatic incoming call scheduler when the user first reaches
  /// the loaded Discover screen. Once initialized, it runs independently of
  /// tab/route navigation, pausing only when a call is active/ringing or the
  /// app is backgrounded. After all 3 calls complete, it disposes until the
  /// user navigates to Discover again.
  void _syncRecordedCalls() {
    if (!mounted || !context.read<StartupPopups>().recordedCalls) return;
    final discover = context.read<DiscoverBloc>().state;
    final discoverLoaded = discover.status == DiscoverStatus.success;
    final hasEligible = discover.profiles.any(
      (p) => !p.isReal && p.isOnline && p.id.isNotEmpty,
    );
    final onDiscover = _onDiscoverScreen;

    if (_awaitingDiscoverReentry) {
      if (!onDiscover) {
        _wasAwayFromDiscover = true;
        return;
      }
      if (_wasAwayFromDiscover &&
          _appActive &&
          discoverLoaded &&
          hasEligible &&
          _incomingRoute == null &&
          !_checkingIncomingRecordedCall &&
          _noCallGoingOn) {
        _awaitingDiscoverReentry = false;
        _wasAwayFromDiscover = false;
        _recordedCalls.reset();
        _recordedCalls.start();
      }
      return;
    }

    if (_schedulerInitialized &&
        !_recordedCalls.hasPending &&
        _incomingRoute == null &&
        !_checkingIncomingRecordedCall &&
        _noCallGoingOn) {
      _recordedCalls.dispose();
      _awaitingDiscoverReentry = true;
      _wasAwayFromDiscover = !onDiscover;
      return;
    }

    if (!_schedulerInitialized) {
      if (!(_appActive &&
          onDiscover &&
          discoverLoaded &&
          hasEligible &&
          _incomingRoute == null &&
          !_checkingIncomingRecordedCall &&
          _noCallGoingOn)) {
        return;
      }
      _schedulerInitialized = true;
    }

    final canRun =
        _appActive &&
        discoverLoaded &&
        hasEligible &&
        _incomingRoute == null &&
        !_checkingIncomingRecordedCall &&
        _noCallGoingOn;
    canRun ? _recordedCalls.start() : _recordedCalls.cancel();
  }

  /// No other call may be ringing, being set up or on.
  bool get _noCallGoingOn =>
      !context.read<DiscoverVideoCallBloc>().state.isCallActive &&
      !context.read<RealCallBloc>().state.isCallActive;

  /// A call is due: a random partner of the Discover list who is online and
  /// not real rings over whichever screen is currently active. Nobody
  /// eligible, or another call active: skipped.
  bool _ringRecordedCall() {
    if (!mounted ||
        !_appActive ||
        _incomingRoute != null ||
        _checkingIncomingRecordedCall) {
      return false;
    }
    if (!_noCallGoingOn) return false;
    final discover = context.read<DiscoverBloc>().state;
    if (discover.status != DiscoverStatus.success) return false;
    final seen = <String>{};
    final partners = [
      for (final p in discover.profiles)
        if (!p.isReal && p.isOnline && p.id.isNotEmpty && seen.add(p.id)) p,
    ];
    if (partners.isEmpty) return false;
    final partner = partners[_random.nextInt(partners.length)];
    _recordedCalls.cancel();
    MessageNotificationBanner.hide();
    late final Route<void> route;
    route = PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 350),
      pageBuilder: (_, _, _) => IncomingRecordedCallScreen(
        profile: partner,
        onAccept: () => _acceptRecordedCall(route, partner),
        onDecline: () => _dismissRecordedCall(route),
      ),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    );
    _incomingRoute = route;
    // Also clears state and resumes pending calls when popped any other way.
    Navigator.of(context, rootNavigator: true).push(route).whenComplete(() {
      if (identical(_incomingRoute, route)) {
        _incomingRoute = null;
        _syncRecordedCalls();
      }
    });
    return true;
  }

  /// Removes the ringing screen ([only] it, when given). False when it is
  /// already gone.
  bool _dismissRecordedCall([Route<void>? only, bool resume = true]) {
    final route = _incomingRoute;
    if (route == null || (only != null && !identical(route, only))) {
      return false;
    }
    _incomingRoute = null;
    if (route.isActive) route.navigator?.removeRoute(route);
    if (resume) _syncRecordedCalls();
    return true;
  }

  /// Accept: checks diamond balance/eligibility first; proceeds with the
  /// existing Recorded Video Call flow when sufficient, or opens the existing
  /// Purchase Diamonds dialog and resumes the call once sufficient diamonds
  /// are purchased.
  Future<void> _acceptRecordedCall(
    Route<void> route,
    ProfileModel partner,
  ) async {
    if (!_noCallGoingOn || _checkingIncomingRecordedCall) {
      _dismissRecordedCall(route);
      return;
    }
    if (!_dismissRecordedCall(route, false)) return;
    _recordedCalls.cancel();
    _checkingIncomingRecordedCall = true;
    final discoverCalls = context.read<DiscoverVideoCallBloc>();
    final diamonds = context.read<DiamondBloc>();
    try {
      int? knownBalance;
      while (true) {
        if (!mounted || !_noCallGoingOn) return;
        bool eligible;
        try {
          eligible = await _hasEnoughDiamondsForIncomingCall(
            partner,
            knownBalance: knownBalance,
          );
        } catch (_) {
          if (mounted) _showConnectionError(context);
          return;
        }
        if (!mounted || !_noCallGoingOn) return;
        if (eligible) {
          if (!discoverCalls.isClosed) {
            discoverCalls.add(DiscoverRecordedCallAccepted(partner));
          }
          return;
        }
        final purchasedBalance = await showDiamondPurchaseDialog(context);
        if (!mounted || purchasedBalance == null) return;
        knownBalance = purchasedBalance;
        if (!diamonds.isClosed) {
          diamonds.add(DiamondBalanceUpdated(purchasedBalance));
          diamonds.add(const DiamondBalanceRequested(silent: true));
        }
      }
    } finally {
      _checkingIncomingRecordedCall = false;
      _syncRecordedCalls();
    }
  }

  /// Latest diamond balance from [DiamondBloc] (waiting if still loading, or
  /// querying `GET /api/diamonds/balance` if not loaded yet).
  Future<int> _currentDiamondBalance() async {
    final diamonds = context.read<DiamondBloc>();
    final repo = context.read<DiamondRepository>();
    var state = diamonds.state;
    if (state.balanceStatus == DiamondBalanceStatus.loading) {
      state = await diamonds.stream.firstWhere(
        (s) => s.balanceStatus != DiamondBalanceStatus.loading,
      );
    }
    if (state.balanceStatus == DiamondBalanceStatus.success) {
      return state.balance;
    }
    try {
      final fresh = await repo.getBalance();
      if (!diamonds.isClosed) {
        diamonds.add(DiamondBalanceUpdated(fresh.diamondBalance));
      }
      return fresh.diamondBalance;
    } catch (_) {
      return 0;
    }
  }

  /// Checks both local diamond balance and server call eligibility before
  /// accepting an incoming call.
  Future<bool> _hasEnoughDiamondsForIncomingCall(
    ProfileModel partner, {
    int? knownBalance,
  }) async {
    final balance = knownBalance ?? await _currentDiamondBalance();
    if (!mounted) return false;
    if (balance <= 0) return false;
    final required = partner.callDiamonds;
    if (required != null && balance < required) return false;
    final result = await context
        .read<DiscoverRepository>()
        .checkCallEligibility(partner.id);
    return result.hasEnoughDiamonds;
  }

  /// A fallback video call whose stream never started.
  void _showConnectionError(BuildContext context) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(AppStrings.videoCallConnectionFailed),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  /// A Discover card's video icon was tapped after the free video was
  /// used: the `check-eligibility` answer for that partner picks "Spend" or
  /// "Buy Diamonds & Continue"; either one, same as "Watch Ad", connects
  /// that partner's call. Anything else cancels.
  Future<void> _showDiscoverRanOutDialog(
    BuildContext context, [
    bool? hasEnoughDiamonds,
  ]) async {
    final bloc = context.read<DiscoverVideoCallBloc>();
    if (_ranOutDialogOpen) {
      bloc.add(const DiscoverVideoCallDialogDismissed());
      return;
    }
    _ranOutDialogOpen = true;
    try {
      await showDiamondsRanOutDialog(
        context,
        hasEnoughDiamonds: hasEnoughDiamonds,
        onSpendDiamonds: () => bloc.add(const DiscoverVideoCallAdWatched()),
        onWatchAd: () => bloc.add(const DiscoverVideoCallAdWatched()),
        onDismissed: () => bloc.add(const DiscoverVideoCallDialogDismissed()),
      );
    } finally {
      _ranOutDialogOpen = false;
    }
  }

  /// A Discover call ended before its last video (or a real call just
  /// ended): the `check-eligibility` answer for that partner picks "Spend"
  /// or "Buy Diamonds & Continue"; either one, same as "Watch Reward Ad",
  /// fetches that partner's videos again and follows the fresh response
  /// (video, real, or "The Host is Busy").
  Future<void> _showDiscoverContinueDialog(
    BuildContext context,
    bool hasEnoughDiamonds,
  ) async {
    final bloc = context.read<DiscoverVideoCallBloc>();
    if (_ranOutDialogOpen) {
      bloc.add(const DiscoverVideoCallContinueDismissed());
      return;
    }
    _ranOutDialogOpen = true;
    try {
      await showDiamondsRanOutDialog(
        context,
        hasEnoughDiamonds: hasEnoughDiamonds,
        onSpendDiamonds: () =>
            bloc.add(const DiscoverVideoCallContinueRequested()),
        onWatchAd: () => bloc.add(const DiscoverVideoCallContinueRequested()),
        onDismissed: () => bloc.add(const DiscoverVideoCallContinueDismissed()),
      );
    } finally {
      _ranOutDialogOpen = false;
    }
  }

  /// Shows / removes the real-call screen with the call; when the call is
  /// over Discover calls are allowed again.
  void _onRealCallChanged(BuildContext context, RealCallState state) {
    final navigator = Navigator.of(context, rootNavigator: true);
    final old = _realCallRoute;
    // A real call takes over from a ringing recorded one.
    if (state.profile != null) _dismissRecordedCall(null, false);
    if (state.profile == null) {
      if (old != null) {
        if (old.isActive) navigator.removeRoute(old);
        _realCallRoute = null;
      }
      context.read<DiscoverVideoCallBloc>().add(
        DiscoverRealCallFinished(wasActive: state.lastCallWasActive),
      );
      _syncRecordedCalls();
      return;
    }
    if (old != null && old.isActive) return;
    final bloc = context.read<RealCallBloc>();
    final engine = context.read<RealCallEngine>();
    final route = PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 350),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, _, _) => BlocProvider.value(
        value: bloc,
        child: RealCallScreen(engine: engine),
      ),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    );
    _realCallRoute = route;
    navigator.push(route);
    _syncRecordedCalls();
  }

  /// Shows a floating "call ended" SnackBar with Report/Block action and
  /// refreshes the diamond balance.
  void _showCallEndedSnackBar(
    BuildContext context,
    String message,
    ProfileModel? partner,
  ) {
    if (message.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          // The Report/Block action shows for 3 s, then hides itself.
          duration: const Duration(seconds: 3),
          action: partner == null
              ? null
              : SnackBarAction(
                  label: AppStrings.reportOrBlockAction,
                  onPressed: () => showPartnerSafetySheet(
                    context,
                    partnerId: partner.id,
                    partnerName: partner.name,
                  ),
                ),
        ),
      );
    // Belt and suspenders: some platforms (e.g. a screen reader enabled) pause
    // the SnackBar's own dismiss timer, which would otherwise leave it on
    // screen indefinitely. Force it closed at 3 s, unless a later "call ended"
    // SnackBar has replaced it.
    final token = ++_callEndedSnackbarToken;
    Future.delayed(const Duration(seconds: 3), () {
      if (token == _callEndedSnackbarToken) {
        messenger.hideCurrentSnackBar();
      }
    });
  }

  static String _endedMessage(String reason, int seconds) {
    final m = '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    return switch (reason) {
      'out_of_diamonds' => AppStrings.realCallOutOfDiamonds,
      'connection_lost' => AppStrings.realCallConnectionLost,
      _ => '${AppStrings.realCallEnded} · $m',
    };
  }

  /// Shows / removes the video call screen with the state's `videoCall`.
  void _onVideoCallChanged(BuildContext context, DiscoverVideoCallState state) {
    final navigator = Navigator.of(context, rootNavigator: true);
    final old = _videoCallRoute;
    if (old != null && old.isActive) navigator.removeRoute(old);
    _videoCallRoute = null;
    
    final profile = state.videoCall;
    if (profile == null) {
      _syncRecordedCalls();
      return;
    }
    _dismissRecordedCall(null, false);
    
    MessageNotificationBanner.hide();
    final bloc = context.read<DiscoverVideoCallBloc>();
    final diamonds = context.read<DiamondBloc>();
    void send(DiscoverVideoCallEvent event) {
      if (!bloc.isClosed) bloc.add(event);
    }

    var allVideosWatched = false;
    final route = PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 350),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, _, _) => VideoCallScreen(
        profile: profile,
        initialToken: state.videoCallToken,
        initiatedBy: state.isAutomaticRecordedCall
            ? CallerRole.partner
            : CallerRole.user,
        maxCallDuration: state.isAutomaticRecordedCall
            ? const Duration(seconds: 59)
            : null,
        onAllVideosWatched: () => allVideosWatched = true,
        onNoUnwatchedVideos: () => send(
          const DiscoverVideoCallPlaybackFailed(noUnwatchedVideos: true),
        ),
        onEnd: () {
          send(DiscoverVideoCallEnded(allVideosWatched: allVideosWatched));
          if (!diamonds.isClosed) {
            diamonds.add(const DiamondBalanceRequested());
          }
        },
        onServerEnded: (reason, seconds) {
          send(DiscoverVideoCallEnded(allVideosWatched: allVideosWatched));
          if (!diamonds.isClosed) {
            diamonds.add(const DiamondBalanceRequested());
          }
          if (mounted) {
            _showCallEndedSnackBar(
              this.context,
              _endedMessage(reason, seconds),
              profile,
            );
          }
        },
        onDiamondBalanceUpdated: (balance) {
          if (!diamonds.isClosed) diamonds.add(DiamondBalanceUpdated(balance));
        },
        onPlaybackStarted: () => send(const DiscoverVideoCallPlaybackStarted()),
        onPlaybackFailed: () => send(const DiscoverVideoCallPlaybackFailed()),
      ),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    );
    _videoCallRoute = route;
    navigator.push(route);
    _syncRecordedCalls();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    
    // Profile Details (opened from Discover or Favorites) uses the same
    // call flow as the Discover video icon, and the chats already loaded.
    final discoverCalls = context.read<DiscoverVideoCallBloc>();
    final chats = context.read<ChatsBloc>();
    final discover = context.read<DiscoverBloc>();
    _homeActions.attach(
      this,
      startCall: (partner) {
        if (!discoverCalls.isClosed) {
          discoverCalls.add(DiscoverVideoCallRequested(partner));
        }
      },
      loadedChats: () => chats.state.chats,
      partnerBlocked: (partnerId) {
        if (discover.isClosed) return;
        discover.add(DiscoverPartnerBlocked(partnerId));
        discover.add(const DiscoverRefreshed(keepLoaded: true));
      },
    );
    // Analytics: internal user id + guest / registered, never e-mail or phone.
    final tokens = context.read<TokenManager>();
    AnalyticsService.instance.setUser(
      userId: tokens.userId,
      isGuest: tokens.isGuest,
    );
    // Real-time chat for as long as the user is logged in (Home is open).
    _chatSocket = context.read<ChatSocketService>()..connect();
    WidgetsBinding.instance.addPostFrameCallback((_) => _showStartupPopups());
  }

  late final ChatSocketService _chatSocket;

  /// Runs again whenever another screen or dialog covers or uncovers Home.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    ModalRoute.isCurrentOf(context);
    _homeRoute = ModalRoute.of(context);
    _syncRecordedCalls();
  }

  /// Background: message notifications go to the device's notification
  /// scheduler; foreground: back to the in-app banner.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final bloc = context.read<MessageNotificationBloc>();
    switch (state) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        _appActive = false;
        _dismissRecordedCall();
        _syncRecordedCalls();
        MessageNotificationBanner.hide();
        bloc.add(const MessageNotificationsAppBackgrounded());
      case AppLifecycleState.resumed:
        _appActive = true;
        _syncRecordedCalls();
        bloc.add(const MessageNotificationsAppResumed());
        // The OS may have dropped the socket in the background.
        _chatSocket.connect();
      case AppLifecycleState.detached:
        // The app is being destroyed, not just backgrounded: drop every
        // notification already handed to the device for later.
        bloc.add(const MessageNotificationsAppDetached());
      case AppLifecycleState.inactive:
        break;
    }
  }

  /// Popups after Home opens, one at a time: purchase dialog first, then (once
  /// it is closed) the permissions sheet - until that flow has been completed.
  Future<void> _showStartupPopups() async {
    if (!mounted) return;
    final showPurchase =
        context.read<StartupPopups>().showPurchaseDialog &&
        await _diamondBalanceIsZero();
    if (!mounted) return;
    if (showPurchase) {
      await showDiamondPurchaseDialog(context);
      if (!mounted) return;
      // Let the dialog finish closing before the next popup.
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (!mounted) return;
    }
    if (!context.read<PermissionRepository>().isFlowCompleted) {
      await showPermissionsSheet(context);
    }
    if (!mounted) return;
    if (context.read<StartupPopups>().messageNotifications) {
      context.read<MessageNotificationBloc>().add(
        const MessageNotificationsStarted(),
      );
    }
  }

  /// Whether the Diamond Balance API's latest answer is exactly 0 diamonds.
  /// [DiamondBloc] already requested the balance when Home opened; this
  /// waits for that answer (or reads it at once if it already landed). A
  /// failed request falls back to showing the dialog, same as before this
  /// check existed.
  Future<bool> _diamondBalanceIsZero() async {
    final diamonds = context.read<DiamondBloc>();
    var state = diamonds.state;
    if (state.balanceStatus == DiamondBalanceStatus.loading) {
      state = await diamonds.stream.firstWhere(
        (s) => s.balanceStatus != DiamondBalanceStatus.loading,
      );
    }
    if (state.balanceStatus == DiamondBalanceStatus.failure) return true;
    return state.balance == 0;
  }

  /// Tells the message notifications whether a call is on; a call starting
  /// also removes a message banner that is showing, and updates the incoming
  /// call scheduler so timers pause while active and resume after ending.
  void _onCallActivityChanged(BuildContext context) {
    final active = !_noCallGoingOn;
    if (active) MessageNotificationBanner.hide();
    context.read<MessageNotificationBloc>().add(
      MessageNotificationsCallChanged(active: active),
    );
    _syncRecordedCalls();
  }

  /// A fake message arrived: show it unless a call is on or the app is in
  /// the background.
  void _showMessageNotification(
    BuildContext context,
    MessageNotificationState state,
  ) {
    final partner = state.partner;
    if (partner == null) return;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) return;
    if (context.read<DiscoverVideoCallBloc>().state.isCallActive) return;
    if (_incomingRoute != null) return;
    MessageNotificationBanner.show(
      context,
      partner: partner,
      message: state.message,
      onTap: () => _openNotificationChat(partner),
    );
  }

  Future<void> _openNotificationChat(ProfileModel partner) async {
    if (!mounted || _openingNotificationChat || partner.id.isEmpty) return;
    _openingNotificationChat = true;
    try {
      await openPartnerChat(
        context,
        partnerId: partner.id,
        name: partner.name,
        avatar: partner.imageUrl ?? '',
        rootNavigator: true,
      );
    } finally {
      _openingNotificationChat = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _homeActions.detach(this);
    _recordedCalls.dispose();
    _dismissRecordedCall(null, false);
    final route = _realCallRoute;
    if (route != null && route.isActive) {
      // Home is going away: do not leave a call screen behind.
      route.navigator?.removeRoute(route);
    }
    final video = _videoCallRoute;
    if (video != null && video.isActive) video.navigator?.removeRoute(video);
    
    // Home is going away (e.g. logout): no message banner left behind.
    MessageNotificationBanner.hide();
    // Logged out or session expired: close the chat socket.
    _chatSocket.disconnect();
    super.dispose();
  }

  static const _navItems = [
    NavItem('Discover', Icons.home_outlined),
    NavItem('Reels', Icons.play_circle_outline_rounded),
    NavItem('Chats', Icons.view_agenda_rounded),
    NavItem('Diamonds', Icons.diamond_rounded),
    NavItem('Me', Icons.person_outline_rounded),
  ];

  static const _tabs = [
    DiscoverScreen(),
    ReelsScreen(),
    ChatsScreen(),
    WalletScreen(),
    ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: [
        // Chats tab opened: reload the list (e.g. a call added a new chat).
        BlocListener<HomeBloc, HomeState>(
          listenWhen: (a, b) => a.tabIndex != b.tabIndex && b.tabIndex == 2,
          listener: (context, _) =>
              context.read<ChatsBloc>().add(const ChatsRefreshed()),
        ),
        // Reels tab opened: load the feed (ignored once it is loaded).
        BlocListener<HomeBloc, HomeState>(
          listenWhen: (a, b) => a.tabIndex != b.tabIndex && b.tabIndex == 1,
          listener: (context, _) =>
              context.read<ReelsBloc>().add(const ReelsLoaded()),
        ),
        // Favorites stay in step between Discover and Reels.
        BlocListener<DiscoverBloc, DiscoverState>(
          listener: (context, state) {
            final reels = context.read<ReelsBloc>();
            for (final p in state.profiles) {
              reels.add(ReelFavoriteSynced(p.id, p.isFavorited));
            }
          },
          listenWhen: (a, b) => a.profiles != b.profiles,
        ),
        BlocListener<ReelsBloc, ReelsState>(
          listenWhen: (a, b) => a.reels != b.reels,
          listener: (context, state) {
            final discover = context.read<DiscoverBloc>();
            for (final r in state.reels) {
              final known = discover.state.profiles.where(
                (p) => p.id == r.partnerId && p.isFavorited != r.isFavorited,
              );
              if (known.isNotEmpty) {
                discover.add(FavoriteSynced(r.partnerId, r.isFavorited));
              }
            }
          },
        ),
        // Automatic incoming calls only run while Discover tab is active and
        // loaded with eligible partners.
        BlocListener<HomeBloc, HomeState>(
          listenWhen: (a, b) => a.tabIndex != b.tabIndex,
          listener: (_, _) => _syncRecordedCalls(),
        ),
        BlocListener<DiscoverBloc, DiscoverState>(
          listenWhen: (a, b) =>
              a.status != b.status || a.profiles != b.profiles,
          listener: (_, _) => _syncRecordedCalls(),
        ),
        // Real call activity pauses / resumes automatic incoming calls and
        // message notifications.
        BlocListener<RealCallBloc, RealCallState>(
          listenWhen: (a, b) => a.isCallActive != b.isCallActive,
          listener: (context, _) => _onCallActivityChanged(context),
        ),
        // Message notifications pause while a call is on.
        BlocListener<DiscoverVideoCallBloc, DiscoverVideoCallState>(
          listenWhen: (a, b) => a.isCallActive != b.isCallActive,
          listener: (context, _) => _onCallActivityChanged(context),
        ),
        BlocListener<MessageNotificationBloc, MessageNotificationState>(
          listenWhen: (a, b) => b.notice != 0 && b.notice != a.notice,
          listener: _showMessageNotification,
        ),
        // A real, free partner: start the real (Agora) call.
        BlocListener<DiscoverVideoCallBloc, DiscoverVideoCallState>(
          listenWhen: (a, b) => a.realCall != b.realCall && b.realCall != null,
          listener: (context, state) => context.read<RealCallBloc>().add(
            RealCallRequested(state.realCall!),
          ),
        ),
        // Real call: its screen on / off.
        BlocListener<RealCallBloc, RealCallState>(
          listenWhen: (a, b) => a.profile != b.profile,
          listener: _onRealCallChanged,
        ),
        // Video call (recorded video): its screen on / off.
        BlocListener<DiscoverVideoCallBloc, DiscoverVideoCallState>(
          listenWhen: (a, b) => a.videoCall != b.videoCall,
          listener: _onVideoCallChanged,
        ),
        // A real call went unanswered for 10 s: the fallback video API
        // decides what shows instead, while the connecting screen stays up
        // (nothing here touches it).
        BlocListener<RealCallBloc, RealCallState>(
          listenWhen: (a, b) =>
              b.noAnswerNotice != 0 && b.noAnswerNotice != a.noAnswerNotice,
          listener: (context, state) {
            final profile = state.profile;
            if (profile == null) return;
            context.read<DiscoverVideoCallBloc>().add(
              DiscoverVideoCallFallbackRequested(profile),
            );
          },
        ),
        // The fallback above decided (a video, or "The Host is Busy"): the
        // still-ringing real call is ended quietly, with none of the usual
        // "call ended" message or Continue Call dialog.
        BlocListener<DiscoverVideoCallBloc, DiscoverVideoCallState>(
          listenWhen: (a, b) =>
              b.cancelRealCallNotice != 0 &&
              b.cancelRealCallNotice != a.cancelRealCallNotice,
          listener: (context, _) =>
              context.read<RealCallBloc>().add(const RealCallCancelSilently()),
        ),
        // Real call, billed minute by minute: push the new balance from
        // `call:diamonds_deducted` straight into the shared DiamondBloc, so
        // the Coins tab and the Discover header chip update live, with no
        // REST call.
        BlocListener<RealCallBloc, RealCallState>(
          listenWhen: (a, b) =>
              b.diamondBalance != null && b.diamondBalance != a.diamondBalance,
          listener: (context, state) => context.read<DiamondBloc>().add(
            DiamondBalanceUpdated(state.diamondBalance!),
          ),
        ),
        // Real call over (declined, no answer, ended, failed): say how, and
        // refresh the diamond balance (the server billed the call).
        BlocListener<RealCallBloc, RealCallState>(
          listenWhen: (a, b) {
            final changed = b.endNotice != a.endNotice;
            if (changed) _lastCallPartner = a.profile;
            return changed;
          },
          listener: (context, state) {
            _showCallEndedSnackBar(
              context,
              state.endMessage ?? '',
              _lastCallPartner,
            );
            context.read<DiamondBloc>().add(const DiamondBalanceRequested());
          },
        ),
        // Case 1: Partner Offline (`ack.error == "Partner is offline"`).
        BlocListener<RealCallBloc, RealCallState>(
          listenWhen: (a, b) =>
              b.offlineDialogNotice != 0 &&
              b.offlineDialogNotice != a.offlineDialogNotice,
          listener: (context, state) => showPartnerOfflineDialog(
            context,
            partnerName: state.lastDialogProfile?.name,
            avatarUrl: state.lastDialogProfile?.selfieUrl,
          ),
        ),
        // Case 2: Partner Online & Cuts Call within 10s (`call:declined`).
        BlocListener<RealCallBloc, RealCallState>(
          listenWhen: (a, b) =>
              b.busyDialogNotice != 0 &&
              b.busyDialogNotice != a.busyDialogNotice,
          listener: (context, state) => showPartnerBusyDialog(
            context,
            partnerName: state.lastDialogProfile?.name,
            avatarUrl: state.lastDialogProfile?.selfieUrl,
            noDiamondsDeducted: true,
          ),
        ),
        // Case 5 (404 "No unwatched videos remaining"): show Partner is Busy.
        BlocListener<DiscoverVideoCallBloc, DiscoverVideoCallState>(
          listenWhen: (a, b) =>
              b.busyNotice != 0 && b.busyNotice != a.busyNotice,
          listener: (context, state) => showPartnerBusyDialog(
            context,
            partnerName: state.busyPrompt?.name,
            avatarUrl: state.busyPrompt?.selfieUrl,
            isNoVideos: true,
          ),
        ),
        // All videos watched (`allVideosWatched == true`) or 404 no unwatched
        // videos: move partner profile to Archive and refresh Discover list.
        BlocListener<DiscoverVideoCallBloc, DiscoverVideoCallState>(
          listenWhen: (a, b) =>
              b.archiveNotice != 0 && b.archiveNotice != a.archiveNotice,
          listener: (context, state) {
            final profile = state.archiveProfile;
            if (profile == null) return;
            context.read<DiscoverBloc>()
              ..add(DiscoverPartnerArchived(profile))
              ..add(const DiscoverRefreshed(keepLoaded: true));
          },
        ),
        // Step 1 (`check-eligibility` returned `hasEnoughDiamonds: false`):
        // show the Diamonds Ran Out / Buy Diamonds dialog.
        BlocListener<DiscoverVideoCallBloc, DiscoverVideoCallState>(
          listenWhen: (a, b) =>
              b.accessNotice != 0 && b.accessNotice != a.accessNotice,
          listener: (context, _) => _showDiscoverRanOutDialog(context),
        ),
        // A fallback video call could not connect.
        BlocListener<DiscoverVideoCallBloc, DiscoverVideoCallState>(
          listenWhen: (a, b) =>
              b.connectionErrorNotice != 0 &&
              b.connectionErrorNotice != a.connectionErrorNotice,
          listener: (context, _) => _showConnectionError(context),
        ),
        // A Discover call ended before its last video (or a real call
        // ended): offer to continue with the same partner.
        BlocListener<DiscoverVideoCallBloc, DiscoverVideoCallState>(
          listenWhen: (a, b) =>
              b.continueNotice != 0 && b.continueNotice != a.continueNotice,
          listener: (context, state) =>
              _showDiscoverContinueDialog(context, state.hasEnoughDiamonds),
        ),
        // A Discover video call was logged: reload the chat list.
        BlocListener<DiscoverVideoCallBloc, DiscoverVideoCallState>(
          listenWhen: (a, b) =>
              b.callLogNotice != 0 && b.callLogNotice != a.callLogNotice,
          listener: (context, _) =>
              context.read<ChatsBloc>().add(const ChatsRefreshed()),
        ),
      ],
      // Back on Home asks before closing the app.
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) showExitAppDialog(context);
        },
        child: BlocBuilder<HomeBloc, HomeState>(
          builder: (context, state) => Scaffold(
            body: IndexedStack(index: state.tabIndex, children: _tabs),
            bottomNavigationBar: AppBottomNav(
              items: _navItems,
              currentIndex: state.tabIndex,
              onTap: (i) => context.read<HomeBloc>().add(HomeTabChanged(i)),
            ),
          ),
        ),
      ),
    );
  }
}
