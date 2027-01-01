import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:video_player/video_player.dart';

import '../../../core/analytics/analytics_service.dart';
import '../../../core/facebook/facebook_events.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/chat_log.dart';
import '../../../core/widgets/coin_chip.dart';
import '../../../core/widgets/fade_slide_in.dart';
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/network_image_fallback.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/shimmer.dart';
import '../../../core/widgets/soft_button.dart';
import '../../../core/widgets/status_indicator.dart';
import '../../../data/models/profile_media.dart';
import '../../../data/models/profile_model.dart';
import '../../../data/repositories/chat_repository.dart';
import '../../../data/repositories/discover_repository.dart';
import '../../../data/repositories/diamond_repository.dart';
import '../../../data/repositories/safety_repository.dart';
import '../../chat_details/open_partner_chat.dart';
import '../../discover/view/favorite_toast.dart';
import '../../discover/view/partner_offline_dialog.dart';
import '../../gift/view/send_gift_sheet.dart';
import '../../home/home_actions.dart';
import '../../partner_safety/view/partner_safety_sheet.dart';
import '../../partner_safety/view/unblock_partner_dialog.dart';
import '../../video_call/view/call_limit_dialog.dart';
import '../../../core/payments/google_play_payments.dart';
import '../../../core/payments/payment_checkout.dart';
import '../../wallet/bloc/diamond_bloc.dart';
import '../bloc/profile_details_bloc.dart';
import 'profile_media_carousel.dart';

/// Hero tag shared with the Discover grid card image.
String profileHeroTag(String profileId) => 'profile-image-$profileId';

/// Corner radius at the bottom of the photo.

/// Height of the fixed Message / Call Me bar (used to place toasts above it).
const double _bottomBarHeight =
    AppDimensions.buttonHeight + 20 + AppDimensions.md;

class ProfileDetailsScreen extends StatelessWidget {
  const ProfileDetailsScreen({super.key, required this.profile});

  final ProfileModel profile;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (ctx) {
            SafetyRepository? safety;
            try {
              safety = ctx.read<SafetyRepository>();
            } catch (_) {}
            final seeded =
                profile.isBlocked ||
                (safety?.isPartnerBlocked(profile.id) ?? false);
            return ProfileDetailsBloc(
              profile: seeded == profile.isBlocked
                  ? profile
                  : profile.copyWith(isBlocked: seeded),
              repository: ctx.read<DiscoverRepository>(),
              safetyRepository: safety,
              statusChanges: ctx.read<DiscoverRepository>().partnerStatusChanges,
              reconnected: ctx.read<DiscoverRepository>().reconnected,
            )..add(const ProfileDetailsRequested());
          },
        ),
        BlocProvider(
          create: (ctx) {
            final repo = ctx.read<DiamondRepository>();
            return DiamondBloc(
              repository: repo,
              checkout: ctx.read<PaymentCheckout>(),
              play: ctx.read<PlayPayments?>(),
            )..add(DiamondBalanceRequested(silent: repo.latestBalance != null));
          },
        ),
      ],
      child: const _ProfileDetailsView(),
    );
  }
}

class _ProfileDetailsView extends StatefulWidget {
  const _ProfileDetailsView();

  @override
  State<_ProfileDetailsView> createState() => _ProfileDetailsViewState();
}

class _ProfileDetailsViewState extends State<_ProfileDetailsView> {
  bool _popping = false;

