import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/back_header.dart';
import '../../../core/widgets/blocked_badge.dart';
import '../../../core/widgets/fade_slide_in.dart';
import '../../../core/widgets/network_image_fallback.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/shimmer.dart';
import '../../../core/widgets/soft_button.dart';
import '../../../core/widgets/status_indicator.dart';
import '../../../data/models/profile_model.dart';
import '../../../data/repositories/discover_repository.dart';
import '../../../data/repositories/safety_repository.dart';
import '../../partner_safety/view/unblock_partner_dialog.dart';
import '../../profile_details/view/profile_details_screen.dart';
import '../bloc/favorites_bloc.dart';

const _gridDelegate = SliverGridDelegateWithFixedCrossAxisCount(
  crossAxisCount: 2,
  mainAxisSpacing: AppDimensions.lg,
  crossAxisSpacing: AppDimensions.lg,
  childAspectRatio: 0.62,
);

class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) {
        SafetyRepository? safety;
        try {
          safety = ctx.read<SafetyRepository>();
        } catch (_) {}
        return FavoritesBloc(
          repository: ctx.read<DiscoverRepository>(),
          statusChanges: ctx.read<DiscoverRepository>().partnerStatusChanges,
          blockChanges: safety?.blockChanges,
          reconnected: ctx.read<DiscoverRepository>().reconnected,
        )..add(const FavoritesLoaded());
      },
      child: const _FavoritesView(),
    );
  }
}

class _FavoritesView extends StatefulWidget {
  const _FavoritesView();

  @override
  State<_FavoritesView> createState() => _FavoritesViewState();
}

class _FavoritesViewState extends State<_FavoritesView> {
  bool _leaving = false;

