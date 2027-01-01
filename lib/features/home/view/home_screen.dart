import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app.dart';
import '../../../core/analytics/analytics_service.dart';
import '../../../core/facebook/facebook_events.dart';
import '../../../core/call/real_call_engine.dart';
import '../../../core/config/force_update_service.dart';
import '../../../core/config/startup_popups.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/network/chat_log.dart';
import '../../../core/network/chat_socket_service.dart';
import '../../../core/network/token_manager.dart';
import '../../../core/notifications/message_notification_service.dart';
import '../../../core/notifications/onesignal_push_service.dart';
import '../../../core/permissions/permission_service.dart';
import '../../../core/router/app_router.dart';
import '../../../core/router/popup_route_observer.dart';
import '../../../core/widgets/app_bottom_nav.dart';
import '../../../data/models/chat_message.dart';
import '../../../data/models/chat_preview.dart';
import '../../../data/models/profile_model.dart';
import '../../../data/repositories/chat_repository.dart';
import '../../../data/repositories/diamond_repository.dart';
import '../../../data/repositories/discover_repository.dart';
import '../../../data/repositories/free_call_repository.dart';
import '../../../data/repositories/permission_repository.dart';
import '../../../data/repositories/profile_repository.dart';
import '../../../data/repositories/real_call_repository.dart';
import '../../../data/repositories/safety_repository.dart';
import '../../chat_details/open_partner_chat.dart';
import '../../chats/bloc/chats_bloc.dart';
import '../../chats/view/chats_screen.dart';
import '../../discover/bloc/discover_bloc.dart';
import '../../discover/bloc/discover_video_call_bloc.dart';
import '../../discover/view/discover_screen.dart';
import '../../discover/view/discover_spotlight_tour.dart';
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
import '../../../core/payments/google_play_payments.dart';
import '../../../core/payments/payment_checkout.dart';
import '../../wallet/bloc/diamond_bloc.dart';
import '../../wallet/view/wallet_screen.dart';
import '../bloc/home_bloc.dart';
import '../home_actions.dart';
import 'exit_app_dialog.dart';
import 'home_tab_stack.dart';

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
          create: (ctx) => ChatsBloc(
            repository: ctx.read<ChatRepository>(),
            blockChanges: ctx.read<SafetyRepository>().blockChanges,
          )..add(const ChatsLoaded()),
        ),
        // Video calls from a Discover card's video icon.
        BlocProvider(
          create: (ctx) => DiscoverVideoCallBloc(
            repository: ctx.read<DiscoverRepository>(),
            freeCall: ctx.read<FreeCallRepository>(),
            userId: () => ctx.read<TokenManager>().userId,
          ),
        ),
        // Diamond balance and packs of the Coins tab, shared with the
        // Discover header chip. (Moved up from WalletScreen unchanged; Home
        // is only built after login, so the token is already stored.)
        BlocProvider(
          create: (ctx) =>
              DiamondBloc(
                  repository: ctx.read<DiamondRepository>(),
                  checkout: ctx.read<PaymentCheckout>(),
                  play: ctx.read<PlayPayments?>(),
                )
                ..add(const DiamondBalanceRequested())
                ..add(const DiamondPackagesRequested()),
        ),
        // Real (Agora) video calls with partners who are real and free.
        BlocProvider(
          create: (ctx) {
            final discoverCalls = ctx.read<DiscoverVideoCallBloc>();
            final diamonds = ctx.read<DiamondBloc>();
            return RealCallBloc(
              repository: ctx.read<RealCallRepository>(),
              engine: ctx.read<RealCallEngine>(),
              permissions: PermissionService(),
              freeCall: ctx.read<FreeCallRepository>(),
              // A video call is on/being fetched, or a payment is in progress:
              // decline incoming calls.
              isOtherCallActive: () =>
                  discoverCalls.state.videoCall != null ||
                  discoverCalls.state.checkingProfile != null ||
                  RazorpayPaymentCheckout.isCheckoutOpen ||
                  diamonds.state.isPurchasing,
              currentDiamondBalance: () {
                final s = diamonds.state;
                return s.balanceStatus == DiamondBalanceStatus.success
                    ? s.balance
                    : null;
              },
              onDiamondBalanceUpdated: (balance) {
                if (!diamonds.isClosed) {
                  diamonds.add(DiamondBalanceUpdated(balance));
                }
              },
              onBalanceRefreshRequested: () {
                if (!diamonds.isClosed) {
                  diamonds.add(const DiamondBalanceRequested(silent: true));
                }
              },
            );
          },
        ),
        BlocProvider(
          create: (ctx) => ProfileBloc(
            repository: ctx.read<ProfileRepository>(),
            safetyRepository: ctx.read<SafetyRepository>(),
          )..add(const ProfileLoaded()),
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
                            avatar: partner.avatarImageUrl ?? '',
                            rootNavigator: true,
                            replaceExistingChat: true,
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
  bool _openingIncomingCallChat = false;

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
  bool _checkingIncomingRecordedCall = false;
  Timer? _backgroundCallEndTimer;

  /// The start-up pop-ups (diamonds, permissions) and the tour are over.
  bool _startupDone = false;

  bool get _onDiscoverScreen =>
      context.read<HomeBloc>().state.tabIndex == 0 &&
      (_homeRoute?.isCurrent ?? true);

  /// Automatic incoming calls: the first 7 s after the start-up pop-ups and
  /// the tour are over, then one 10 s after every call has ended, on any
  /// screen but Reels. They wait while a pop-up is open, another call is on
  /// or the app is in the background.
  void _syncRecordedCalls() {
    if (!mounted || !context.read<StartupPopups>().recordedCalls) return;
    _recordedCallsAllowed ? _recordedCalls.start() : _recordedCalls.cancel();
  }

  bool get _recordedCallsAllowed =>
      _startupDone &&
      _appActive &&
      !PopupRouteObserver.isOpen.value &&
      !DiscoverSpotlightTour.isShowing &&
      _incomingRoute == null &&
      !_checkingIncomingRecordedCall &&
      !RazorpayPaymentCheckout.isCheckoutOpen &&
      !DiamondBloc.isAnyPurchasing.value &&
      !context.read<DiamondBloc>().state.isPurchasing &&
      _noCallGoingOn &&
      _recordedCallers.isNotEmpty;

  /// Who can call: online partners of the Discover list who are not real.
  List<ProfileModel> get _recordedCallers {
    final discover = context.read<DiscoverBloc>().state;
    if (discover.status != DiscoverStatus.success) return const [];
    final seen = <String>{};
    return [
      for (final p in discover.profiles)
        if (!p.isReal && p.isOnline && p.id.isNotEmpty && seen.add(p.id)) p,
    ];
  }

  /// No other call may be ringing, being set up or on.
  bool get _noCallGoingOn =>
      !context.read<DiscoverVideoCallBloc>().state.isCallActive &&
      !context.read<RealCallBloc>().state.isCallActive;

  /// Who rang already; nobody rings twice before everyone else has.
  final Set<String> _rang = {};
  String? _lastCalledPartnerId;

  /// Picks an online partner different from [current] (falling back to
  /// [current] only if no other online partner is available).
  ProfileModel _nextDifferentPartner(ProfileModel current) {
    _lastCalledPartnerId = current.id;
    _rang.add(current.id);
    final profiles = context.read<DiscoverBloc>().state.profiles;
    final others = [
      for (final p in profiles)
        if (p.isOnline && p.id.isNotEmpty && p.id != current.id) p,
    ];
    if (others.isEmpty) return current;
    final unseen = [
      for (final p in others)
        if (!_rang.contains(p.id)) p,
    ];
    final pool = unseen.isNotEmpty ? unseen : others;
    final picked = pool[_random.nextInt(pool.length)];
    _rang.add(picked.id);
    _lastCalledPartnerId = picked.id;
    return picked;
  }

  /// A call is due: a random partner rings over whichever screen is showing.
  bool _ringRecordedCall() {
    if (!mounted ||
        !_recordedCallsAllowed ||
        RazorpayPaymentCheckout.isCheckoutOpen) {
      return false;
    }
    var partners = [
      for (final p in _recordedCallers)
        if (!_rang.contains(p.id) && p.id != _lastCalledPartnerId) p,
    ];
    if (partners.isEmpty) {
      _rang.clear();
      partners = [
        for (final p in _recordedCallers)
          if (p.id != _lastCalledPartnerId) p,
      ];
      if (partners.isEmpty) partners = _recordedCallers;
    }
    final partner = partners[_random.nextInt(partners.length)];
    _rang.add(partner.id);
    _lastCalledPartnerId = partner.id;
    _recordedCalls.cancel();
    MessageNotificationBanner.hide();
    late final Route<void> route;
    route = PageRouteBuilder<void>(
      settings: const RouteSettings(name: '/incoming-recorded-call'),
      transitionDuration: const Duration(milliseconds: 350),
      pageBuilder: (_, _, _) => IncomingRecordedCallScreen(
        profile: partner,
        previewVideoUrl: context.read<StartupPopups>().profileVideo
            ? partner.videoUrl
            : null,
        onAccept: () => _acceptRecordedCall(route, partner),
        onDecline: () {
          if (_dismissRecordedCall(route)) {
            AnalyticsService.instance.logEvent(
              AnalyticsEvents.callDeclined,
              {'source': 'incoming_recorded'},
            );
            FacebookEvents.instance.callEvent(
              FbEvent.callRejected,
              partnerId: partner.id,
              callType: 'recorded',
            );
            unawaited(
              _recordIncomingOutcome(partner, CallOutcomeStatus.declined),
            );
            unawaited(_openPartnerChatWithFakeMessage(partner));
          }
        },
        onTimeout: () {
          if (_dismissRecordedCall(route)) {
            unawaited(
              _recordIncomingOutcome(partner, CallOutcomeStatus.missed),
            );
          }
        },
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

  /// An answered or cut automatic call is over: the partner's message
  /// arrives in Messages (and returns the saved conversation ID, if any).
  Future<String?> _sendAfterCallMessage(ProfileModel partner) async {
    if (!mounted || !_appActive || partner.isReal || partner.id.isEmpty) {
      return null;
    }
    final chatRepo = context.read<ChatRepository>();
    final message = await context
        .read<MessageNotificationBloc>()
        .pickQuickMessage();
    if (message == null || message.trim().isEmpty) return null;
    try {
      final saved = await chatRepo.sendPartnerMessageWithResult(
        partnerId: partner.id,
        message: message,
      );
      ChatLog.log(
        ChatLog.send,
        'after-call message saved partnerId=${partner.id} '
        'conversationId=${saved.conversationId} text="$message"',
      );
      if (!mounted) return saved.conversationId;
      final chats = context.read<ChatsBloc>();
      if (!chats.isClosed) chats.add(const ChatsRefreshed());
      return saved.conversationId;
    } catch (e, stack) {
      ChatLog.failure('after-call message failed', e, stack);
      return null;
    }
  }

  /// The chat with a partner whose call just finished.
  Future<void> _openIncomingCallChat(
    ProfileModel partner, {
    String? conversationId,
    bool showDiamondPurchase = false,
    VoidCallback? onAfterPush,
  }) async {
    if (!mounted || _openingIncomingCallChat || partner.id.isEmpty) return;
    _openingIncomingCallChat = true;
    try {
      await openPartnerChat(
        context,
        partnerId: partner.id,
        name: partner.name,
        avatar: partner.avatarImageUrl ?? '',
        conversationId: conversationId,
        rootNavigator: true,
        replaceExistingChat: true,
        reloadIfSamePartner: true,
        onBeforeNavigate: () {
          if (mounted) {
            context.read<HomeBloc>().add(const HomeTabChanged(2));
          }
        },
        onAfterPush: () {
          onAfterPush?.call();
          if (showDiamondPurchase) _showPurchaseDialogAfterCallCut(partner);
        },
      );
    } finally {
      _openingIncomingCallChat = false;
    }
  }

  void _showPurchaseDialogAfterCallCut(ProfileModel partner) {
    if (!mounted || !_appActive || _ranOutDialogOpen) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_appActive || _ranOutDialogOpen) return;
      final dialogContext = appNavigatorKey.currentContext ?? context;
      if (!dialogContext.mounted) return;
      _ranOutDialogOpen = true;
      final diamonds = context.read<DiamondBloc>();
      final videoCalls = context.read<DiscoverVideoCallBloc>();
      unawaited(
        showDiamondPurchaseDialog(dialogContext)
            .then((balance) {
              if (balance == null) return;
              if (!diamonds.isClosed) {
                diamonds.add(DiamondBalanceUpdated(balance));
                diamonds.add(const DiamondBalanceRequested(silent: true));
              }
              final nextPartner = _nextDifferentPartner(partner);
              if (!videoCalls.isClosed) {
                videoCalls.add(DiscoverVideoCallRequested(nextPartner));
              }
            })
            .whenComplete(() => _ranOutDialogOpen = false),
      );
    });
  }

  /// Sends a fake partner message (when applicable) and redirects to that
  /// partner's chat details screen, then shows the diamond purchase dialog.
  Future<void> _openPartnerChatWithFakeMessage(ProfileModel partner) async {
    if (!mounted || !_appActive || partner.id.isEmpty) return;
    final conversationId = await _sendAfterCallMessage(partner);
    if (!mounted || !_appActive) return;
    await _openIncomingCallChat(
      partner,
      conversationId: conversationId,
      showDiamondPurchase: true,
    );
  }

  /// Offers diamonds once the call screen is gone: the free seconds with
  /// this partner are used up.
  VoidCallback? _offerAfterFreeCall;

  /// The free seconds with [partner] are used up: offers diamonds. Bought:
  /// the call goes on. Closed: Messages opens.
  Future<void> _offerDiamondsAfterFreeCall(
    ProfileModel partner, {
    required bool wasAutomatic,
  }) async {
    if (!mounted || _ranOutDialogOpen) return;
    _ranOutDialogOpen = true;
    int? balance;
    try {
      balance = await showDiamondPurchaseDialog(
        context,
        title: AppStrings.keepTalkingTitle(partner.name),
        subtitle: AppStrings.keepTalkingHint,
      );
    } finally {
      _ranOutDialogOpen = false;
    }
    if (!mounted) return;
    if (balance == null) return _openMessages();
    context.read<DiamondBloc>().add(DiamondBalanceUpdated(balance));
    final nextPartner = _nextDifferentPartner(partner);
    context.read<DiscoverVideoCallBloc>().add(
      wasAutomatic
          ? DiscoverRecordedCallAccepted(nextPartner)
          : DiscoverVideoCallRequested(nextPartner),
    );
  }

  void _openMessages() {
    Navigator.of(context, rootNavigator: true).popUntil((r) => r.isFirst);
    context.read<HomeBloc>().add(const HomeTabChanged(2));
  }

  Future<void> _recordIncomingOutcome(
    ProfileModel partner,
    CallOutcomeStatus status,
  ) async {
    try {
      await context.read<DiscoverRepository>().recordCallOutcome(
        partnerId: partner.id,
        status: status,
        initiatedBy: CallerRole.partner,
      );
      if (!mounted) return;
      final chats = context.read<ChatsBloc>();
      if (!chats.isClosed) chats.add(const ChatsRefreshed());
    } catch (e, stack) {
      ChatLog.failure('record call outcome failed', e, stack);
    }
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
    final freeCall = context.read<FreeCallRepository>();
    final profileBloc = context.read<ProfileBloc>();
    final profileUser = profileBloc.state.user;
    final hasFreeCall =
        !freeCall.isFreeCallUsed &&
        (freeCall.hasAvailableFreeCall ||
            (profileUser?.freeCallAvailable ?? false));
    try {
      if (hasFreeCall) {
        if (!mounted || !_noCallGoingOn) return;
        discoverCalls.add(
          DiscoverRecordedCallAccepted(partner, isFreeCall: true),
        );
        return;
      }
      int? knownBalance;
      var navigatedToChat = false;
      while (true) {
        if (!mounted || !_noCallGoingOn) return;
        ({bool eligible, bool isFreeCall}) checkResult;
        try {
          checkResult = await _checkIncomingCallEligibility(
            partner,
            knownBalance: knownBalance,
          );
        } catch (_) {
          if (mounted) _showConnectionError(context);
          return;
        }
        if (!mounted || !_noCallGoingOn) return;
        if (checkResult.eligible) {
          if (!discoverCalls.isClosed) {
            discoverCalls.add(
              DiscoverRecordedCallAccepted(
                partner,
                isFreeCall: checkResult.isFreeCall,
              ),
            );
          }
          return;
        }
        if (!navigatedToChat) {
          navigatedToChat = true;
          final conversationId = await _sendAfterCallMessage(partner);
          if (!mounted) return;
          final pushed = Completer<void>();
          unawaited(
            _openIncomingCallChat(
              partner,
              conversationId: conversationId,
              onAfterPush: () {
                if (!pushed.isCompleted) pushed.complete();
              },
            ).whenComplete(() {
              if (!pushed.isCompleted) pushed.complete();
            }),
          );
          await pushed.future;
          if (!mounted) return;
        }
        final balance = knownBalance ?? await _currentDiamondBalance();
        if (!mounted) return;
        final dialogContext = appNavigatorKey.currentContext ?? context;
        if (!dialogContext.mounted) return;
        final req = partner.callDiamonds;
        final purchasedBalance = await showDiamondPurchaseDialog(
          dialogContext,
          subtitle: req != null && req > 0
              ? 'Your balance: $balance diamonds · Required: $req diamonds'
              : 'Your balance: $balance diamonds',
        );
        if (!mounted) return;
        if (purchasedBalance == null) return;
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
  /// accepting an incoming call, allowing 0-diamond first free calls when the
  /// backend reports `freeCallAvailable == true`.
  Future<({bool eligible, bool isFreeCall})> _checkIncomingCallEligibility(
    ProfileModel partner, {
    int? knownBalance,
  }) async {
    final balance = knownBalance ?? await _currentDiamondBalance();
    if (!mounted) return (eligible: false, isFreeCall: false);
    final result = await context
        .read<DiscoverRepository>()
        .checkCallEligibility(partner.id);
    if (result.freeCallAvailable) {
      return (eligible: result.hasEnoughDiamonds, isFreeCall: true);
    }
    if (balance <= 0) return (eligible: false, isFreeCall: false);
    final required = partner.callDiamonds;
    if (required != null && balance < required) {
      return (eligible: false, isFreeCall: false);
    }
    return (eligible: result.hasEnoughDiamonds, isFreeCall: false);
  }

  /// A fallback video call whose stream never started (or 403/404/409 error).
  void _showConnectionError(BuildContext context, [String? message]) {
    final text = (message != null && message.trim().isNotEmpty)
        ? message.trim()
        : AppStrings.videoCallConnectionFailed;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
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
    int? requiredDiamonds,
  ]) async {
    final bloc = context.read<DiscoverVideoCallBloc>();
    if (_ranOutDialogOpen) {
      bloc.add(const DiscoverVideoCallDialogDismissed());
      return;
    }
    int? currentBalance;
    try {
      currentBalance = context.read<DiamondBloc>().state.balance;
    } catch (_) {}
    _ranOutDialogOpen = true;
    try {
      await showDiamondsRanOutDialog(
        context,
        hasEnoughDiamonds: hasEnoughDiamonds,
        currentBalance: currentBalance,
        requiredDiamonds: requiredDiamonds,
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
    bool hasEnoughDiamonds, [
    int? requiredDiamonds,
  ]) async {
    final bloc = context.read<DiscoverVideoCallBloc>();
    if (_ranOutDialogOpen) {
      bloc.add(const DiscoverVideoCallContinueDismissed());
      return;
    }
    int? currentBalance;
    try {
      currentBalance = context.read<DiamondBloc>().state.balance;
    } catch (_) {}
    _ranOutDialogOpen = true;
    try {
      await showDiamondsRanOutDialog(
        context,
        hasEnoughDiamonds: hasEnoughDiamonds,
        currentBalance: currentBalance,
        requiredDiamonds: requiredDiamonds,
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
        if (old.isActive) {
          // Dismiss any stacked in-call dialogs (Low-Diamond / Continue /
          // Purchase) before removing the call screen route itself, unless a
          // fallback VideoCallScreen is already pushed on top.
          if (_videoCallRoute == null) {
            navigator.popUntil((r) => r == old || r.isFirst);
          }
          if (old.isActive) navigator.removeRoute(old);
        }
        _realCallRoute = null;
      }
      context.read<DiscoverVideoCallBloc>().add(
        DiscoverRealCallFinished(
          wasActive: state.lastCallWasActive && !state.suppressPostCallContinue,
        ),
      );
      _syncRecordedCalls();
      return;
    }
    if (old != null && old.isActive) return;
    final bloc = context.read<RealCallBloc>();
    final engine = context.read<RealCallEngine>();
    final route = PageRouteBuilder<void>(
      settings: const RouteSettings(name: '/real-call'),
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
    if (old != null) {
      if (old.isActive) {
        navigator.popUntil((r) => r == old || r.isFirst);
        if (old.isActive) navigator.removeRoute(old);
      }
    }
    _videoCallRoute = null;
    
    final profile = state.videoCall;
    final offer = _offerAfterFreeCall;
    _offerAfterFreeCall = null;
    if (profile == null) {
      offer?.call();
      _syncRecordedCalls();
      return;
    }
    _dismissRecordedCall(null, false);
    
    MessageNotificationBanner.hide();
    final bloc = context.read<DiscoverVideoCallBloc>();
    final diamonds = context.read<DiamondBloc>();
    final profileBloc = context.read<ProfileBloc>();
    final freeCall = context.read<FreeCallRepository>();
    final wasFreeCall = state.isFreeCall;
    final wasIncomingRecordedCall = state.isAutomaticRecordedCall;
    void send(DiscoverVideoCallEvent event) {
      if (!bloc.isClosed) bloc.add(event);
    }

    var allVideosWatched = false;
    void freeTimeOver() {
      _offerAfterFreeCall = () => unawaited(
        _offerDiamondsAfterFreeCall(
          profile,
          wasAutomatic: wasIncomingRecordedCall,
        ),
      );
      send(DiscoverVideoCallEnded(allVideosWatched: allVideosWatched));
      _refreshFreeCalls(profileBloc);
      if (wasIncomingRecordedCall) unawaited(_sendAfterCallMessage(profile));
    }

    final route = PageRouteBuilder<void>(
      settings: const RouteSettings(name: '/video-call'),
      opaque: true,
      transitionDuration: const Duration(milliseconds: 350),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, _, _) => VideoCallScreen(
        profile: profile,
        initialToken: state.videoCallToken,
        initiatedBy: state.isAutomaticRecordedCall
            ? CallerRole.partner
            : CallerRole.user,
        isFreeCall: state.isFreeCall,
        onFreeTimeOver: freeTimeOver,
        onAllVideosWatched: () => allVideosWatched = true,
        onNoUnwatchedVideos: () => send(
          const DiscoverVideoCallPlaybackFailed(noUnwatchedVideos: true),
        ),
        onInsufficientDiamonds: () {
          if (wasFreeCall) {
            // The server has no free call left for this user.
            unawaited(freeCall.clearEligibility());
            freeTimeOver();
            return;
          }
          send(
            const DiscoverVideoCallPlaybackFailed(insufficientDiamonds: true),
          );
        },
        onPlaybackError: (msg) =>
            send(DiscoverVideoCallPlaybackFailed(errorMessage: msg)),
        onEnd: () {
          send(DiscoverVideoCallEnded(allVideosWatched: allVideosWatched));
          if (!diamonds.isClosed) {
            diamonds.add(const DiamondBalanceRequested(silent: true));
          }
          if (wasFreeCall) _refreshFreeCalls(profileBloc);
          unawaited(_openPartnerChatWithFakeMessage(profile));
        },
        onServerEnded: (reason, seconds) {
          if (reason == 'out_of_diamonds' && wasFreeCall) {
            freeTimeOver();
            return;
          }
          final noVideosEnded = reason == 'no_videos';
          send(
            DiscoverVideoCallEnded(
              allVideosWatched: allVideosWatched || noVideosEnded,
            ),
          );
          if (!diamonds.isClosed) {
            diamonds.add(const DiamondBalanceRequested(silent: true));
          }
          if (noVideosEnded) {
            if (mounted) {
              unawaited(
                showPartnerBusyDialog(
                  this.context,
                  partnerName: profile.name,
                  avatarUrl: profile.imageUrl,
                  isNoVideos: true,
                ).whenComplete(() {
                  if (wasIncomingRecordedCall) {
                    unawaited(_sendAfterCallMessage(profile));
                  }
                  _showPurchaseDialogAfterCallCut(profile);
                }),
              );
            }
            return;
          }
          if (!mounted) return;
          _showCallEndedSnackBar(
            this.context,
            _endedMessage(reason, seconds),
            profile,
          );
          if (wasIncomingRecordedCall) {
            unawaited(_sendAfterCallMessage(profile));
          }
          _showPurchaseDialogAfterCallCut(profile);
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
    PopupRouteObserver.isOpen.addListener(_syncRecordedCalls);
    DiamondBloc.isAnyPurchasing.addListener(_syncRecordedCalls);
    DiscoverSpotlightTour.visible.addListener(_syncRecordedCalls);

    // Profile Details (opened from Discover or Favorites) uses the same
    // call flow as the Discover video icon, and the chats already loaded.
    final discoverCalls = context.read<DiscoverVideoCallBloc>();
    final chats = context.read<ChatsBloc>();
    final discover = context.read<DiscoverBloc>();
    final reels = context.read<ReelsBloc>();
    final diamonds = context.read<DiamondBloc>();
    _homeActions.attach(
      this,
      startCall: (partner) {
        if (!discoverCalls.isClosed) {
          discoverCalls.add(DiscoverVideoCallRequested(partner));
        }
      },
      loadedChats: () => chats.state.chats,
      partnerBlocked: (partnerId) {
        if (!discover.isClosed) {
          discover.add(DiscoverPartnerBlocked(partnerId));
          discover.add(const DiscoverRefreshed(keepLoaded: true));
        }
        if (!reels.isClosed && reels.state.status == ReelsStatus.success) {
          reels.add(const ReelsRefreshed());
        }
        if (!chats.isClosed && chats.state.status == ChatsStatus.success) {
          chats.add(const ChatsRefreshed());
        }
      },
      partnerUnblocked: (partnerId) {
        if (!discover.isClosed) {
          discover.add(const DiscoverRefreshed(keepLoaded: true));
        }
        if (!reels.isClosed && reels.state.status == ReelsStatus.success) {
          reels.add(const ReelsRefreshed());
        }
        if (!chats.isClosed && chats.state.status == ChatsStatus.success) {
          chats.add(const ChatsRefreshed());
        }
      },
      updateDiamondBalance: (balance) {
        if (!diamonds.isClosed) {
          diamonds.add(DiamondBalanceUpdated(balance));
        }
      },
    );
    // Analytics: internal user id + guest / registered, never e-mail or phone.
    final tokens = context.read<TokenManager>();
    AnalyticsService.instance.setUser(
      userId: tokens.userId,
      isGuest: tokens.isGuest,
    );
    OneSignalPushService.instance.login(tokens.userId);
    OneSignalPushService.instance.attachChatTapHandler(_openPushConversation);
    OneSignalPushService.instance.attachForegroundHandler(
      _onOneSignalForegroundMessage,
    );
    // Real-time chat for as long as the user is logged in (Home is open).
    _chatSocket = context.read<ChatSocketService>()..connect();
    _incomingChatSub = context.read<ChatRepository>().incomingMessages.listen(
      _onSocketIncomingMessage,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _showStartupPopups());
  }

  late final ChatSocketService _chatSocket;
  StreamSubscription<IncomingChatMessage>? _incomingChatSub;

  /// Runs again whenever another screen or dialog covers or uncovers Home.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    ModalRoute.isCurrentOf(context);
    _homeRoute = ModalRoute.of(context);
    _syncRecordedCalls();
  }

  void _endActiveCallsForBackground({required bool isDetached}) {
    _dismissRecordedCall();
    final realCalls = context.read<RealCallBloc>();
    if (!realCalls.isClosed && realCalls.state.isCallActive) {
      final allowAutoEnd =
          isDetached ||
          (!realCalls.isRequestingPermissions &&
              !RazorpayPaymentCheckout.isCheckoutOpen);
      if (allowAutoEnd) {
        if (realCalls.state.status == RealCallStatus.incoming) {
          realCalls.add(const RealCallDeclinePressed());
        } else {
          realCalls.add(const RealCallEndPressed());
        }
      }
    }
  }

  /// Background: end active calls only on real `paused` (> 600 ms debounce)
  /// or `detached` (so no extra diamonds are billed and brief transitions
  /// never cut a live call), drop ringing calls, and move message
  /// notifications to the device's scheduler; foreground: resume in-app
  /// banner & sync balance.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final bloc = context.read<MessageNotificationBloc>();
    switch (state) {
      case AppLifecycleState.hidden:
        _appActive = false;
        _dismissRecordedCall();
        _syncRecordedCalls();
        MessageNotificationBanner.hide();
        bloc.add(const MessageNotificationsAppBackgrounded());
      case AppLifecycleState.paused:
        _appActive = false;
        _dismissRecordedCall();
        _backgroundCallEndTimer?.cancel();
        _backgroundCallEndTimer = Timer(const Duration(milliseconds: 600), () {
          if (!mounted || _appActive) return;
          if (WidgetsBinding.instance.lifecycleState !=
              AppLifecycleState.paused) {
            return;
          }
          _endActiveCallsForBackground(isDetached: false);
        });
        _syncRecordedCalls();
        MessageNotificationBanner.hide();
        bloc.add(const MessageNotificationsAppBackgrounded());
      case AppLifecycleState.resumed:
        _appActive = true;
        _backgroundCallEndTimer?.cancel();
        _backgroundCallEndTimer = null;
        _syncRecordedCalls();
        bloc.add(const MessageNotificationsAppResumed());
        // The OS may have dropped the socket in the background.
        _chatSocket.connect();
        final diamonds = context.read<DiamondBloc>();
        if (!diamonds.isClosed) {
          diamonds.add(const DiamondBalanceRequested(silent: true));
        }
        unawaited(ForceUpdateService.instance.checkAndShow(context));
      case AppLifecycleState.detached:
        _backgroundCallEndTimer?.cancel();
        _backgroundCallEndTimer = null;
        _endActiveCallsForBackground(isDetached: true);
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
    final forced = await ForceUpdateService.instance.checkAndShow(context);
    if (forced || !mounted) return;
    final showPurchase =
        context.read<StartupPopups>().showPurchaseDialog &&
        await _diamondBalanceIsZero();
    if (!mounted) return;
    if (showPurchase) {
      final diamonds = context.read<DiamondBloc>();
      final purchasedBalance = await showDiamondPurchaseDialog(context);
      if (!mounted) return;
      if (purchasedBalance != null && !diamonds.isClosed) {
        diamonds.add(DiamondBalanceUpdated(purchasedBalance));
        diamonds.add(const DiamondBalanceRequested(silent: true));
      }
      // Let the dialog finish closing before the next popup.
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (!mounted) return;
    }
    if (!context.read<PermissionRepository>().isFlowCompleted) {
      await showPermissionsSheet(context);
    }
    if (!mounted) return;
    unawaited(OneSignalPushService.instance.requestPermission());
    if (context.read<StartupPopups>().messageNotifications) {
      context.read<MessageNotificationBloc>().add(
        const MessageNotificationsStarted(),
      );
    }
    await DiscoverSpotlightTour.onStartupPopupsFinished(
      context,
      canShow: () =>
          mounted &&
          _appActive &&
          _onDiscoverScreen &&
          _noCallGoingOn &&
          _incomingRoute == null,
    );
    _startupDone = true;
    _syncRecordedCalls();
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
    if (active) {
      MessageNotificationBanner.hide();
      DiscoverSpotlightTour.dismiss();
    }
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

  /// A free call was used: asks the server whether another one is left.
  void _refreshFreeCalls(ProfileBloc profileBloc) {
    if (!profileBloc.isClosed) {
      profileBloc.add(const ProfileLoaded(silent: true));
    }
  }

  /// Real-time / automatic incoming calls setup continues below...
  Future<void> _openNotificationChat(ProfileModel partner) async {
    if (!mounted || _openingNotificationChat || partner.id.isEmpty) return;
    _openingNotificationChat = true;
    try {
      await openPartnerChat(
        context,
        partnerId: partner.id,
        name: partner.name,
        avatar: partner.avatarImageUrl ?? '',
        rootNavigator: true,
        replaceExistingChat: true,
        onBeforeNavigate: () {
          if (mounted) {
            context.read<HomeBloc>().add(const HomeTabChanged(2));
          }
        },
      );
    } finally {
      _openingNotificationChat = false;
    }
  }

  Future<void> _openPushConversation(String conversationId) async {
    if (!mounted || _openingNotificationChat || conversationId.isEmpty) return;
    _openingNotificationChat = true;
    try {
      final chatsBloc = context.read<ChatsBloc>();
      final chatRepo = context.read<ChatRepository>();
      ChatPreview? found;
      for (final chat in chatsBloc.state.chats) {
        if (chat.id == conversationId) {
          found = chat;
          break;
        }
      }
      if (found == null) {
        try {
          found = await chatRepo.findChatById(conversationId);
        } catch (e, stack) {
          ChatLog.failure('opening push chat $conversationId failed', e, stack);
        }
      }
      if (!mounted) return;
      final target =
          found ??
          ChatPreview(
            id: conversationId,
            partnerId: '',
            name: '',
            avatar: '',
            message: '',
            time: '',
            unread: 0,
          );
      final navigator = Navigator.of(context, rootNavigator: true);
      Route<dynamic>? topRoute;
      navigator.popUntil((route) {
        topRoute = route;
        return true;
      });
      final topArgs = topRoute?.settings.arguments;
      if (topRoute?.settings.name == AppRoutes.chatDetails &&
          topArgs is ChatPreview &&
          (topArgs.id == conversationId ||
              (target.partnerId.isNotEmpty &&
                  topArgs.partnerId == target.partnerId))) {
        return;
      }
      context.read<HomeBloc>().add(const HomeTabChanged(2));
      await navigator.pushNamedAndRemoveUntil(
        AppRoutes.chatDetails,
        (route) => route.settings.name == AppRoutes.home || route.isFirst,
        arguments: target,
      );
    } finally {
      _openingNotificationChat = false;
    }
  }

  void _onSocketIncomingMessage(IncomingChatMessage incoming) {
    if (!mounted) return;
    if (incoming.message.fromMe || incoming.message.type == ChatMessageType.call) {
      return;
    }
    final body = incoming.message.type == ChatMessageType.image
        ? '📷 Photo'
        : incoming.message.text.trim();
    if (!OneSignalPushService.instance.shouldDisplayMessageNotification(
      conversationId: incoming.conversationId,
      body: body,
      messageId: incoming.message.id,
    )) {
      return;
    }
    unawaited(_showMessageBanner(incoming.conversationId, body: body));
  }

  void _onOneSignalForegroundMessage(PushChatMessage message) {
    unawaited(
      _showMessageBanner(
        message.conversationId,
        name: message.title,
        avatar: message.avatarUrl,
        body: message.body,
      ),
    );
  }

  /// The banner of a new message, always with who it is from: a first
  /// message starts a chat that is not in the loaded list yet, so it is
  /// looked up on the server then.
  Future<void> _showMessageBanner(
    String conversationId, {
    required String body,
    String name = '',
    String? avatar,
  }) async {
    if (!mounted || !_canShowForegroundBanner()) return;
    ChatPreview? chat;
    for (final c in context.read<ChatsBloc>().state.chats) {
      if (c.id == conversationId) chat = c;
    }
    if (chat == null) {
      try {
        chat = await context.read<ChatRepository>().findChatById(
          conversationId,
        );
      } catch (_) {
        // Shown without a photo then.
      }
      if (!mounted || !_canShowForegroundBanner()) return;
    }
    final sender = [
      name.trim(),
      chat?.name.trim() ?? '',
      AppStrings.newMessage,
    ].firstWhere((n) => n.isNotEmpty);
    MessageNotificationBanner.show(
      context,
      partner: ProfileModel(
        id: chat?.partnerId ?? '',
        name: sender,
        avatarUrl: avatar != null && avatar.isNotEmpty
            ? avatar
            : chat?.avatar ?? '',
      ),
      message: body.isNotEmpty ? body : AppStrings.newMessage,
      onTap: () => _openPushConversation(conversationId),
    );
  }

  bool _canShowForegroundBanner() {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
      return false;
    }
    if (!_noCallGoingOn) return false;
    if (_incomingRoute != null) return false;
    return true;
  }

  @override
  void dispose() {
    PopupRouteObserver.isOpen.removeListener(_syncRecordedCalls);
    DiamondBloc.isAnyPurchasing.removeListener(_syncRecordedCalls);
    DiscoverSpotlightTour.visible.removeListener(_syncRecordedCalls);
    DiscoverSpotlightTour.dismiss();
    _incomingChatSub?.cancel();
    _incomingChatSub = null;
    OneSignalPushService.instance.detachForegroundHandler();
    OneSignalPushService.instance.detachChatTapHandler();
    WidgetsBinding.instance.removeObserver(this);
    _backgroundCallEndTimer?.cancel();
    _backgroundCallEndTimer = null;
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
    NavItem('Discover', Icons.explore_outlined, Icons.explore_rounded),
    NavItem(
      'Reels',
      Icons.play_circle_outline_rounded,
      Icons.play_circle_fill_rounded,
    ),
    NavItem(
      'Chats',
      Icons.chat_bubble_outline_rounded,
      Icons.chat_bubble_rounded,
    ),
    NavItem('Balance', Icons.diamond_outlined, Icons.diamond_rounded),
    NavItem('Me', Icons.person_outline_rounded, Icons.person_rounded),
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
        // Automatic incoming calls wait while Reels are showing.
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
            RealCallRequested(state.realCall!, isFreeCall: state.isFreeCall),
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
        // "call ended" message or Continue Call dialog. When /agora-token
        // succeeded, the backend upgraded the same callId — pass `upgraded`
        // so RealCallBloc does NOT emit `call:end` for it.
        BlocListener<DiscoverVideoCallBloc, DiscoverVideoCallState>(
          listenWhen: (a, b) =>
              b.cancelRealCallNotice != 0 &&
              b.cancelRealCallNotice != a.cancelRealCallNotice,
          listener: (context, state) => context.read<RealCallBloc>().add(
            RealCallCancelSilently(upgraded: state.cancelRealCallUpgraded),
          ),
        ),
        // Real call, billed minute by minute: push the new balance from
        // `call:diamonds_deducted` straight into the shared DiamondBloc, so
        // the Coins tab and the Discover header chip update live, with no
        // REST call.
        BlocListener<DiamondBloc, DiamondState>(
          listenWhen: (a, b) => a.isPurchasing != b.isPurchasing,
          listener: (_, _) => _syncRecordedCalls(),
        ),
        BlocListener<RealCallBloc, RealCallState>(
          listenWhen: (a, b) =>
              b.diamondBalance != null && b.diamondBalance != a.diamondBalance,
          listener: (context, state) => context.read<DiamondBloc>().add(
            DiamondBalanceUpdated(state.diamondBalance!),
          ),
        ),
        // Sync server `user.freeCallAvailable` when GET /api/users/me loads,
        // without clearing existing local new-user eligibility on guest/legacy
        // responses or re-granting after device consumption.
        BlocListener<ProfileBloc, ProfileState>(
          listenWhen: (a, b) =>
              b.status == ProfileStatus.success && b.user != null,
          listener: (context, state) {
            final user = state.user!;
            final freeCall = context.read<FreeCallRepository>();
            if (user.hasServerFreeCallFlag && !user.freeCallAvailable) {
              unawaited(freeCall.clearEligibility());
            } else if (user.freeCallAvailable) {
              unawaited(
                freeCall.syncWithServer(
                  freeCallAvailable: true,
                  userId: user.id,
                  isGuest: user.isGuest,
                ),
              );
            }
          },
        ),
        // `call:free_trial_started` consumed the free trial on backend: update
        // local user state and refresh GET /api/users/me silently.
        BlocListener<RealCallBloc, RealCallState>(
          listenWhen: (a, b) =>
              b.freeTrialStartedNotice != 0 &&
              b.freeTrialStartedNotice != a.freeTrialStartedNotice,
          listener: (context, _) =>
              _refreshFreeCalls(context.read<ProfileBloc>()),
        ),
        // An incoming real call (`isReal == true`) finished (declined,
        // missed/timeout, or accepted and ended): open only that partner's
        // chat details, with NO fake message.
        BlocListener<RealCallBloc, RealCallState>(
          listenWhen: (a, b) =>
              b.incomingCallFinishedNotice != 0 &&
              b.incomingCallFinishedNotice != a.incomingCallFinishedNotice &&
              b.lastIncomingProfile != null,
          listener: (context, state) {
            final partner = state.lastIncomingProfile!;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted || !_appActive) return;
              unawaited(
                _openIncomingCallChat(partner, showDiamondPurchase: true),
              );
            });
          },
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
            final freeTrialOutOfDiamonds =
                state.lastEndReason == 'out_of_diamonds' &&
                state.lastEndWasFreeTrial;
            if (freeTrialOutOfDiamonds) {
              _refreshFreeCalls(context.read<ProfileBloc>());
            }
            _showCallEndedSnackBar(
              context,
              state.endMessage ?? '',
              _lastCallPartner,
            );
            context.read<DiamondBloc>().add(
              const DiamondBalanceRequested(silent: true),
            );
            if (freeTrialOutOfDiamonds &&
                context.read<DiscoverVideoCallBloc>().state.realCall == null &&
                !_ranOutDialogOpen) {
              final partner = _lastCallPartner;
              final diamonds = context.read<DiamondBloc>();
              final videoCalls = context.read<DiscoverVideoCallBloc>();
              _ranOutDialogOpen = true;
              showDiamondPurchaseDialog(context)
                  .then((balance) {
                    if (!mounted) return;
                    if (balance == null) {
                      _openMessages();
                    } else if (partner != null) {
                      if (!diamonds.isClosed) {
                        diamonds.add(DiamondBalanceUpdated(balance));
                      }
                      final nextPartner = _nextDifferentPartner(partner);
                      if (!videoCalls.isClosed) {
                        videoCalls.add(DiscoverVideoCallRequested(nextPartner));
                      }
                    }
                  })
                  .whenComplete(() => _ranOutDialogOpen = false);
            } else if (!freeTrialOutOfDiamonds &&
                state.lastEndReason == null &&
                state.lastIncomingProfile == null &&
                _lastCallPartner != null) {
              final partner = _lastCallPartner!;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted || !_appActive) return;
                unawaited(_openPartnerChatWithFakeMessage(partner));
              });
            } else if (!freeTrialOutOfDiamonds &&
                state.lastEndReason != null &&
                state.lastIncomingProfile == null &&
                _lastCallPartner != null &&
                context.read<DiscoverVideoCallBloc>().state.realCall == null) {
              final partner = _lastCallPartner!;
              _showPurchaseDialogAfterCallCut(partner);
            }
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
            avatarUrl: state.lastDialogProfile?.imageUrl,
          ),
        ),
        // Case 2: Partner Online & Cuts Call within 10s (`call:declined`), or
        // `call:start` returned `"No unwatched videos remaining"`.
        BlocListener<RealCallBloc, RealCallState>(
          listenWhen: (a, b) =>
              b.busyDialogNotice != 0 &&
              b.busyDialogNotice != a.busyDialogNotice,
          listener: (context, state) => showPartnerBusyDialog(
            context,
            partnerName: state.lastDialogProfile?.name,
            avatarUrl: state.lastDialogProfile?.imageUrl,
            noDiamondsDeducted: state.lastEndReason != 'no_videos',
            isNoVideos: state.lastEndReason == 'no_videos',
          ),
        ),
        // Case 5 (404 "No unwatched videos remaining"): show Partner is Busy.
        BlocListener<DiscoverVideoCallBloc, DiscoverVideoCallState>(
          listenWhen: (a, b) =>
              b.busyNotice != 0 && b.busyNotice != a.busyNotice,
          listener: (context, state) => showPartnerBusyDialog(
            context,
            partnerName: state.busyPrompt?.name,
            avatarUrl: state.busyPrompt?.imageUrl,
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
          listener: (context, state) => _showDiscoverRanOutDialog(
            context,
            null,
            state.requiredDiamonds,
          ),
        ),
        // A fallback video call could not connect.
        BlocListener<DiscoverVideoCallBloc, DiscoverVideoCallState>(
          listenWhen: (a, b) =>
              b.connectionErrorNotice != 0 &&
              b.connectionErrorNotice != a.connectionErrorNotice,
          listener: (context, state) =>
              _showConnectionError(context, state.connectionErrorMessage),
        ),
        // A Discover call ended before its last video (or a real call
        // ended): offer to continue with the same partner.
        BlocListener<DiscoverVideoCallBloc, DiscoverVideoCallState>(
          listenWhen: (a, b) =>
              b.continueNotice != 0 && b.continueNotice != a.continueNotice,
          listener: (context, state) => _showDiscoverContinueDialog(
            context,
            state.hasEnoughDiamonds,
            state.requiredDiamonds,
          ),
        ),
        // A Discover video call was logged: reload the chat list.
        BlocListener<DiscoverVideoCallBloc, DiscoverVideoCallState>(
          listenWhen: (a, b) =>
              b.callLogNotice != 0 && b.callLogNotice != a.callLogNotice,
          listener: (context, _) =>
              context.read<ChatsBloc>().add(const ChatsRefreshed()),
        ),
      ],
      // Back on a non-Discover tab returns to Discover; Back on Discover asks
      // before closing the app.
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          final homeBloc = context.read<HomeBloc>();
          if (homeBloc.state.tabIndex != 0) {
            homeBloc.add(const HomeTabChanged(0));
            return;
          }
          showExitAppDialog(context);
        },
        child: BlocBuilder<HomeBloc, HomeState>(
          builder: (context, state) => AnnotatedRegion<SystemUiOverlayStyle>(
            // Light status-bar icons over the full-screen Reels videos only.
            value: state.tabIndex == 1
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark,
            child: Scaffold(
              // Pages run behind the floating bottom bar.
              extendBody: true,
              body: HomeTabStack(index: state.tabIndex, children: _tabs),
              bottomNavigationBar: AppBottomNav(
                items: _navItems,
                currentIndex: state.tabIndex,
                dark: state.tabIndex == 1,
                onTap: (i) {
                  if (i == 1) {
                    context.read<ReelsBloc>().add(const ReelsRefreshed());
                  }
                  context.read<HomeBloc>().add(HomeTabChanged(i));
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