  /// Every way of leaving (back button, system back, swipe) ends here so the
  /// Discover grid gets the final favorite state.
  Future<void> _leave() async {
    if (_popping) return;
    _popping = true;
    final bloc = context.read<ProfileDetailsBloc>();
    await bloc.settle();
    if (!mounted) return;
    Navigator.of(context).pop(bloc.state.profile);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        // Light status-bar icons over the photo.
        value: SystemUiOverlayStyle.light.copyWith(
          statusBarColor: Colors.transparent,
        ),
        child: BlocConsumer<ProfileDetailsBloc, ProfileDetailsState>(
          listenWhen: (a, b) => a.toast != b.toast && b.toast != null,
          listener: (context, state) => showFavoriteToast(
            context,
            state.toast!,
            bottomInset: _bottomBarHeight,
          ),
          builder: (context, state) {
            final p = state.profile;
            return Scaffold(
              backgroundColor: AppColors.background,
              // The profile runs behind the floating bottom buttons.
              extendBody: true,
              body: Stack(
                fit: StackFit.expand,
                children: [
                  Positioned.fill(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _MediaHeader(profile: p, status: state.status),
                          switch (state.status) {
                            ProfileDetailsStatus.loaded => _Content(profile: p),
                            ProfileDetailsStatus.loading =>
                              const _ContentShimmer(),
                            ProfileDetailsStatus.failure => _ContentError(
                              message: state.errorMessage,
                              onRetry: () => context
                                  .read<ProfileDetailsBloc>()
                                  .add(const ProfileDetailsRequested()),
                            ),
                          },
                          // Room for the floating bottom buttons.
                          Builder(
                            builder: (context) => SizedBox(
                              height: MediaQuery.paddingOf(context).bottom,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    child: _TopBar(
                      profile: p,
                      status: state.status,
                      onBack: _leave,
                      onFavorite: () => context.read<ProfileDetailsBloc>().add(
                        const ProfileFavoriteToggled(),
                      ),
                      onMore: () => showPartnerSafetySheet(
                        context,
                        partnerId: p.id,
                        partnerName: p.name,
                        isBlocked: p.isBlocked,
                      ),
                    ),
                  ),
                ],
              ),
              bottomNavigationBar: _BottomActions(profile: p),
            );
          },
        ),
      ),
    );
  }
}

/// Fixed over the photo: back, the diamond balance chip, favorite and more.
/// The chip has the same tap-to-buy behavior as the Discover header; it is
/// scoped with its own [DiamondBloc] since this screen is pushed on top of
/// Home and doesn't share Home's instance.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.profile,
    required this.status,
    required this.onBack,
    required this.onFavorite,
    required this.onMore,
  });

  final ProfileModel profile;
  final ProfileDetailsStatus status;
  final VoidCallback onBack;
  final VoidCallback onFavorite;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppDimensions.lg,
          vertical: AppDimensions.sm,
        ),
        child: Row(
          children: [
            _CircleIconButton(
              icon: Icons.arrow_back_rounded,
              onPressed: onBack,
            ),
            const Spacer(),
            // Shown once the details API reports the real state.
            if (status == ProfileDetailsStatus.loaded) ...[
              _CircleIconButton(
                key: const ValueKey('details-favorite'),
                icon: profile.isFavorited
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                iconColor: profile.isFavorited ? AppColors.pink : Colors.white,
                onPressed: onFavorite,
              ),
              const SizedBox(width: AppDimensions.sm),
            ],
            _CircleIconButton(
              key: const ValueKey('details-more'),
              icon: Icons.more_vert_rounded,
              onPressed: onMore,
            ),
          ],
        ),
      ),
    );
  }
}

double _mediaHeight(BuildContext context) =>
    (MediaQuery.sizeOf(context).width * 1.48).clamp(400.0, 720.0);

/// Height of the content sheet's rounded top that overlaps the photo.
const double _sheetOverlap = AppDimensions.radiusXl;

/// Full-width media carousel up to the top of the screen; the content sheet's
/// rounded top overlaps its bottom edge.
class _MediaHeader extends StatelessWidget {
  const _MediaHeader({required this.profile, required this.status});