  /// Hands back which hearts changed so Discover can stay in sync.
  void _leave() {
    if (_leaving) return;
    _leaving = true;
    Navigator.of(context).pop(context.read<FavoritesBloc>().state.changes);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: Column(
          children: [
            BackHeader(
              title: AppStrings.favoritesTitle,
              onBack: _leave,
              backKey: const ValueKey('favorites-back'),
            ),
            Expanded(
              child: BlocConsumer<FavoritesBloc, FavoritesState>(
                // A refresh error while profiles are on screen: tell the user.
                listenWhen: (a, b) =>
                    a.errorMessage != b.errorMessage &&
                    b.errorMessage != null &&
                    b.status == FavoritesStatus.success,
                listener: (context, state) => ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      content: Text(state.errorMessage!),
                      behavior: SnackBarBehavior.floating,
                    ),
                  ),
                builder: (context, state) {
                  if (state.isLoading) return const _FavoritesShimmerGrid();
                  if (state.status == FavoritesStatus.failure) {
                    return _MessageView(
                      icon: Icons.cloud_off_rounded,
                      title: state.errorMessage ?? '',
                      onRetry: () => context.read<FavoritesBloc>().add(
                        const FavoritesLoaded(),
                      ),
                    );
                  }
                  return RefreshIndicator(
                    color: AppColors.pinkDeep,
                    onRefresh: () {
                      final bloc = context.read<FavoritesBloc>();
                      bloc.add(const FavoritesRefreshed());
                      return bloc.stream.firstWhere((s) => !s.isRefreshing);
                    },
                    child: state.isEmpty
                        ? const _EmptyView()
                        : _FavoritesGrid(state: state),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FavoritesGrid extends StatefulWidget {
  const _FavoritesGrid({required this.state});

  final FavoritesState state;

  @override
  State<_FavoritesGrid> createState() => _FavoritesGridState();
}

class _FavoritesGridState extends State<_FavoritesGrid> {
  static const double _loadMoreThreshold = 300;

  final ScrollController _controller = ScrollController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onScroll);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onScroll() {
    final position = _controller.position;
    if (position.pixels >= position.maxScrollExtent - _loadMoreThreshold) {
      context.read<FavoritesBloc>().add(const FavoritesLoadMore());
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return CustomScrollView(
      controller: _controller,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(AppDimensions.lg),
          sliver: SliverGrid(
            gridDelegate: _gridDelegate,
            delegate: SliverChildBuilderDelegate((_, i) {
              final profile = state.profiles[i];
              return FadeSlideIn(
                key: ValueKey(profile.id),
                delay: Duration(
                  milliseconds: (i % 2) * 70 + (i ~/ 2).clamp(0, 3) * 60,
                ),
                child: _FavoriteCard(profile: profile),
              );
            }, childCount: state.profiles.length),
          ),
        ),
        SliverToBoxAdapter(child: _GridFooter(state: state)),
      ],
    );
  }
}

class _GridFooter extends StatelessWidget {
  const _GridFooter({required this.state});

  final FavoritesState state;

  @override
  Widget build(BuildContext context) {
    final Widget child;
    if (state.isLoadingMore) {
      child = const SizedBox(
        key: ValueKey('favorites-loading-more'),
        width: 24,
        height: 24,
        child: CircularProgressIndicator(
          strokeWidth: 2.4,
          color: AppColors.pinkDeep,
        ),
      );
    } else if (state.loadMoreFailed) {
      child = TextButton(
        onPressed: () =>
            context.read<FavoritesBloc>().add(const FavoritesLoadMore()),
        child: Text(
          AppStrings.loadMoreFailed,
          style: AppTypography.bodyBold.copyWith(
            fontSize: 12,
            color: AppColors.pinkDeep,
          ),
        ),
      );
    } else {
      child = const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: AppDimensions.xxl),
      child: Center(child: child),
    );
  }
}

class _FavoriteCard extends StatelessWidget {
  const _FavoriteCard({required this.profile});

  final ProfileModel profile;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: () async {
        final bloc = context.read<FavoritesBloc>();
        // Opens the existing details screen with this profile.
        final updated = await Navigator.of(
          context,
        ).pushNamed<ProfileModel>(AppRoutes.profileDetails, arguments: profile);
        if (updated != null) bloc.add(FavoriteProfileSynced(updated));
      },
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
          boxShadow: [
            BoxShadow(
              color: AppColors.purpleMid.withValues(alpha: 0.08),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Hero(
                    tag: profileHeroTag(profile.id),
                    child: NetworkImageFallback(url: profile.avatarImageUrl),
                  ),
                  Positioned(
                    top: AppDimensions.sm,
                    right: AppDimensions.sm,
                    child: Container(
                      key: ValueKey('favorite-state-${profile.id}'),
                      width: 26,
                      height: 26,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        profile.isFavorited
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        size: 14,
                        color: AppColors.pinkDeep,
                      ),
                    ),
                  ),
                  if (profile.isBlocked)
                    Positioned(
                      top: AppDimensions.sm,
                      left: AppDimensions.sm,
                      child: BlockedBadge(
                        key: ValueKey('favorite-blocked-${profile.id}'),
                        compact: true,
                      ),
                    ),
                  if (!profile.isBlocked)
                    Positioned(
                      left: AppDimensions.md,
                      bottom: AppDimensions.md,
                      child: StatusDot(isOnline: profile.isOnline, size: 16),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppDimensions.lg,
                AppDimensions.md,
                AppDimensions.lg,
                AppDimensions.lg,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    profile.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyBold.copyWith(
                      fontSize: 14,
                      color: AppColors.heading,
                    ),
                  ),
                  if (profile.isBlocked) ...[
                    const SizedBox(height: AppDimensions.sm),
                    SizedBox(
                      width: double.infinity,
                      height: 32,
                      child: SoftButton(
                        key: ValueKey('favorite-unblock-${profile.id}'),
                        label: AppStrings.unblockAction,
                        onPressed: () => showUnblockPartnerDialog(
                          context,
                          partnerId: profile.id,
                          partnerName: profile.name,
                        ),
                      ),
                    ),
                  ] else if (profile.languages.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      profile.languages.join(' • '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.captionSmall.copyWith(
                        color: AppColors.sayHelloText,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  if (!profile.isBlocked && profile.bio.isNotEmpty) ...[
                    const SizedBox(height: AppDimensions.xs),
                    Text(
                      profile.bio,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.captionSmall,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Skeleton of the grid, same layout and card shape as [_FavoriteCard].
class _FavoritesShimmerGrid extends StatelessWidget {
  const _FavoritesShimmerGrid();

  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: GridView.builder(
        key: const ValueKey('favorites-shimmer'),
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppDimensions.lg),
        gridDelegate: _gridDelegate,
        itemCount: 6,
        itemBuilder: (_, _) => Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
          ),
          clipBehavior: Clip.antiAlias,
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: ShimmerBox(radius: 0, width: double.infinity)),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  AppDimensions.lg,
                  AppDimensions.md,
                  AppDimensions.lg,
                  AppDimensions.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ShimmerBox(width: 90, height: 14),
                    SizedBox(height: AppDimensions.sm),
                    ShimmerBox(width: 70, height: 10),
                    SizedBox(height: AppDimensions.sm),
                    ShimmerBox(width: double.infinity, height: 10),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView();

  @override
  Widget build(BuildContext context) {
    // A scrollable so pull-to-refresh works on the empty state.
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.5,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppDimensions.xxxl,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.favorite_border_rounded,
                    size: 56,
                    color: AppColors.pinkSoft,
                  ),
                  const SizedBox(height: AppDimensions.md),
                  Text(
                    AppStrings.noFavorites,
                    style: AppTypography.sectionTitle,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    AppStrings.noFavoritesHint,
                    textAlign: TextAlign.center,
                    style: AppTypography.screenSubtitle,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MessageView extends StatelessWidget {
  const _MessageView({
    required this.icon,
    required this.title,
    required this.onRetry,
  });

  final IconData icon;
  final String title;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppDimensions.xxxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: AppColors.pinkSoft),
            const SizedBox(height: AppDimensions.md),
            Text(
              title,
              textAlign: TextAlign.center,
              style: AppTypography.body.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppDimensions.xl),
            SizedBox(
              width: 160,
              child: PrimaryButton(label: AppStrings.retry, onPressed: onRetry),
            ),
          ],
        ),
      ),
    );
  }
}
