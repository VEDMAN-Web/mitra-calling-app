import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/call/real_call_engine.dart';
import '../../../core/config/startup_popups.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/media/ringtone_service.dart';
import '../../../core/network/chat_socket_service.dart';
import '../../../core/notifications/message_notification_service.dart';
import '../../../core/permissions/permission_service.dart';
import '../../../core/widgets/app_bottom_nav.dart';
import '../../../data/repositories/call_limit_repository.dart';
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
import '../../incoming_call/bloc/incoming_call_bloc.dart';
import '../../message_notification/bloc/message_notification_bloc.dart';
import '../../message_notification/view/message_notification_banner.dart';
import '../../incoming_call/view/incoming_call_screen.dart';
import '../../video_call/view/call_limit_dialog.dart';
import '../../video_call/view/diamonds_ran_out_dialog.dart';
import '../../video_call/view/video_call_screen.dart';
import '../../permissions/view/permissions_sheet.dart';
import '../../profile/bloc/profile_bloc.dart';
import '../../profile/view/profile_screen.dart';
import '../../real_call/bloc/real_call_bloc.dart';
import '../../real_call/view/real_call_screen.dart';
import '../../wallet/bloc/diamond_bloc.dart';
import '../../wallet/view/wallet_screen.dart';
import '../bloc/home_bloc.dart';
import '../home_actions.dart';
import 'exit_app_dialog.dart';
import 'vip_access_dialog.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // One call at a time across both call flows: each bloc asks the other
    // whether a call is on. Both blocs live exactly as long as Home; the
    // incoming one is provided below the Discover one, so the Discover bloc
    // reaches it through this variable.
    IncomingCallBloc? incomingCalls;
    // The profile bloc (VIP status from /users/me) is provided below the
    // Discover call bloc, which reaches it the same way.
    ProfileBloc? profile;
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
        // VIP tab list; loads when the VIP tab is first opened.
        BlocProvider(
          create: (ctx) => VipDiscoverBloc(
            repository: ctx.read<DiscoverRepository>(),
            statusChanges: ctx.read<DiscoverRepository>().partnerStatusChanges,
            reconnected: ctx.read<DiscoverRepository>().reconnected,
          ),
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
            isOtherCallActive: () => incomingCalls?.state.isCallActive ?? false,
            // A VIP partner can only be called once /users/me said so.
            isVipUnlocked: () => profile?.state.vipAccess == VipAccess.unlocked,
          ),
        ),
        // Real (Agora) video calls, started when the videos API says `real`.
        BlocProvider(
          create: (ctx) => RealCallBloc(
            repository: ctx.read<RealCallRepository>(),
            engine: ctx.read<RealCallEngine>(),
            permissions: PermissionService(),
          ),
        ),
        // Diamond balance and packs of the Coins tab, shared with the
        // Discover header chip. (Moved up from WalletScreen unchanged; Home
        // is only built after login, so the token is already stored.)
        BlocProvider(
          create: (ctx) =>
              DiamondBloc(repository: ctx.read<DiamondRepository>())
                ..add(const DiamondBalanceRequested())
                ..add(const DiamondPackagesRequested()),
        ),
        BlocProvider(
          create: (ctx) {
            final bloc = ProfileBloc(repository: ctx.read<ProfileRepository>())
              ..add(const ProfileLoaded());
            profile = bloc;
            return bloc;
          },
        ),
        BlocProvider(
          create: (ctx) {
            final discoverCalls = ctx.read<DiscoverVideoCallBloc>();
            final bloc = IncomingCallBloc(
              repository: ctx.read<DiscoverRepository>(),
              ringtone: ctx.read<RingtoneService>(),
              session: ctx.read<IncomingCallSession>(),
              callLimit: ctx.read<CallLimitRepository>(),
              freeCall: ctx.read<FreeCallRepository>(),
              isOtherCallActive: () => discoverCalls.state.isCallActive,
            );
            incomingCalls = bloc;
            // Started once the startup popups are closed (see _HomeView).
            return bloc;
          },
        ),
        // Fake "new message" notifications from Exclusive partners (the
        // Discover list already loaded), never while a call is on.
        BlocProvider(
          create: (ctx) {
            final exclusive = ctx.read<DiscoverBloc>();
            final incoming = ctx.read<IncomingCallBloc>();
            final discoverCalls = ctx.read<DiscoverVideoCallBloc>();
            return MessageNotificationBloc(
              partners: () => exclusive.state.profiles,
              isCallActive: () => _callOn(incoming.state, discoverCalls.state),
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

/// A call is ringing, connecting or on screen (incoming or from Discover).
bool _callOn(IncomingCallState incoming, DiscoverVideoCallState discover) =>
    incoming.isCallActive || incoming.isPreparing || discover.isCallActive;

class _HomeView extends StatefulWidget {
  const _HomeView();

  @override
  State<_HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<_HomeView> with WidgetsBindingObserver {
  late final HomeActions _homeActions = context.read<HomeActions>();

  /// The incoming-call screen while one is ringing.
  Route<void>? _callRoute;

  /// The "Diamonds Ran Out" dialog is open (never shown twice at once).
  bool _ranOutDialogOpen = false;

  /// The video-call screen of a call started from a Discover card.
  Route<void>? _discoverCallRoute;

  /// The real (Agora) call screen.
  Route<void>? _realCallRoute;

  /// The Diamond Purchase dialog shown after a call is open (never twice).
  bool _purchaseAfterCallOpen = false;

  /// An automatic (incoming) video call just ended: once its screen is
  /// gone, offer diamonds with the existing Diamond Purchase dialog.
  /// Skipped if another call is on by then or another dialog is open.
  void _showPurchaseAfterCall() {
    if (_purchaseAfterCallOpen) return;
    // After this frame: the call screen has been removed completely.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _purchaseAfterCallOpen || _ranOutDialogOpen) return;
      if (_callOn(
        context.read<IncomingCallBloc>().state,
        context.read<DiscoverVideoCallBloc>().state,
      )) {
        return;
      }
      _purchaseAfterCallOpen = true;
      try {
        await showDiamondPurchaseDialog(context);
      } finally {
        _purchaseAfterCallOpen = false;
      }
    });
  }

  /// "The Host is Busy" (the video API found nothing to play), never over
  /// a call that is ringing or on screen by then.
  void _showHostBusy(BuildContext context) {
    final incoming = context.read<IncomingCallBloc>().state;
    final discover = context.read<DiscoverVideoCallBloc>().state;
    if (incoming.call != null ||
        incoming.videoCall != null ||
        discover.videoCall != null) {
      return;
    }
    showHostBusyDialog(context);
  }

  /// A Discover card's video icon was tapped after the free video was
  /// used: "Watch Ad" connects that partner's call, anything else cancels.
  Future<void> _showDiscoverRanOutDialog(BuildContext context) async {
    final bloc = context.read<DiscoverVideoCallBloc>();
    if (_ranOutDialogOpen) {
      bloc.add(const DiscoverVideoCallDialogDismissed());
      return;
    }
    _ranOutDialogOpen = true;
    try {
      await showDiamondsRanOutDialog(
        context,
        onWatchAd: () => bloc.add(const DiscoverVideoCallAdWatched()),
        onDismissed: () => bloc.add(const DiscoverVideoCallDialogDismissed()),
      );
    } finally {
      _ranOutDialogOpen = false;
    }
  }

  /// A Discover / VIP call ended before its last video (or a real call just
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
        onDismissed: () =>
            bloc.add(const DiscoverVideoCallContinueDismissed()),
      );
    } finally {
      _ranOutDialogOpen = false;
    }
  }

  /// Shows / removes the Discover video-call screen. Each call gets a new
  /// screen (and video bloc) for the partner that was tapped.
  void _onDiscoverCallChanged(
    BuildContext context,
    DiscoverVideoCallState state,
  ) {
    final navigator = Navigator.of(context, rootNavigator: true);
    final old = _discoverCallRoute;
    if (old != null) {
      if (old.isActive) navigator.removeRoute(old);
      _discoverCallRoute = null;
    }
    final profile = state.videoCall;
    if (profile == null) return;
    final bloc = context.read<DiscoverVideoCallBloc>();
    final route = PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 350),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, _, _) => VideoCallScreen(
        key: ValueKey('discover-call-${profile.id}'),
        profile: profile,
        videos: state.videos,
        duration: state.videoDuration,
        onEnd: () => bloc.add(const DiscoverVideoCallEnded()),
        onDurationShown: (s) => bloc.add(DiscoverVideoCallDurationShown(s)),
      ),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    );
    _discoverCallRoute = route;
    navigator.push(route);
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

  Future<void> _showRanOutDialog(BuildContext context) async {
    if (_ranOutDialogOpen) return;
    _ranOutDialogOpen = true;
    try {
      final bloc = context.read<IncomingCallBloc>();
      await showDiamondsRanOutDialog(
        context,
        onWatchAd: () => bloc.add(const IncomingCallRewardGranted()),
        onDismissed: () => bloc.add(const IncomingCallRewardDismissed()),
      );
    } finally {
      _ranOutDialogOpen = false;
    }
  }

  /// Accept's `check-eligibility` answer: "Spend" or "Buy Diamonds &
  /// Continue" (either way, same as "Watch Reward Ad", starts the waiting
  /// caller's video call); closing it any other way ends the call like a
  /// declined one, same as the free-call dialog above.
  Future<void> _showEligibilityDialog(
    BuildContext context,
    bool hasEnoughDiamonds,
  ) async {
    if (_ranOutDialogOpen) return;
    _ranOutDialogOpen = true;
    try {
      final bloc = context.read<IncomingCallBloc>();
      await showDiamondsRanOutDialog(
        context,
        hasEnoughDiamonds: hasEnoughDiamonds,
        onSpendDiamonds: () => bloc.add(const IncomingCallDiamondsSpent()),
        onWatchAd: () => bloc.add(const IncomingCallRewardGranted()),
        onDismissed: () => bloc.add(const IncomingCallRewardDismissed()),
      );
    } finally {
      _ranOutDialogOpen = false;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Profile Details (opened from Discover or Favorites) uses the same
    // call flow as the Discover video icon, and the chats already loaded.
    final discoverCalls = context.read<DiscoverVideoCallBloc>();
    final chats = context.read<ChatsBloc>();
    _homeActions.attach(
      this,
      startCall: (partner) {
        if (!discoverCalls.isClosed) {
          discoverCalls.add(DiscoverVideoCallRequested(partner));
        }
      },
      loadedChats: () => chats.state.chats,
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
    if (context.read<StartupPopups>().showPurchaseDialog) {
      await showDiamondPurchaseDialog(context);
      if (!mounted) return;
      // Let the dialog finish closing so the two never overlap.
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (!mounted) return;
      // Closed or bought (Continue): the VIP access dialog follows, unless
      // /users/me says VIP is already unlocked.
      if (!await _vipAlreadyUnlocked()) {
        if (!mounted) return;
        await showVipAccessDialog(context);
        if (!mounted) return;
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      if (!mounted) return;
    }
    if (!context.read<PermissionRepository>().isFlowCompleted) {
      await showPermissionsSheet(context);
    }
    if (!mounted) return;
    // Popups closed: start the incoming-call sequence (first call in 7 s).
    if (context.read<StartupPopups>().incomingCalls) {
      context.read<IncomingCallBloc>().add(const IncomingCallStarted());
    }
    if (context.read<StartupPopups>().messageNotifications) {
      context.read<MessageNotificationBloc>().add(
        const MessageNotificationsStarted(),
      );
    }
  }

  /// Whether `GET /api/users/me` says `isVipUnlock`. Waits briefly for the
  /// answer if it is still loading; no answer (error, slow) counts as locked
  /// so the existing flow runs.
  Future<bool> _vipAlreadyUnlocked() async {
    final profile = context.read<ProfileBloc>();
    var state = profile.state;
    if (state.status == ProfileStatus.loading) {
      state = await profile.stream
          .firstWhere((s) => s.status != ProfileStatus.loading)
          .timeout(const Duration(seconds: 3), onTimeout: () => profile.state);
    }
    return state.vipAccess == VipAccess.unlocked;
  }

  /// Tells the message notifications whether a call is on; a call starting
  /// also removes a message banner that is showing.
  void _onCallActivityChanged(BuildContext context) {
    final active = _callOn(
      context.read<IncomingCallBloc>().state,
      context.read<DiscoverVideoCallBloc>().state,
    );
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
    if (_callOn(
      context.read<IncomingCallBloc>().state,
      context.read<DiscoverVideoCallBloc>().state,
    )) {
      return;
    }
    MessageNotificationBanner.show(
      context,
      partner: partner,
      message: state.message,
    );
  }

  /// Shows / removes the call screen on top of whatever is open, without
  /// touching the rest of the navigation stack.
  void _onCallChanged(BuildContext context, IncomingCallState state) {
    final navigator = Navigator.of(context, rootNavigator: true);
    final old = _callRoute;
    if (old != null) {
      if (old.isActive) navigator.removeRoute(old);
      _callRoute = null;
    }
    // Ringing -> incoming-call screen; accepted -> video call screen (it
    // replaces the ringing one); neither -> nothing on top.
    final ringing = state.call;
    final inCall = state.videoCall;
    if (ringing == null && inCall == null) return;
    final bloc = context.read<IncomingCallBloc>();
    final route = PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 350),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, _, _) => BlocProvider.value(
        value: bloc,
        child: ringing != null
            ? IncomingCallScreen(profile: ringing)
            : VideoCallScreen(
                profile: inCall!,
                videos: state.videos,
                videoIndex: state.videoIndex,
                duration: state.videoDuration,
              ),
      ),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    );
    _callRoute = route;
    navigator.push(route);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _homeActions.detach(this);
    for (final route in [_callRoute, _discoverCallRoute, _realCallRoute]) {
      if (route != null && route.isActive) {
        // Home is going away: do not leave a call screen behind.
        route.navigator?.removeRoute(route);
      }
    }
    // Home is going away (e.g. logout): no message banner left behind.
    MessageNotificationBanner.hide();
    // Logged out or session expired: close the chat socket.
    _chatSocket.disconnect();
    super.dispose();
  }

  static const _navItems = [
    NavItem('Discover', Icons.home_outlined),
    NavItem('Chats', Icons.view_agenda_rounded),
    NavItem('Coins', Icons.diamond_rounded),
    NavItem('Me', Icons.person_outline_rounded),
  ];

  static const _tabs = [
    DiscoverScreen(),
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
          listenWhen: (a, b) => a.tabIndex != b.tabIndex && b.tabIndex == 1,
          listener: (context, _) =>
              context.read<ChatsBloc>().add(const ChatsRefreshed()),
        ),
        BlocListener<IncomingCallBloc, IncomingCallState>(
          listenWhen: (a, b) => a.call != b.call || a.videoCall != b.videoCall,
          listener: _onCallChanged,
        ),
        // An accepted incoming video call ended (End, time up): diamonds,
        // except after the free first call.
        BlocListener<IncomingCallBloc, IncomingCallState>(
          listenWhen: (a, b) =>
              a.videoCall != null && b.videoCall == null && !a.isFreeCall,
          listener: (_, _) => _showPurchaseAfterCall(),
        ),
        // A call's outcome (declined, missed, ended) was saved: reload the
        // chat list so its latest activity shows without pull-to-refresh.
        BlocListener<IncomingCallBloc, IncomingCallState>(
          listenWhen: (a, b) =>
              b.callLogNotice != 0 && b.callLogNotice != a.callLogNotice,
          listener: (context, _) =>
              context.read<ChatsBloc>().add(const ChatsRefreshed()),
        ),
        // Accept refused (daily limit): the ringing screen is gone; explain.
        BlocListener<IncomingCallBloc, IncomingCallState>(
          listenWhen: (a, b) =>
              b.limitNotice != 0 && b.limitNotice != a.limitNotice,
          listener: (context, _) => showCallLimitDialog(context),
        ),
        // Accept refused (free call already used): offer diamonds.
        BlocListener<IncomingCallBloc, IncomingCallState>(
          listenWhen: (a, b) =>
              b.freeCallNotice != 0 && b.freeCallNotice != a.freeCallNotice,
          listener: (context, _) => _showRanOutDialog(context),
        ),
        // Accept's `check-eligibility` answer: Spend/Buy Diamonds or Watch
        // Reward Ad, same dialog as above.
        BlocListener<IncomingCallBloc, IncomingCallState>(
          listenWhen: (a, b) =>
              b.eligibilityNotice != 0 &&
              b.eligibilityNotice != a.eligibilityNotice,
          listener: (context, state) =>
              _showEligibilityDialog(context, state.hasEnoughDiamonds),
        ),
        // Message notifications pause while any call is on.
        BlocListener<IncomingCallBloc, IncomingCallState>(
          listenWhen: (a, b) =>
              (a.isCallActive || a.isPreparing) !=
              (b.isCallActive || b.isPreparing),
          listener: (context, _) => _onCallActivityChanged(context),
        ),
        BlocListener<DiscoverVideoCallBloc, DiscoverVideoCallState>(
          listenWhen: (a, b) => a.isCallActive != b.isCallActive,
          listener: (context, _) => _onCallActivityChanged(context),
        ),
        BlocListener<MessageNotificationBloc, MessageNotificationState>(
          listenWhen: (a, b) => b.notice != 0 && b.notice != a.notice,
          listener: _showMessageNotification,
        ),
        // A Discover video call started / ended: incoming calls wait for it.
        BlocListener<DiscoverVideoCallBloc, DiscoverVideoCallState>(
          listenWhen: (a, b) => a.isCallActive != b.isCallActive,
          listener: (context, state) => context.read<IncomingCallBloc>().add(
            IncomingCallOtherCallChanged(active: state.isCallActive),
          ),
        ),
        // The videos API said `real`: start the real (Agora) call.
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
        // A VIP real call went unanswered for 10 s: the fallback video API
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
          listener: (context, _) => context.read<RealCallBloc>().add(
            const RealCallCancelSilently(),
          ),
        ),
        // Real call over (declined, no answer, ended, failed): say how, and
        // refresh the diamond balance (the server billed the call).
        BlocListener<RealCallBloc, RealCallState>(
          listenWhen: (a, b) => b.endNotice != a.endNotice,
          listener: (context, state) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(state.endMessage ?? ''),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            context.read<DiamondBloc>().add(const DiamondBalanceRequested());
          },
        ),
        // A diamond purchase went through (a VIP pack unlocks VIP on the
        // server): read /users/me again, quietly.
        BlocListener<DiamondBloc, DiamondState>(
          listenWhen: (a, b) =>
              b.notice != null && b.notice != a.notice && !b.notice!.isError,
          listener: (context, _) => context.read<ProfileBloc>().add(
            const ProfileLoaded(silent: true),
          ),
        ),
        // A VIP partner was tapped while VIP is locked (any screen).
        BlocListener<DiscoverVideoCallBloc, DiscoverVideoCallState>(
          listenWhen: (a, b) =>
              b.vipLockedNotice != 0 && b.vipLockedNotice != a.vipLockedNotice,
          listener: (context, _) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                const SnackBar(
                  content: Text(AppStrings.vipLocked),
                  behavior: SnackBarBehavior.floating,
                ),
              );
          },
        ),
        // Discover video icon: call screen on / off.
        BlocListener<DiscoverVideoCallBloc, DiscoverVideoCallState>(
          listenWhen: (a, b) => a.videoCall != b.videoCall,
          listener: _onDiscoverCallChanged,
        ),
        // Discover video icon after the free video: offer the ad.
        BlocListener<DiscoverVideoCallBloc, DiscoverVideoCallState>(
          listenWhen: (a, b) =>
              b.accessNotice != 0 && b.accessNotice != a.accessNotice,
          listener: (context, _) => _showDiscoverRanOutDialog(context),
        ),
        // Discover video icon, partner has no video: "The Host is Busy".
        BlocListener<DiscoverVideoCallBloc, DiscoverVideoCallState>(
          listenWhen: (a, b) =>
              b.busyNotice != 0 && b.busyNotice != a.busyNotice,
          listener: (context, _) => _showHostBusy(context),
        ),
        // Incoming call accepted, but the caller has no video (or its 3rd
        // and last call just ended): no call screen, "The Host is Busy"
        // instead. This bloc only ever rings Exclusive partners, so the UI
        // also hides this one with a fresh Discover list.
        BlocListener<IncomingCallBloc, IncomingCallState>(
          listenWhen: (a, b) =>
              b.hostBusyNotice != 0 && b.hostBusyNotice != a.hostBusyNotice,
          listener: (context, _) => _showHostBusy(context),
        ),
        BlocListener<IncomingCallBloc, IncomingCallState>(
          listenWhen: (a, b) =>
              b.hostBusyNotice != 0 && b.hostBusyNotice != a.hostBusyNotice,
          listener: (context, _) {
            const refresh = DiscoverRefreshed(keepLoaded: true);
            context.read<DiscoverBloc>().add(refresh);
            context.read<VipDiscoverBloc>().add(refresh);
          },
        ),
        // Video icon found no video, or an Exclusive partner's last video
        // just ended: after "The Host is Busy" opens, refresh both Discover
        // lists in the background (first batch only; loaded batches and
        // card videos stay). Never for a VIP partner (it stays visible).
        BlocListener<DiscoverVideoCallBloc, DiscoverVideoCallState>(
          listenWhen: (a, b) =>
              b.discoverRefreshNotice != 0 &&
              b.discoverRefreshNotice != a.discoverRefreshNotice,
          listener: (context, _) {
            const refresh = DiscoverRefreshed(keepLoaded: true);
            context.read<DiscoverBloc>().add(refresh);
            context.read<VipDiscoverBloc>().add(refresh);
          },
        ),
        // A Discover / VIP call ended before its last video (or a real call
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
