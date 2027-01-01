import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:video_player/video_player.dart';

import '../../../core/analytics/analytics_service.dart';
import '../../../core/facebook/facebook_events.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/network_image_fallback.dart';
import '../../../core/widgets/shimmer.dart';
import '../../../data/models/profile_model.dart';
import '../../../data/models/reel_model.dart';
import '../../chat_details/open_partner_chat.dart';
import '../../discover/bloc/discover_bloc.dart';
import '../../discover/bloc/discover_video_call_bloc.dart';
import '../../discover/view/favorite_toast.dart';
import '../../discover/view/partner_offline_dialog.dart';
import '../../home/bloc/home_bloc.dart';
import '../../home/home_actions.dart';
import '../bloc/reels_bloc.dart';

/// Reels tab index inside Home (second tab).
const int _reelsTabIndex = 1;

/// Load the next batch when this many reels (or fewer) are left.
const int _loadMoreThreshold = 3;

/// Instagram-style vertical, full-screen reels from
/// `GET /api/discover/reels`.
class ReelsScreen extends StatefulWidget {
  const ReelsScreen({super.key});

  @override
  State<ReelsScreen> createState() => _ReelsScreenState();
}

class _ReelsScreenState extends State<ReelsScreen> {
  PageController _pager = PageController();
  int _current = 0;
  bool _openingChat = false;

  /// Which reel each page shows. The pages never end: after the last reel
  /// the first comes again. Remembered, so a page keeps its reel when more
  /// reels are loaded.
  final Map<int, String> _pageReel = {};

