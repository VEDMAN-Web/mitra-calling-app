import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:video_player/video_player.dart';

import '../../../core/analytics/analytics_service.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/shimmer.dart';
import '../../home/bloc/home_bloc.dart';
import '../data/reel_model.dart';

/// Reels tab index inside Home (second tab).
const int _reelsTabIndex = 1;

enum _ReelsStatus { loading, empty, failure, loaded }

/// Instagram-style vertical, full-screen reels. Uses dummy data for now;
/// swap [DummyReels.load] for the API later.
class ReelsScreen extends StatefulWidget {
  const ReelsScreen({super.key});

  @override
  State<ReelsScreen> createState() => _ReelsScreenState();
}

class _ReelsScreenState extends State<ReelsScreen> {
  final PageController _pager = PageController();
  _ReelsStatus _status = _ReelsStatus.loading;
  List<ReelModel> _reels = const [];
  int _current = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _status = _ReelsStatus.loading);
    try {
      final reels = await DummyReels.load();
      if (!mounted) return;
      setState(() {
        _reels = reels;
        _status = reels.isEmpty ? _ReelsStatus.empty : _ReelsStatus.loaded;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _status = _ReelsStatus.failure);
    }
  }

  void _toggleFavorite(int i) {
    final reel = _reels[i];
    final next = reel.copyWith(isFavorited: !reel.isFavorited);
    AnalyticsService.instance.logEvent(
      next.isFavorited
          ? AnalyticsEvents.favoriteAdded
          : AnalyticsEvents.favoriteRemoved,
      {'source': 'reels'},
    );
    setState(() => _reels = [..._reels]..[i] = next);
    AppToast.show(
      context,
      message: next.isFavorited
          ? 'Added to favourites'
          : 'Removed from favourites',
      icon: next.isFavorited
          ? Icons.favorite_rounded
          : Icons.favorite_border_rounded,
    );
  }

  // TODO(api): hook these into the real chat / call flows once reels come
  // from the API with real profile ids.
  void _openChat(ReelModel reel) {
    AnalyticsService.instance.buttonTap('reel_chat');
    _showChatToast(reel);
  }

  void _showChatToast(ReelModel reel) => AppToast.show(
    context,
    message: 'Chat with ${reel.userName} coming soon',
    icon: Icons.chat_bubble_rounded,
  );

  void _startVideoCall(ReelModel reel) {
    AnalyticsService.instance.logEvent(AnalyticsEvents.callRequested, {
      'source': 'reels',
    });
    _showCallToast(reel);
  }

  void _showCallToast(ReelModel reel) => AppToast.show(
    context,
    message: 'Video call with ${reel.userName} coming soon',
    icon: Icons.videocam_rounded,
  );

  @override
  Widget build(BuildContext context) {
    // Only play while this tab is the visible one.
    final tabActive = context.select<HomeBloc, bool>(
      (b) => b.state.tabIndex == _reelsTabIndex,
    );
    return ColoredBox(
      color: Colors.black,
      child: switch (_status) {
        _ReelsStatus.loading => const _ReelsLoading(),
        _ReelsStatus.empty => _ReelsMessage(
          icon: Icons.movie_filter_rounded,
          title: 'No reels yet',
          subtitle: 'Fresh reels will show up here soon.',
          onRetry: _load,
        ),
        _ReelsStatus.failure => _ReelsMessage(
          icon: Icons.wifi_off_rounded,
          title: 'Couldn\'t load reels',
          subtitle: 'Check your connection and try again.',
          onRetry: _load,
        ),
        _ReelsStatus.loaded => PageView.builder(
          controller: _pager,
          scrollDirection: Axis.vertical,
          itemCount: _reels.length,
          onPageChanged: (i) {
            setState(() => _current = i);
            AnalyticsService.instance.logEvent(AnalyticsEvents.reelViewed, {
              'reel_index': i,
            });
          },
          itemBuilder: (_, i) => _ReelPage(
            key: ValueKey(_reels[i].id),
            reel: _reels[i],
            isActive: tabActive && i == _current,
            onFavorite: () => _toggleFavorite(i),
            onChat: () => _openChat(_reels[i]),
            onVideoCall: () => _startVideoCall(_reels[i]),
          ),
        ),
      },
    );
  }
}

