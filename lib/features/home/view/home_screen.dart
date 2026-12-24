import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/notifications/push_notification_service.dart';
import '../../../core/router/app_router.dart';
import '../../../core/services/sound_service.dart';
import '../../../core/widgets/app_bottom_nav.dart';
import '../../../core/widgets/spotlight_tour.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../../data/repositories/chat_repository.dart';
import '../../../data/repositories/partner_repository.dart';
import '../../../data/repositories/wallet_repository.dart';
import '../../call/bloc/call_bloc.dart';
import '../../chats/bloc/chats_bloc.dart';
import '../../chats/view/chats_screen.dart';
import '../../dashboard/bloc/dashboard_bloc.dart';
import '../../dashboard/view/dashboard_screen.dart';
import '../../gift_rewards/bloc/gift_rewards_bloc.dart';
import '../../gift_rewards/view/gift_rewards_screen.dart';
import '../../profile/bloc/profile_bloc.dart';
import '../../profile/view/profile_screen.dart';
import '../../users/bloc/users_bloc.dart';
import '../../users/view/users_screen.dart';
import '../bloc/home_bloc.dart';

enum HomeTab { home, users, chats, rewards, me }

/// Bottom-tab shell. Each tab's bloc lives here so its state survives tab
/// switches.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, this.initialTab = 0});

  final int initialTab;

  static const List<NavItem> _items = [
    NavItem(AppStrings.navHome, Icons.home_outlined, Icons.home_outlined),
    NavItem(
      AppStrings.navUsers,
      Icons.videocam_outlined,
      Icons.videocam_rounded,
    ),
    NavItem(
      AppStrings.navChats,
      Icons.chat_bubble_outline_rounded,
      Icons.chat_bubble_rounded,
    ),
    NavItem(
      AppStrings.navRewards,
      Icons.card_giftcard_outlined,
      Icons.card_giftcard_rounded,
    ),
    NavItem(
      AppStrings.navMe,
      Icons.person_outline_rounded,
      Icons.person_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final partners = context.read<PartnerRepository>();
    final wallet = context.read<WalletRepository>();
    SoundService soundService;
    try {
      soundService = context.read<SoundService>();
    } catch (_) {
      soundService = const PlatformSoundService();
    }
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (_) => HomeBloc(
            initialTab: initialTab.clamp(0, HomeTab.values.length - 1),
          ),
        ),
        BlocProvider(
          create: (ctx) => DashboardBloc(
            repository: partners,
            reconnected: ctx.read<ChatRepository>().reconnected,
            earningsUpdated: Stream<void>.multi((controller) {
              final s1 = wallet.giftReceivedEvents.listen(
                (_) => controller.add(null),
              );
              final s2 = wallet.callEarningEvents.listen(
                (_) => controller.add(null),
              );
              controller.onCancel = () async {
                await s1.cancel();
                await s2.cancel();
              };
            }),
          )..add(const DashboardStarted()),
        ),
        BlocProvider(
          create: (_) =>
              UsersBloc(repository: partners)..add(const UsersStarted()),
        ),
        BlocProvider(
          create: (ctx) => ChatsBloc(
            repository: ctx.read<ChatRepository>(),
            soundService: soundService,
          )..add(const ChatsStarted()),
        ),
        BlocProvider(
          create: (_) => GiftRewardsBloc(
            repository: partners,
            giftReceived: wallet.giftReceivedEvents.map((_) {}),
          )..add(const GiftRewardsStarted()),
        ),
        BlocProvider(
          create: (ctx) => ProfileBloc(
            repository: partners,
            authRepository: ctx.read<AuthRepository>(),
          )..add(const ProfileStarted()),
        ),
      ],
      child: BlocBuilder<HomeBloc, HomeState>(
        builder: (context, state) {
          final uploadingMedia = context.select<ProfileBloc, bool>(
            (b) => b.state.isUploading,
          );
          void selectTab(HomeTab tab) {
            if (uploadingMedia) return;
            context.read<HomeBloc>().add(HomeTabSelected(tab.index));
          }
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.dark,
            child: PopScope(
              // Back on another tab returns to Home before leaving the app,
              // unless a media upload & 18+ check is still running.
              canPop: !uploadingMedia && state.tabIndex == HomeTab.home.index,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop && !uploadingMedia) selectTab(HomeTab.home);
              },
              child: _ChatPushListener(
                child: _HomeTourShell(
                  items: _items,
                  tabIndex: state.tabIndex,
                  uploadingMedia: uploadingMedia,
                  onSelectTab: selectTab,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Hosts the Home shell scaffold and shows a one-time spotlight tooltip tour
/// on the first visit to the Home tab after login.
class _HomeTourShell extends StatefulWidget {
  const _HomeTourShell({
    required this.items,
    required this.tabIndex,
    required this.uploadingMedia,
    required this.onSelectTab,
  });

  final List<NavItem> items;
  final int tabIndex;
  final bool uploadingMedia;
  final void Function(HomeTab tab) onSelectTab;

  @override
  State<_HomeTourShell> createState() => _HomeTourShellState();
}

class _HomeTourShellState extends State<_HomeTourShell> {
  final _onlineToggleKey = GlobalKey();
  final _giftBonusKey = GlobalKey();
  late final List<GlobalKey> _navKeys = [
    for (var i = 0; i < widget.items.length; i++) GlobalKey(),
  ];

  bool _checked = false;
  bool _showTour = false;
  List<SpotlightStep> _activeSteps = const [];
  String? _tourPartnerId;

  void _maybeStartTour(DashboardState dashState) {
    if (_checked ||
        _showTour ||
        dashState.summary == null ||
        widget.tabIndex != HomeTab.home.index) {
      return;
    }
    final auth = context.read<AuthRepository>();
    final partnerId = dashState.profile?.id ?? auth.cachedPartner?.id;
    _checked = true;
    if (auth.hasSeenHomeTour(partnerId)) return;
    _tourPartnerId = partnerId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.tabIndex != HomeTab.home.index) {
        _checked = false;
        return;
      }
      final candidates = <SpotlightStep>[
        SpotlightStep(
          targetKey: _onlineToggleKey,
          title: AppStrings.tourOnlineTitle,
          description: AppStrings.tourOnlineDesc,
          borderRadius: 18,
          padding: const EdgeInsets.all(6),
          scrollIntoView: true,
        ),
        SpotlightStep(
          targetKey: _giftBonusKey,
          title: AppStrings.tourGiftTitle,
          description: AppStrings.tourGiftDesc,
          borderRadius: 22,
          padding: const EdgeInsets.all(6),
          scrollIntoView: true,
        ),
        SpotlightStep(
          targetKey: _navKeys[HomeTab.users.index],
          title: AppStrings.tourUsersTitle,
          description: AppStrings.tourUsersDesc,
          borderRadius: 14,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        ),
        SpotlightStep(
          targetKey: _navKeys[HomeTab.chats.index],
          title: AppStrings.tourChatsTitle,
          description: AppStrings.tourChatsDesc,
          borderRadius: 14,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        ),
        SpotlightStep(
          targetKey: _navKeys[HomeTab.me.index],
          title: AppStrings.tourProfileTitle,
          description: AppStrings.tourProfileDesc,
          borderRadius: 14,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        ),
      ];
      final available = [
        for (final step in candidates)
          if (step.targetKey.currentContext != null) step,
      ];
      if (available.isEmpty) {
        _checked = false;
        return;
      }
      setState(() {
        _activeSteps = available;
        _showTour = true;
      });
    });
  }

  void _finishTour() {
    if (!_showTour) return;
    setState(() => _showTour = false);
    unawaited(context.read<AuthRepository>().markHomeTourSeen(_tourPartnerId));
  }

  @override
  Widget build(BuildContext context) {
    final dashState = context.read<DashboardBloc>().state;
    _maybeStartTour(dashState);
    return BlocListener<DashboardBloc, DashboardState>(
      listenWhen: (p, c) => p.summary == null && c.summary != null,
      listener: (context, state) => _maybeStartTour(state),
      child: Stack(
        children: [
          Scaffold(
            body: IndexedStack(
              index: widget.tabIndex,
              children: [
                DashboardScreen(
                  onlineToggleKey: _onlineToggleKey,
                  giftBonusKey: _giftBonusKey,
                  onOpenRewards: () => widget.onSelectTab(HomeTab.rewards),
                  onOpenUsers: () => widget.onSelectTab(HomeTab.users),
                ),
                const UsersScreen(),
                const ChatsScreen(),
                GiftRewardsScreen(
                  onBack: () => widget.onSelectTab(HomeTab.home),
                ),
                ProfileScreen(
                  onOpenAvailability: () => widget.onSelectTab(HomeTab.home),
                ),
              ],
            ),
            bottomNavigationBar: AppBottomNav(
              items: widget.items,
              itemKeys: _navKeys,
              currentIndex: widget.tabIndex,
              onTap: (i) => widget.onSelectTab(HomeTab.values[i]),
            ),
          ),
          if (_showTour)
            Positioned.fill(
              child: SpotlightTourOverlay(
                steps: _activeSteps,
                onFinish: _finishTour,
              ),
            ),
        ],
      ),
    );
  }
}

/// Opens a conversation when the partner taps a chat push notification,
/// including cold-start taps received before [HomeScreen] mounted.
class _ChatPushListener extends StatefulWidget {
  const _ChatPushListener({required this.child});

  final Widget child;

  @override
  State<_ChatPushListener> createState() => _ChatPushListenerState();
}

class _ChatPushListenerState extends State<_ChatPushListener> {
  StreamSubscription<ChatPushTap>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = PushNotificationService.instance.chatTaps.listen((_) {
      _openPendingChat();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _openPendingChat());
  }

  void _openPendingChat() {
    if (!mounted) return;
    final tap = PushNotificationService.instance.consumePendingChatTap();
    if (tap == null) return;
    final chats = context.read<ChatRepository>();
    if (chats.openConversationId == tap.conversationId) return;
    try {
      if (context.read<CallBloc>().state.phase != CallPhase.idle) return;
    } catch (_) {
      // Widget tests may mount HomeScreen without CallBloc.
    }
    final preview = chats.resolveChatPreview(
      tap.conversationId,
      senderName: tap.senderName,
    );
    Navigator.of(context).pushNamed(AppRoutes.chatDetails, arguments: preview);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