  ReelModel _reelAt(int page, List<ReelModel> reels) {
    final next = reels[page % reels.length];
    final key = _pageReel.putIfAbsent(page, () => next.key);
    return reels.firstWhere((r) => r.key == key, orElse: () => next);
  }

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  /// A fresh list starts at the first reel again.
  void _resetPager() {
    final old = _pager;
    _pager = PageController();
    _current = 0;
    _pageReel.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  void _onPageChanged(int i, ReelsState state) {
    setState(() => _current = i);
    AnalyticsService.instance.logEvent(AnalyticsEvents.reelViewed, {
      'reel_index': i,
    });
    FacebookEvents.instance.reelViewed(i);
    if (state.reels.length - i <= _loadMoreThreshold) {
      context.read<ReelsBloc>().add(const ReelsLoadMore());
    }
  }

  Future<void> _openChat(ReelModel reel) async {
    AnalyticsService.instance.buttonTap('reel_chat');
    FacebookEvents.instance.reelChatClicked();
    if (_openingChat || reel.partnerId.isEmpty) return;
    _openingChat = true;
    try {
      await openPartnerChat(
        context,
        partnerId: reel.partnerId,
        name: reel.name,
        avatar: reel.avatarFullUrl ?? '',
      );
    } finally {
      _openingChat = false;
    }
  }

  Future<void> _openPartnerProfile(ReelModel reel) async {
    if (reel.partnerId.isEmpty) return;
    ProfileModel? match;
    try {
      for (final p in context.read<DiscoverBloc>().state.profiles) {
        if (p.id == reel.partnerId) {
          match = p;
          break;
        }
      }
    } catch (_) {}
    final partner =
        match ??
        ProfileModel(
          id: reel.partnerId,
          name: reel.name,
          age: reel.age,
          avatarUrl: reel.avatarUrl,
          isFavorited: reel.isFavorited,
        );
    final reelsBloc = context.read<ReelsBloc>();
    DiscoverBloc? discoverBloc;
    try {
      discoverBloc = context.read<DiscoverBloc>();
    } catch (_) {}
    final updated = await Navigator.of(
      context,
    ).pushNamed<ProfileModel>(AppRoutes.profileDetails, arguments: partner);
    if (updated != null) {
      if (!reelsBloc.isClosed) {
        reelsBloc.add(ReelFavoriteSynced(updated.id, updated.isFavorited));
      }
      if (discoverBloc != null && !discoverBloc.isClosed) {
        discoverBloc.add(FavoriteSynced(updated.id, updated.isFavorited));
      }
    }
  }

  void _startVideoCall(ReelModel reel) {
    AnalyticsService.instance.logEvent(AnalyticsEvents.callRequested, {
      'source': 'reels',
    });
    if (reel.partnerId.isEmpty) return;
    ProfileModel? match;
    try {
      for (final p in context.read<DiscoverBloc>().state.profiles) {
        if (p.id == reel.partnerId) {
          match = p;
          break;
        }
      }
    } catch (_) {}
    if (match != null && !match.isOnline) {
      showPartnerOfflineDialog(
        context,
        partnerName: match.name,
        avatarUrl: match.imageUrl,
      );
      return;
    }
    final partner =
        match ??
        ProfileModel(
          id: reel.partnerId,
          name: reel.name,
          age: reel.age,
          avatarUrl: reel.avatarUrl,
          assets: [if (reel.avatarUrl.trim().isNotEmpty) reel.avatarUrl],
          isOnline: true,
        );
    if (!context.read<HomeActions>().startCall(partner)) {
      context.read<DiscoverVideoCallBloc>().add(
        DiscoverVideoCallRequested(partner),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Only play while this tab is visible and nothing is pushed above Home.
    final routeCurrent = ModalRoute.isCurrentOf(context) ?? true;
    final tabActive =
        context.select<HomeBloc, bool>(
          (b) => b.state.tabIndex == _reelsTabIndex,
        ) &&
        routeCurrent;
    return MultiBlocListener(
      listeners: [
        BlocListener<ReelsBloc, ReelsState>(
          listenWhen: (a, b) =>
              b.status == ReelsStatus.loading && a.status != b.status,
          listener: (context, _) => setState(_resetPager),
        ),
        BlocListener<ReelsBloc, ReelsState>(
          listenWhen: (a, b) => b.toast != null && b.toast?.id != a.toast?.id,
          listener: (context, state) =>
              showFavoriteToast(context, state.toast!),
        ),
      ],
      // Animations (shimmer, spinners) stop while another tab is showing.
      child: TickerMode(
        enabled: tabActive,
        child: ColoredBox(
          color: Colors.black,
          child: BlocBuilder<ReelsBloc, ReelsState>(
            builder: (context, state) {
              if (state.status == ReelsStatus.initial ||
                  state.status == ReelsStatus.loading) {
                return const _ReelsLoading();
              }
              if (state.status == ReelsStatus.failure) {
                return _ReelsMessage(
                  icon: Icons.wifi_off_rounded,
                  title: 'Couldn\'t load reels',
                  subtitle: state.errorMessage ?? AppStrings.somethingWentWrong,
                  onRetry: () =>
                      context.read<ReelsBloc>().add(const ReelsLoaded()),
                );
              }
              if (state.isEmpty) {
                return _ReelsMessage(
                  icon: Icons.movie_filter_rounded,
                  title: 'No reels yet',
                  subtitle: 'Fresh reels will show up here soon.',
                  onRetry: () =>
                      context.read<ReelsBloc>().add(const ReelsRefreshed()),
                );
              }
              return PageView.builder(
                controller: _pager,
                scrollDirection: Axis.vertical,
                // Builds the next / previous reel ahead of time, paused, so a
                // swipe starts on an already loaded video.
                allowImplicitScrolling: true,
                // One reel alone already repeats by itself.
                itemCount: state.reels.length == 1 ? 1 : null,
                onPageChanged: (i) => _onPageChanged(i, state),
                itemBuilder: (_, i) {
                  final reel = _reelAt(i, state.reels);
                  return _ReelPage(
                    key: ValueKey('$i-${reel.key}'),
                    reel: reel,
                    isActive: tabActive && i == _current,
                    favoritePending: state.favoritePending.contains(
                      reel.partnerId,
                    ),
                    onFavorite: () => context.read<ReelsBloc>().add(
                      ReelFavoriteToggled(reel.partnerId),
                    ),
                    onChat: () => _openChat(reel),
                    onVideoCall: () => _startVideoCall(reel),
                    onProfileTap: () => _openPartnerProfile(reel),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ReelPage extends StatefulWidget {
  const _ReelPage({
    super.key,
    required this.reel,
    required this.isActive,
    required this.favoritePending,
    required this.onFavorite,
    required this.onChat,
    required this.onVideoCall,
    required this.onProfileTap,
  });

  final ReelModel reel;
  final bool isActive;
  final bool favoritePending;
  final VoidCallback onFavorite;
  final VoidCallback onChat;
  final VoidCallback onVideoCall;
  final VoidCallback onProfileTap;

  @override
  State<_ReelPage> createState() => _ReelPageState();
}

class _ReelPageState extends State<_ReelPage>
    with SingleTickerProviderStateMixin {
  /// The big heart after a double tap.
  late final AnimationController _heart = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  VideoPlayerController? _video;
  bool _ready = false;
  bool _failed = false;
  bool _pausedByUser = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    _failed = false;
    _ready = false;
    final c = VideoPlayerController.networkUrl(
      Uri.parse(widget.reel.videoUrl),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _video = c;
    try {
      await c.initialize();
      await c.setLooping(true);
      if (!mounted) return;
      c.addListener(_onVideoChanged);
      setState(() => _ready = true);
      _syncPlayback();
    } catch (e) {
      debugPrint('Reel video failed (${widget.reel.reelUrl}): $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  bool _buffering = false;

  /// Buffering spinner, and playback errors that happen after start.
  void _onVideoChanged() {
    final v = _video?.value;
    if (v == null || !mounted) return;
    if (v.hasError && !_failed) {
      debugPrint('Reel playback error: ${v.errorDescription}');
      setState(() => _failed = true);
      return;
    }
    final buffering = v.isBuffering && widget.isActive;
    if (buffering != _buffering) setState(() => _buffering = buffering);
  }

  /// Tap on a failed reel: load it again.
  Future<void> _retry() async {
    _video?.removeListener(_onVideoChanged);
    await _video?.dispose();
    _video = null;
    if (mounted) setState(() {});
    await _init();
  }

  void _syncPlayback() {
    final c = _video;
    if (c == null || !_ready) return;
    if (widget.isActive && !_pausedByUser) {
      c.play();
    } else {
      c.pause();
      if (!widget.isActive) c.seekTo(Duration.zero);
    }
  }

  @override
  void didUpdateWidget(covariant _ReelPage old) {
    super.didUpdateWidget(old);
    if (old.isActive != widget.isActive) {
      if (!widget.isActive) _pausedByUser = false;
      _syncPlayback();
    }
  }

  @override
  void dispose() {
    _video?.removeListener(_onVideoChanged);
    _video?.dispose();
    _heart.dispose();
    super.dispose();
  }

  /// Double tap marks as favourite; it never removes one.
  void _favoriteByDoubleTap() {
    _heart.forward(from: 0);
    if (!widget.reel.isFavorited && !widget.favoritePending) {
      widget.onFavorite();
    }
  }

  void _togglePlay() {
    if (_failed) {
      _retry();
      return;
    }
    setState(() => _pausedByUser = !_pausedByUser);
    _syncPlayback();
  }

  @override
  Widget build(BuildContext context) {
    final reel = widget.reel;
    final video = _video;
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(gradient: AppColors.splashGradient),
        ),
        // Her photo until the video is there.
        if (!_ready && reel.avatarFullUrl != null)
          ColorFiltered(
            colorFilter: const ColorFilter.mode(
              Color(0x8C2A0F4F),
              BlendMode.srcOver,
            ),
            child: NetworkImageFallback(url: reel.avatarFullUrl!),
          ),
        if (_ready && video != null)
          FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: video.value.size.width,
              height: video.value.size.height,
              child: VideoPlayer(video),
            ),
          )
        else if (_failed)
          const _ReelError()
        else
          const Center(
            child: CircularProgressIndicator(
              color: Colors.white,
              strokeWidth: 2.5,
            ),
          ),
        // Fades keep the white text and icons readable on any video.
        const Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0, 0.2, 0.55, 1],
                  colors: [
                    Color(0x661A082C),
                    Color(0x001A082C),
                    Color(0x001A082C),
                    Color(0xD91A082C),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (_ready && _buffering && !_pausedByUser)
          const Center(
            child: CircularProgressIndicator(
              color: Colors.white,
              strokeWidth: 2.5,
            ),
          ),
        if (_pausedByUser)
          const Center(
            child: Icon(
              Icons.play_arrow_rounded,
              color: Colors.white70,
              size: 84,
            ),
          ),
        IgnorePointer(child: Center(child: _BigHeart(_heart))),
        // Under the buttons: waiting for a second tap must not slow them.
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _togglePlay,
          onDoubleTap: _favoriteByDoubleTap,
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppDimensions.lg,
              AppDimensions.sm,
              AppDimensions.md,
              AppDimensions.lg,
            ),
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Reels',
                    style: AppTypography.screenTitle.copyWith(
                      color: Colors.white,
                      fontSize: 28,
                    ),
                  ),
                ),
                const Spacer(),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: _UserInfo(
                        reel: reel,
                        onTap: widget.onProfileTap,
                      ),
                    ),
                    const SizedBox(width: AppDimensions.md),
                    _ActionColumn(
                      reel: reel,
                      favoritePending: widget.favoritePending,
                      onFavorite: widget.onFavorite,
                      onChat: widget.onChat,
                      onVideoCall: widget.onVideoCall,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Pops up, waits a moment and fades away.
class _BigHeart extends StatelessWidget {
  const _BigHeart(this.t);

  final Animation<double> t;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: t,
      builder: (_, child) => t.value == 0 || t.value == 1
          ? const SizedBox.shrink()
          : Opacity(
              opacity: 1 - const Interval(0.7, 1).transform(t.value),
              child: Transform.scale(
                scale: const Interval(
                  0,
                  0.4,
                  curve: Curves.easeOutBack,
                ).transform(t.value),
                child: child,
              ),
            ),
      child: const Icon(
        Icons.favorite_rounded,
        size: 130,
        color: AppColors.pinkDeep,
        shadows: [Shadow(color: Color(0x59000000), blurRadius: 24)],
      ),
    );
  }
}

class _UserInfo extends StatelessWidget {
  const _UserInfo({required this.reel, required this.onTap});

  final ReelModel reel;
  final VoidCallback onTap;

  static const _shadow = [Shadow(color: Color(0x88000000), blurRadius: 6)];

  @override
  Widget build(BuildContext context) {
    final avatar = reel.avatarFullUrl;
    return GestureDetector(
      key: ValueKey('reel-partner-${reel.key}'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: const BoxDecoration(
              gradient: AppColors.buttonGradient,
              shape: BoxShape.circle,
            ),
            child: ClipOval(
              child: SizedBox(
                width: 48,
                height: 48,
                child: ColoredBox(
                  color: AppColors.pinkTint,
                  child: avatar == null
                      ? const Icon(Icons.person_rounded, color: AppColors.pink)
                      : NetworkImageFallback(url: avatar),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppDimensions.md),
          Flexible(
            child: Text(
              reel.age > 0 ? '${reel.name}, ${reel.age}' : reel.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.bodyBold.copyWith(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                shadows: _shadow,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionColumn extends StatelessWidget {
  const _ActionColumn({
    required this.reel,
    required this.favoritePending,
    required this.onFavorite,
    required this.onChat,
    required this.onVideoCall,
  });

  final ReelModel reel;
  final bool favoritePending;
  final VoidCallback onFavorite;
  final VoidCallback onChat;
  final VoidCallback onVideoCall;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _ActionButton(
          key: ValueKey('reel-favorite-${reel.key}'),
          icon: reel.isFavorited
              ? Icons.favorite_rounded
              : Icons.favorite_border_rounded,
          label: reel.isFavorited ? 'Favourited' : 'Favourite',
          filled: reel.isFavorited,
          busy: favoritePending,
          // A request is already running for this partner: ignore taps.
          onTap: favoritePending ? () {} : onFavorite,
        ),
        const SizedBox(height: AppDimensions.lg),
        _ActionButton(
          key: ValueKey('reel-chat-${reel.key}'),
          icon: Icons.chat_bubble_rounded,
          label: 'Chat',
          onTap: onChat,
        ),
        const SizedBox(height: AppDimensions.lg),
        _ActionButton(
          key: ValueKey('reel-call-${reel.key}'),
          icon: Icons.videocam_rounded,
          label: 'Call',
          highlighted: true,
          onTap: onVideoCall,
        ),
      ],
    );
  }
}

/// Shown over a reel whose video failed to load / play: tap to retry.
class _ReelError extends StatelessWidget {
  const _ReelError();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.refresh_rounded, color: Colors.white70, size: 48),
          const SizedBox(height: AppDimensions.sm),
          Text(
            'Couldn\'t play this reel. Tap to retry',
            style: AppTypography.body.copyWith(color: Colors.white70),
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.filled = false,
    this.highlighted = false,
    this.busy = false,
  });

  final bool busy;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// Pink instead of see-through.
  final bool filled;

  /// The main action: pink and bigger.
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: highlighted ? 60 : 54,
            height: highlighted ? 60 : 54,
            decoration: highlighted || filled
                ? BoxDecoration(
                    gradient: AppColors.buttonGradient,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.5),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.pinkDeep.withValues(alpha: 0.5),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  )
                : Glass.onPhoto(),
            child: busy
                ? const Padding(
                    padding: EdgeInsets.all(15),
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2.5,
                    ),
                  )
                : AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    switchInCurve: Curves.easeOutBack,
                    transitionBuilder: (child, animation) =>
                        ScaleTransition(scale: animation, child: child),
                    child: Icon(
                      icon,
                      key: ValueKey(icon),
                      size: highlighted ? 29 : 26,
                      color: Colors.white,
                    ),
                  ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: AppTypography.captionSmall.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              shadows: const [Shadow(color: Color(0x88000000), blurRadius: 4)],
            ),
          ),
        ],
      ),
    );
  }
}

/// Full-screen skeleton while reels load.
class _ReelsLoading extends StatelessWidget {
  const _ReelsLoading();

  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppDimensions.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(child: ShimmerBox(radius: AppDimensions.radiusLg)),
              const SizedBox(height: AppDimensions.lg),
              Row(
                children: [
                  const ShimmerBox(width: 48, height: 48, radius: 24),
                  const SizedBox(width: AppDimensions.md),
                  const Expanded(child: ShimmerBox(height: 16, radius: 8)),
                  const SizedBox(width: 80),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Empty / error state with a retry button, ready for the API.
class _ReelsMessage extends StatelessWidget {
  const _ReelsMessage({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onRetry,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: AppColors.splashGradient),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppDimensions.xxxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 64, color: Colors.white70),
              const SizedBox(height: AppDimensions.lg),
              Text(
                title,
                style: AppTypography.screenTitle.copyWith(color: Colors.white),
              ),
              const SizedBox(height: AppDimensions.sm),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: AppTypography.body.copyWith(color: Colors.white70),
              ),
              const SizedBox(height: AppDimensions.xxl),
              GestureDetector(
                onTap: onRetry,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppDimensions.xxxl,
                    vertical: AppDimensions.md,
                  ),
                  decoration: BoxDecoration(
                    gradient: AppColors.buttonGradient,
                    borderRadius: BorderRadius.circular(
                      AppDimensions.radiusPill,
                    ),
                  ),
                  child: Text('Refresh', style: AppTypography.button),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