class _ReelPage extends StatefulWidget {
  const _ReelPage({
    super.key,
    required this.reel,
    required this.isActive,
    required this.onFavorite,
    required this.onChat,
    required this.onVideoCall,
  });

  final ReelModel reel;
  final bool isActive;
  final VoidCallback onFavorite;
  final VoidCallback onChat;
  final VoidCallback onVideoCall;

  @override
  State<_ReelPage> createState() => _ReelPageState();
}

class _ReelPageState extends State<_ReelPage> {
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
    final c = VideoPlayerController.networkUrl(
      Uri.parse(widget.reel.videoUrl),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _video = c;
    try {
      await c.initialize();
      await c.setLooping(true);
      if (!mounted) return;
      setState(() => _ready = true);
      _syncPlayback();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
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
    _video?.dispose();
    super.dispose();
  }

  void _togglePlay() {
    setState(() => _pausedByUser = !_pausedByUser);
    _syncPlayback();
  }

  @override
  Widget build(BuildContext context) {
    final reel = widget.reel;
    final video = _video;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _togglePlay,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(gradient: AppColors.splashGradient),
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
            const Center(
              child: Icon(
                Icons.broken_image_rounded,
                color: Colors.white54,
                size: 48,
              ),
            )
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
                      Color(0x66000000),
                      Colors.transparent,
                      Colors.transparent,
                      Color(0xCC000000),
                    ],
                  ),
                ),
              ),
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
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Reels',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(child: _UserInfo(reel: reel)),
                      const SizedBox(width: AppDimensions.md),
                      _ActionColumn(
                        reel: reel,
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
      ),
    );
  }
}

class _UserInfo extends StatelessWidget {
  const _UserInfo({required this.reel});

  final ReelModel reel;

  static const _shadow = [Shadow(color: Color(0x88000000), blurRadius: 6)];

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(
                gradient: AppColors.buttonGradient,
                shape: BoxShape.circle,
              ),
              child: CircleAvatar(
                radius: 22,
                backgroundColor: AppColors.pinkTint,
                backgroundImage: NetworkImage(reel.avatarUrl),
              ),
            ),
            const SizedBox(width: AppDimensions.md),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${reel.userName}, ${reel.userAge}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyBold.copyWith(
                      fontSize: 17,
                      color: Colors.white,
                      shadows: _shadow,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: reel.isOnline
                              ? AppColors.online
                              : AppColors.offline,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        reel.isOnline ? 'Online' : 'Offline',
                        style: AppTypography.caption.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          shadows: _shadow,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppDimensions.md),
        Text(
          reel.caption,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.body.copyWith(
            color: Colors.white,
            shadows: _shadow,
          ),
        ),
      ],
    );
  }
}

class _ActionColumn extends StatelessWidget {
  const _ActionColumn({
    required this.reel,
    required this.onFavorite,
    required this.onChat,
    required this.onVideoCall,
  });

  final ReelModel reel;
  final VoidCallback onFavorite;
  final VoidCallback onChat;
  final VoidCallback onVideoCall;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _ActionButton(
          key: ValueKey('reel-favorite-${reel.id}'),
          icon: reel.isFavorited
              ? Icons.favorite_rounded
              : Icons.favorite_border_rounded,
          iconColor: reel.isFavorited ? AppColors.pink : Colors.white,
          label: 'Favourite',
          onTap: onFavorite,
        ),
        const SizedBox(height: AppDimensions.lg),
        _ActionButton(
          key: ValueKey('reel-chat-${reel.id}'),
          icon: Icons.chat_bubble_rounded,
          label: 'Chat',
          onTap: onChat,
        ),
        const SizedBox(height: AppDimensions.lg),
        _ActionButton(
          key: ValueKey('reel-call-${reel.id}'),
          icon: Icons.videocam_rounded,
          label: 'Call',
          highlighted: true,
          onTap: onVideoCall,
        ),
      ],
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.iconColor = Colors.white,
    this.highlighted = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color iconColor;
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
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              gradient: highlighted ? AppColors.buttonGradient : null,
              color: highlighted ? null : Colors.black.withValues(alpha: 0.38),
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withValues(alpha: highlighted ? 0.0 : 0.55),
              ),
              boxShadow: [
                BoxShadow(
                  color: (highlighted ? AppColors.pinkDeep : Colors.black)
                      .withValues(alpha: 0.4),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(icon, size: 26, color: iconColor),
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
                    horizontal: AppDimensions.xxl,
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