  final ProfileModel profile;
  final ProfileDetailsStatus status;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _mediaHeight(context),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (status == ProfileDetailsStatus.loading)
            const Shimmer(
              child: ShimmerBox(
                radius: 0,
                width: double.infinity,
                height: double.infinity,
              ),
            )
          else if (status == ProfileDetailsStatus.loaded)
            ProfileMediaCarousel(
              media: profile.media,
              poster: NetworkImageFallback(
                url: profile.imageUrl,
                placeholder: const Shimmer(
                  child: ShimmerBox(
                    radius: 0,
                    width: double.infinity,
                    height: double.infinity,
                  ),
                ),
              ),
              indicatorBottom: AppDimensions.md + _sheetOverlap,
            )
          else
            NetworkImageFallback(
              url: profile.imageUrl,
              placeholder: const Shimmer(
                child: ShimmerBox(
                  radius: 0,
                  width: double.infinity,
                  height: double.infinity,
                ),
              ),
            ),
          // Keeps the status bar readable on any photo.
          const Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 120,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x801A082C), Color(0x001A082C)],
                  ),
                ),
              ),
            ),
          ),
          const Positioned(
            left: 0,
            right: 0,
            // Overlaps the content below by a hair: no seam between them.
            bottom: -1,
            height: _sheetOverlap + 1,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(_sheetOverlap),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.iconColor = Colors.white,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: Glass.onPhoto(),
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: 44,
            height: 44,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              switchInCurve: Curves.easeOutBack,
              transitionBuilder: (child, animation) =>
                  ScaleTransition(scale: animation, child: child),
              child: Icon(
                icon,
                key: ValueKey(icon),
                size: 22,
                color: iconColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Padding shared by the content below the photo.
const EdgeInsets _contentPadding = EdgeInsets.fromLTRB(
  AppDimensions.pagePadding,
  0,
  AppDimensions.pagePadding,
  AppDimensions.xxl,
);

/// Name, status and the profile sections below the photo.
class _Content extends StatelessWidget {
  const _Content({required this.profile});

  final ProfileModel profile;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: _contentPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FadeSlideIn(
            delay: const Duration(milliseconds: 100),
            child: _NameRow(profile: profile),
          ),
          if (profile.hasCallPricing) ...[
            const SizedBox(height: AppDimensions.lg),
            FadeSlideIn(
              delay: const Duration(milliseconds: 150),
              child: _CallRateSection(profile: profile),
            ),
          ],
          const SizedBox(height: AppDimensions.lg),
          FadeSlideIn(
            delay: const Duration(milliseconds: 200),
            child: _AboutSection(bio: profile.bio),
          ),
          if (profile.languages.isNotEmpty) ...[
            const SizedBox(height: AppDimensions.lg),
            FadeSlideIn(
              delay: const Duration(milliseconds: 260),
              child: _LanguagesSection(languages: profile.languages),
            ),
          ],
          if (profile.videoUrls.isNotEmpty) ...[
            const SizedBox(height: AppDimensions.lg),
            FadeSlideIn(
              delay: const Duration(milliseconds: 300),
              child: _VideosSection(videos: profile.videoUrls),
            ),
          ],
        ],
      ),
    );
  }
}

/// Online status on the left, diamond balance at the end of the same row,
/// and the partner's name below.
class _NameRow extends StatelessWidget {
  const _NameRow({required this.profile});

  final ProfileModel profile;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            StatusPill(isOnline: profile.isOnline),
            const SizedBox(width: AppDimensions.sm),
            BlocBuilder<DiamondBloc, DiamondState>(
              buildWhen: (a, b) => a.balance != b.balance,
              builder: (context, state) => CoinChip(
                coins: state.balance,
                compact: MediaQuery.sizeOf(context).width < 350,
                onTap: () async {
                  final diamonds = context.read<DiamondBloc>();
                  final purchasedBalance = await showDiamondPurchaseDialog(
                    context,
                  );
                  if (!diamonds.isClosed) {
                    if (purchasedBalance != null) {
                      diamonds.add(DiamondBalanceUpdated(purchasedBalance));
                    }
                    diamonds.add(const DiamondBalanceRequested(silent: true));
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: AppDimensions.xs),
        Text(
          profile.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.screenTitle.copyWith(
            fontSize: 24,
            height: 1.2,
          ),
        ),
      ],
    );
  }
}

