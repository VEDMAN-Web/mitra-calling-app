import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/analytics/analytics_service.dart';
import '../../../core/call/background_call_session.dart';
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
import '../../chats/bloc/chats_bloc.dart';
import '../../chats/view/chats_screen.dart';
import '../../discover/bloc/discover_bloc.dart';
import '../../discover/bloc/discover_video_call_bloc.dart';
import '../../discover/view/discover_screen.dart';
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
                  ? MessageNotificationService()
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

  /// The Agora connection behind the video call screen's video.
  late final BackgroundCallSession _backgroundCall;

  /// Who the last real call was with, read by the "Call ended" SnackBar's
  /// Report/Block action; set from the state just before it ends.
  ProfileModel? _lastCallPartner;

  /// Bumped each time the "Call ended" SnackBar is (re)shown, so its forced
  /// dismiss below never closes a later one shown within the same 3 s.
  int _callEndedSnackbarToken = 0;

  /// "The Host is Busy" (a Discover partner has no real call to connect),
  /// never over a call that is on screen by then.
  void _showHostBusy(BuildContext context) {
    final discover = context.read<DiscoverVideoCallBloc>().state;
    if (discover.videoCall != null) return;
    showHostBusyDialog(context);
  }

  /// A Discover card's video icon was tapped after the free video was
  /// used: the `check-eligibility` answer for that partner picks "Spend" or
  /// "Buy Diamonds & Continue"; either one, same as "Watch Ad", connects
  /// that partner's call. Anything else cancels.
  Future<void> _showDiscoverRanOutDialog(
    BuildContext context,
    bool hasEnoughDiamonds,
  ) async {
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
    if (state.profile == null) {
      if (old != null) {
        if (old.isActive) navigator.removeRoute(old);
        _realCallRoute = null;
      }
      context.read<DiscoverVideoCallBloc>().add(
        const DiscoverRealCallFinished(),
      );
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
  }

  /// Shows / removes the video call screen with the state's `videoCall`.
  void _onVideoCallChanged(BuildContext context, DiscoverVideoCallState state) {
    final navigator = Navigator.of(context, rootNavigator: true);
    final old = _videoCallRoute;
    if (old != null && old.isActive) navigator.removeRoute(old);
    _videoCallRoute = null;
    // Ended, finished, failed or replaced: disconnect first.
    unawaited(_backgroundCall.stop());
    final profile = state.videoCall;
    final url = state.videos?.callVideoUrl(0);
    if (profile == null || url == null) return;
    unawaited(_backgroundCall.start(profile.id));
    MessageNotificationBanner.hide();
    final bloc = context.read<DiscoverVideoCallBloc>();
    void send(DiscoverVideoCallEvent event) {
      if (!bloc.isClosed) bloc.add(event);
    }

    final route = PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 350),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, _, _) => VideoCallScreen(
        profile: profile,
        videoUrl: url,
        onEnd: () => send(const DiscoverVideoCallEnded()),
        onPlaybackStarted: () => send(const DiscoverVideoCallPlaybackStarted()),
        onPlaybackFailed: () => send(const DiscoverVideoCallPlaybackFailed()),
      ),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    );
    _videoCallRoute = route;
    navigator.push(route);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final engine = context.read<RealCallEngine>();
    final tokenManager = context.read<TokenManager>();
    _backgroundCall = BackgroundCallSession(
      engine: engine is BackgroundCallEngine
          ? engine as BackgroundCallEngine
          : null,
      fetchToken: context.read<DiscoverRepository>().getCallToken,
      userId: () => tokenManager.userId,
    );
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

  /// Background: message notifications go to the device's notification
  /// scheduler; foreground: back to the in-app banner.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final bloc = context.read<MessageNotificationBloc>();
    switch (state) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        MessageNotificationBanner.hide();
        bloc.add(const MessageNotificationsAppBackgrounded());
      case AppLifecycleState.resumed:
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
  /// also removes a message banner that is showing.
  void _onCallActivityChanged(BuildContext context) {
    final active = context.read<DiscoverVideoCallBloc>().state.isCallActive;
    if (active) MessageNotificationBanner.hide();
    context.read<MessageNotificationBloc>().add(
      MessageNotificationsCallChanged(active: active),
    );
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
    MessageNotificationBanner.show(
      context,
      partner: partner,
      message: state.message,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _homeActions.detach(this);
    final route = _realCallRoute;
    if (route != null && route.isActive) {
      // Home is going away: do not leave a call screen behind.
      route.navigator?.removeRoute(route);
    }
    final video = _videoCallRoute;
    if (video != null && video.isActive) video.navigator?.removeRoute(video);
    unawaited(_backgroundCall.stop());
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
            final partner = _lastCallPartner;
            final messenger = ScaffoldMessenger.of(context);
            messenger
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(state.endMessage ?? ''),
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
            // Belt and suspenders: some platforms (e.g. a screen reader
            // enabled) pause the SnackBar's own dismiss timer, which would
            // otherwise leave it on screen indefinitely. Force it closed at
            // 3 s, unless a later "call ended" SnackBar has replaced it.
            final token = ++_callEndedSnackbarToken;
            Future.delayed(const Duration(seconds: 3), () {
              if (token == _callEndedSnackbarToken) {
                messenger.hideCurrentSnackBar();
              }
            });
            context.read<DiamondBloc>().add(const DiamondBalanceRequested());
          },
        ),
        // Discover video icon after the free video: offer the ad (or, per
        // `check-eligibility`, spend / buy diamonds).
        BlocListener<DiscoverVideoCallBloc, DiscoverVideoCallState>(
          listenWhen: (a, b) =>
              b.accessNotice != 0 && b.accessNotice != a.accessNotice,
          listener: (context, state) =>
              _showDiscoverRanOutDialog(context, state.hasEnoughDiamonds),
        ),
        // Discover video icon, partner has no video: "The Host is Busy".
        BlocListener<DiscoverVideoCallBloc, DiscoverVideoCallState>(
          listenWhen: (a, b) =>
              b.busyNotice != 0 && b.busyNotice != a.busyNotice,
          listener: (context, _) => _showHostBusy(context),
        ),
        // Video icon found no video, or an Exclusive partner's last video
        // just ended: after "The Host is Busy" opens, refresh the Discover
        // list in the background (first batch only; loaded batches and
        // card videos stay).
        BlocListener<DiscoverVideoCallBloc, DiscoverVideoCallState>(
          listenWhen: (a, b) =>
              b.discoverRefreshNotice != 0 &&
              b.discoverRefreshNotice != a.discoverRefreshNotice,
          listener: (context, _) => context.read<DiscoverBloc>().add(
            const DiscoverRefreshed(keepLoaded: true),
          ),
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