/// Section title with its icon ("About Me", "Languages", ...).
class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: AppColors.purpleBright),
        const SizedBox(width: AppDimensions.sm),
        Expanded(
          child: Text(
            title,
            style: AppTypography.sectionTitle.copyWith(
              fontSize: 17,
              color: AppColors.title,
            ),
          ),
        ),
      ],
    );
  }
}

class _AboutSection extends StatelessWidget {
  const _AboutSection({required this.bio});

  final String bio;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(icon: Icons.person_rounded, title: AppStrings.aboutMe),
        if (bio.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: AppDimensions.lg,
              vertical: AppDimensions.md + 2,
            ),
            decoration: Glass.card(radius: AppDimensions.radiusMd),
            child: Text(
              bio,
              textAlign: TextAlign.justify,
              style: AppTypography.body.copyWith(
                fontSize: 14.5,
                color: const Color(0xFF4A3D5E),
                height: 1.5,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _LanguagesSection extends StatelessWidget {
  const _LanguagesSection({required this.languages});

  final List<String> languages;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(
          icon: Icons.translate_rounded,
          title: AppStrings.languages,
        ),
        const SizedBox(height: AppDimensions.md),
        Wrap(
          spacing: AppDimensions.sm,
          runSpacing: AppDimensions.sm,
          children: [
            for (final language in languages)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimensions.lg,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: AppColors.sayHelloBg,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
                ),
                child: Text(
                  language,
                  style: AppTypography.bodyBold.copyWith(
                    fontSize: 13,
                    color: AppColors.sayHelloText,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Call pricing (only when the API sends it).
class _CallRateSection extends StatelessWidget {
  const _CallRateSection({required this.profile});

  final ProfileModel profile;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(
          icon: Icons.videocam_rounded,
          title: AppStrings.callAvailability,
        ),
        const SizedBox(height: AppDimensions.md),
        Row(
          children: [
            Expanded(
              child: _RateTile(
                icon: Icons.schedule_rounded,
                value: '${profile.callMinutes}',
                unit: AppStrings.minutesUnit,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppDimensions.sm),
              child: Text(AppStrings.forLabel, style: AppTypography.caption),
            ),
            Expanded(
              child: _RateTile(
                icon: Icons.diamond_rounded,
                value: '${profile.callDiamonds}',
                unit: AppStrings.diamonds,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _RateTile extends StatelessWidget {
  const _RateTile({
    required this.icon,
    required this.value,
    required this.unit,
  });

  final IconData icon;
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.md,
        vertical: AppDimensions.lg,
      ),
      decoration: Glass.card(radius: AppDimensions.radiusMd),
      child: Column(
        children: [
          Icon(icon, size: 22, color: AppColors.purpleBright),
          const SizedBox(height: AppDimensions.sm),
          Text(
            value,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: AppColors.heading,
              height: 1,
            ),
          ),
          const SizedBox(height: 4),
          Text(unit, style: AppTypography.caption),
        ],
      ),
    );
  }
}

class _VideosSection extends StatelessWidget {
  const _VideosSection({required this.videos});

  final List<String> videos;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionTitle(
          icon: Icons.play_circle_outline_rounded,
          title: 'Videos',
        ),
        const SizedBox(height: AppDimensions.md),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          itemCount: videos.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: AppDimensions.md,
            crossAxisSpacing: AppDimensions.md,
            childAspectRatio: 0.72,
          ),
          itemBuilder: (context, index) =>
              _VideoThumbnailCard(url: videos[index]),
        ),
      ],
    );
  }
}

class _VideoThumbnailCard extends StatefulWidget {
  const _VideoThumbnailCard({required this.url});

  final String url;

  @override
  State<_VideoThumbnailCard> createState() => _VideoThumbnailCardState();
}

class _VideoThumbnailCardState extends State<_VideoThumbnailCard> {
  VideoPlayerController? _controller;
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_initFirstFrame());
  }

  Future<void> _initFirstFrame() async {
    final c = VideoPlayerController.networkUrl(
      Uri.parse(widget.url),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _controller = c;
    try {
      await c.initialize();
      await c.seekTo(Duration.zero);
      await c.pause();
      if (!mounted || _controller != c) return;
      setState(() => _ready = true);
    } catch (_) {
      if (mounted && _controller == c) {
        setState(() => _failed = true);
      }
    }
  }

  @override
  void dispose() {
    final c = _controller;
    _controller = null;
    unawaited(c?.dispose());
    super.dispose();
  }

  void _openPlayer() {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (_) => _FullScreenVideoDialog(url: widget.url),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return GestureDetector(
      onTap: _openPlayer,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.vipDark,
          borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
          boxShadow: [
            BoxShadow(
              color: AppColors.navy.withValues(alpha: 0.14),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_ready && controller != null)
              FittedBox(
                fit: BoxFit.cover,
                clipBehavior: Clip.hardEdge,
                child: SizedBox(
                  width: controller.value.size.width > 0
                      ? controller.value.size.width
                      : 1,
                  height: controller.value.size.height > 0
                      ? controller.value.size.height
                      : 1,
                  child: VideoPlayer(controller),
                ),
              )
            else if (!_failed)
              const Shimmer(
                child: ShimmerBox(
                  radius: 0,
                  width: double.infinity,
                  height: double.infinity,
                ),
              )
            else
              const ColoredBox(
                color: AppColors.vipDarkSoft,
                child: Center(
                  child: Icon(
                    Icons.videocam_rounded,
                    color: Colors.white54,
                    size: 32,
                  ),
                ),
              ),
            const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x001A082C), Color(0x881A082C)],
                    stops: [0.5, 1],
                  ),
                ),
              ),
            ),
            Center(
              child: Container(
                width: 46,
                height: 46,
                decoration: Glass.onPhoto(),
                child: const Icon(
                  Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 28,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FullScreenVideoDialog extends StatefulWidget {
  const _FullScreenVideoDialog({required this.url});

  final String url;

  @override
  State<_FullScreenVideoDialog> createState() => _FullScreenVideoDialogState();
}

class _FullScreenVideoDialogState extends State<_FullScreenVideoDialog> {
  late final VideoPlayerController _controller = VideoPlayerController.networkUrl(
    Uri.parse(widget.url),
  );
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      await _controller.initialize();
      await _controller.setLooping(true);
      await _controller.play();
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    unawaited(_controller.dispose());
    super.dispose();
  }

  void _togglePlay() {
    if (!_ready) return;
    setState(() {
      if (_controller.value.isPlaying) {
        _controller.pause();
      } else {
        _controller.play();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _togglePlay,
            child: Center(
              child: _ready
                  ? AspectRatio(
                      aspectRatio: _controller.value.aspectRatio > 0
                          ? _controller.value.aspectRatio
                          : 9 / 16,
                      child: VideoPlayer(_controller),
                    )
                  : _failed
                  ? const Icon(
                      Icons.error_outline_rounded,
                      color: Colors.white70,
                      size: 40,
                    )
                  : const CircularProgressIndicator(color: Colors.white),
            ),
          ),
          if (_ready && !_controller.value.isPlaying)
            const IgnorePointer(
              child: Center(
                child: Icon(
                  Icons.play_arrow_rounded,
                  color: Colors.white70,
                  size: 72,
                ),
              ),
            ),
          Positioned(
            top: MediaQuery.paddingOf(context).top + AppDimensions.sm,
            right: AppDimensions.md,
            child: _CircleIconButton(
              icon: Icons.close_rounded,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
        ],
      ),
    );
  }
}

/// Placeholders matching the name row and sections while details load.
class _ContentShimmer extends StatelessWidget {
  const _ContentShimmer();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: _contentPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Shimmer(
            key: ValueKey('details-header-shimmer'),
            child: Row(
              children: [
                ShimmerBox(width: 150, height: 22),
                Spacer(),
                ShimmerBox(
                  width: 72,
                  height: 26,
                  radius: AppDimensions.radiusPill,
                ),
              ],
            ),
          ),
          SizedBox(height: AppDimensions.xl),
          Shimmer(
            key: ValueKey('details-content-shimmer'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ShimmerBox(width: 120, height: 20),
                SizedBox(height: AppDimensions.md),
                ShimmerBox(
                  width: double.infinity,
                  height: 64,
                  radius: AppDimensions.radiusMd,
                ),
                SizedBox(height: AppDimensions.xl),
                ShimmerBox(width: 120, height: 20),
                SizedBox(height: AppDimensions.md),
                Row(
                  children: [
                    ShimmerBox(
                      width: 80,
                      height: 30,
                      radius: AppDimensions.radiusPill,
                    ),
                    SizedBox(width: AppDimensions.sm),
                    ShimmerBox(
                      width: 70,
                      height: 30,
                      radius: AppDimensions.radiusPill,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown below the photo when the details request fails.
class _ContentError extends StatelessWidget {
  const _ContentError({required this.message, required this.onRetry});

  final String? message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final message = this.message;
    return Padding(
      padding: _contentPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle(
            icon: Icons.error_outline_rounded,
            title: AppStrings.partnerDetailsLoadFailed,
          ),
          if (message != null && message.isNotEmpty) ...[
            const SizedBox(height: AppDimensions.md),
            Text(
              message,
              style: AppTypography.body.copyWith(
                color: AppColors.textSecondary,
                height: 1.5,
              ),
            ),
          ],
          const SizedBox(height: AppDimensions.lg),
          SoftButton(
            key: const ValueKey('details-retry'),
            label: AppStrings.retry,
            icon: Icons.refresh_rounded,
            onPressed: onRetry,
          ),
        ],
      ),
    );
  }
}

/// Fixed bottom buttons; stay in place while the profile scrolls.
/// Call: the Discover video icon's call flow. Message: this partner's chat.
class _BottomActions extends StatefulWidget {
  const _BottomActions({required this.profile});

  final ProfileModel profile;

  @override
  State<_BottomActions> createState() => _BottomActionsState();
}

class _BottomActionsState extends State<_BottomActions> {
  /// The chat is being looked up: another tap is ignored.
  bool _openingChat = false;

  ProfileModel get profile => widget.profile;

  /// Exactly what the Discover video icon does (free call, "Diamonds Ran
  /// Out", Host is Busy, call screen, call log...).
  void _call() {
    if (!profile.isOnline) {
      showPartnerOfflineDialog(
        context,
        partnerName: profile.name,
        avatarUrl: profile.imageUrl,
      );
      return;
    }
    context.read<HomeActions>().startCall(profile);
  }

  /// Automatically sends a "Hello" message from the user, then opens Chat
  /// Details with that exact conversation so the message shows immediately.
  Future<void> _sayHello() async {
    if (_openingChat || profile.id.isEmpty || profile.isBlocked) return;
    AnalyticsService.instance.buttonTap('say_hello');
    FacebookEvents.instance.sayHelloClicked(profile.id);
    setState(() => _openingChat = true);
    String? conversationId;
    try {
      try {
        final sent = await context.read<ChatRepository>().sendUserMessage(
          partnerId: profile.id,
          message: 'Hello',
        );
        if (sent.conversationId.isNotEmpty) {
          conversationId = sent.conversationId;
        }
      } on ApiException catch (e, stack) {
        ChatLog.failure('say hello message failed', e, stack);
        if (e.statusCode == 403 && mounted) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(e.message),
                behavior: SnackBarBehavior.floating,
              ),
            );
          return;
        }
      } catch (e, stack) {
        ChatLog.failure('say hello message failed', e, stack);
      }
      if (!mounted) return;
      await openPartnerChat(
        context,
        partnerId: profile.id,
        name: profile.name,
        avatar: profile.avatarImageUrl ?? '',
        conversationId: conversationId,
      );
    } finally {
      if (mounted) {
        setState(() => _openingChat = false);
      } else {
        _openingChat = false;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (profile.isBlocked) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppDimensions.md,
            0,
            AppDimensions.md,
            AppDimensions.md,
          ),
          child: GlassBar(
            key: const ValueKey('details-blocked-bar'),
            padding: const EdgeInsets.symmetric(
              horizontal: AppDimensions.lg,
              vertical: AppDimensions.md,
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.block_rounded,
                  size: 20,
                  color: Color(0xFFB3123B),
                ),
                const SizedBox(width: AppDimensions.sm),
                Expanded(
                  child: Text(
                    AppStrings.youBlockedPartner,
                    style: AppTypography.bodyBold.copyWith(
                      fontSize: 13.5,
                      color: AppColors.heading,
                    ),
                  ),
                ),
                const SizedBox(width: AppDimensions.sm),
                SizedBox(
                  width: 96,
                  height: 38,
                  child: SoftButton(
                    key: const ValueKey('details-unblock'),
                    label: AppStrings.unblockAction,
                    onPressed: () => showUnblockPartnerDialog(
                      context,
                      partnerId: profile.id,
                      partnerName: profile.name,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppDimensions.md,
          0,
          AppDimensions.md,
          AppDimensions.md,
        ),
        child: GlassBar(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Expanded(
                child: _SayHelloButton(
                  key: const ValueKey('details-say-hello'),
                  isSending: _openingChat,
                  onPressed: _sayHello,
                ),
              ),
              const SizedBox(width: AppDimensions.sm),
              _GiftActionButton(
                key: const ValueKey('details-gift'),
                onPressed: profile.id.isEmpty
                    ? null
                    : () => showSendGiftSheet(
                        context,
                        partnerId: profile.id,
                        partnerName: profile.name,
                      ),
              ),
              const SizedBox(width: AppDimensions.sm),
              Expanded(
                child: PrimaryButton(
                  label: AppStrings.callMe,
                  icon: Icons.videocam_rounded,
                  onPressed: _call,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SayHelloButton extends StatelessWidget {
  const _SayHelloButton({
    super.key,
    required this.onPressed,
    required this.isSending,
  });

  final VoidCallback? onPressed;
  final bool isSending;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(19);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.sayHelloBg,
        borderRadius: radius,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          onTap: isSending ? null : onPressed,
          child: SizedBox(
            height: AppDimensions.buttonHeight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppDimensions.sm),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (isSending)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.sayHelloText,
                      ),
                    )
                  else
                    const Icon(
                      Icons.waving_hand_rounded,
                      size: 19,
                      color: AppColors.sayHelloText,
                    ),
                  const SizedBox(width: 7),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        AppStrings.sayHello,
                        maxLines: 1,
                        style: AppTypography.button.copyWith(
                          color: AppColors.sayHelloText,
                          fontSize: 14.5,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GiftActionButton extends StatelessWidget {
  const _GiftActionButton({super.key, required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(19);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: AppColors.goldGradient,
        borderRadius: radius,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          onTap: onPressed,
          child: Tooltip(
            message: AppStrings.giftButtonLabel,
            child: SizedBox(
              width: AppDimensions.buttonHeight,
              height: AppDimensions.buttonHeight,
              child: Icon(
                Icons.card_giftcard_rounded,
                size: 24,
                color: AppColors.onGold,
                semanticLabel: AppStrings.giftButtonLabel,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
