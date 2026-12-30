import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/coin_chip.dart';
import '../../../core/widgets/fade_slide_in.dart';
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/mitra_logo.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/shimmer.dart';
import '../../home/bloc/home_bloc.dart';
import '../../video_call/view/call_limit_dialog.dart';
import '../../wallet/bloc/diamond_bloc.dart';
import '../bloc/discover_bloc.dart';
import 'discover_card_media.dart';
import 'discover_layout.dart';
import 'discover_profile_card.dart';
import 'discover_spotlight_tour.dart';
import 'favorite_toast.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final _ScrollTick _scrollTick = _ScrollTick();

  /// Card videos. They live as long as this screen, so scrolling never
  /// reloads them; only pull-to-refresh does.
  final DiscoverVideoCache _videos = DiscoverVideoCache();

  @override
  void initState() {
    super.initState();
    final bloc = context.read<DiscoverBloc>();
    if (bloc.state.status == DiscoverStatus.initial) {
      bloc.add(const DiscoverLoaded());
    }
  }

  @override
  void dispose() {
    _scrollTick.dispose();
    _videos.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Home keeps every bottom tab alive; stop videos and animations here
    // while another bottom tab is showing.
    final onScreen = context.select<HomeBloc, bool>(
      (bloc) => bloc.state.tabIndex == 0,
    );
    return TickerMode(
      enabled: onScreen,
      child: SoftBackdrop(
        child: Column(
          children: [
            const _DiscoverHeader(),
            Expanded(
              child: NotificationListener<ScrollNotification>(
                onNotification: (_) {
                  _scrollTick.ping();
                  return false;
                },
                child: DiscoverScrollTick(
                  notifier: _scrollTick,
                  child: BlocListener<DiscoverBloc, DiscoverState>(
                    // A new list arrived (pull-to-refresh, or a first load /
                    // retry): its videos load fresh. Loading more keeps the
                    // cached ones.
                    listenWhen: (a, b) =>
                        b.status == DiscoverStatus.success &&
                        (a.status != DiscoverStatus.success ||
                            (a.isRefreshing &&
                                !b.isRefreshing &&
                                b.errorMessage == null)),
                    listener: (_, _) => _videos.clear(),
                    child: DiscoverVideoScope(
                      cache: _videos,
                      child: const _TabBody(),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScrollTick extends ChangeNotifier {
  void ping() => notifyListeners();
}

class _TabBody extends StatelessWidget {
  const _TabBody();

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: BlocListener<DiscoverBloc, DiscoverState>(
        listenWhen: (a, b) => a.toast != b.toast && b.toast != null,
        listener: (context, state) => showFavoriteToast(context, state.toast!),
        child: BlocConsumer<DiscoverBloc, DiscoverState>(
          // A refresh error while profiles are on screen: tell the user.
          listenWhen: (a, b) =>
              a.errorMessage != b.errorMessage &&
              b.errorMessage != null &&
              b.status == DiscoverStatus.success,
          listener: (context, state) => ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(state.errorMessage!),
                behavior: SnackBarBehavior.floating,
              ),
            ),
          builder: (context, state) {
            if (state.isLoading) return const _DiscoverShimmerGrid();
            if (state.status == DiscoverStatus.failure) {
              return _ErrorView(
                message: state.errorMessage ?? AppStrings.somethingWentWrong,
                onRetry: () =>
                    context.read<DiscoverBloc>().add(const DiscoverLoaded()),
              );
            }
            if (state.status == DiscoverStatus.success &&
                state.profiles.isNotEmpty) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!context.mounted) return;
                DiscoverSpotlightTour.onDiscoverLoaded(
                  context,
                  canShow: () =>
                      context.mounted &&
                      context.read<HomeBloc>().state.tabIndex == 0,
                );
              });
            }
            return RefreshIndicator(
              color: AppColors.pinkDeep,
              onRefresh: () {
                final bloc = context.read<DiscoverBloc>();
                bloc.add(const DiscoverRefreshed());
                return bloc.stream.firstWhere((s) => !s.isRefreshing);
              },
              child: state.isEmpty
                  ? const _EmptyView()
                  : _ProfileGrid(state: state),
            );
          },
        ),
      ),
    );
  }
}

class _DiscoverHeader extends StatelessWidget {
  const _DiscoverHeader();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: SizedBox(
        height: AppDimensions.headerHeight,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimensions.lg),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Flexible(
                child: MitraLogo(fontSize: 24, color: AppColors.heading),
              ),
              const SizedBox(width: AppDimensions.md),
              // Same DiamondBloc as the Coins tab (provided by Home).
              KeyedSubtree(
                key: DiscoverSpotlightTour.diamondChipKey,
                child: BlocBuilder<DiamondBloc, DiamondState>(
                  buildWhen: (a, b) => a.balance != b.balance,
                  builder: (context, state) => CoinChip(
                    coins: state.balance,
                    onTap: () async {
                      final diamonds = context.read<DiamondBloc>();
                      final purchasedBalance = await showDiamondPurchaseDialog(
                        context,
                      );
                      // The dialog buys with its own bloc; publish & reload
                      // so Discover, Coins, Profile, and open chats update
                      // immediately.
                      if (!diamonds.isClosed) {
                        if (purchasedBalance != null) {
                          diamonds.add(DiamondBalanceUpdated(purchasedBalance));
                        }
                        diamonds.add(
                          const DiamondBalanceRequested(silent: true),
                        );
                      }
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The profile grid with infinite scrolling.
class _ProfileGrid extends StatefulWidget {
  const _ProfileGrid({required this.state});

  final DiscoverState state;

  @override
  State<_ProfileGrid> createState() => _ProfileGridState();
}

class _ProfileGridState extends State<_ProfileGrid> {
  static const double _loadMoreThreshold = 600;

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

  void _onScroll() => _loadMoreIfNearBottom();

  /// Asks for the next batch when the end of the list is close. The bloc
  /// ignores the call while a request is running or once hasMore is false.
  void _loadMoreIfNearBottom() {
    if (!mounted || !_controller.hasClients) return;
    final position = _controller.position;
    if (position.pixels >= position.maxScrollExtent - _loadMoreThreshold) {
      context.read<DiscoverBloc>().add(const DiscoverLoadMore());
    }
  }

  @override
  void didUpdateWidget(_ProfileGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A batch just landed but the list still ends on screen (short batch or
    // duplicates filtered out): keep filling without waiting for a scroll.
    final finished =
        oldWidget.state.isLoadingMore && !widget.state.isLoadingMore;
    final grew = widget.state.profiles.length > oldWidget.state.profiles.length;
    if (finished && grew && widget.state.hasMore) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _loadMoreIfNearBottom(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    // The API can return the same person more than once and every result is
    // shown; only the first card of a person carries the Hero image (Hero
    // tags must be unique on a screen).
    final firstIndex = <String, int>{};
    for (var i = 0; i < state.profiles.length; i++) {
      firstIndex.putIfAbsent(state.profiles[i].id, () => i);
    }
    // Pulling past the end (no scroll movement) also asks for more, e.g.
    // after a batch that held only profiles already shown.
    return NotificationListener<OverscrollNotification>(
      onNotification: (n) {
        if (n.overscroll > 0) _loadMoreIfNearBottom();
        return false;
      },
      child: CustomScrollView(
        // Keeps the scroll position when switching tabs and back.
        key: const PageStorageKey('discover-exclusive'),
        controller: _controller,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              AppDimensions.lg,
              AppDimensions.sm,
              AppDimensions.lg,
              AppDimensions.lg,
            ),
            sliver: SliverGrid(
              gridDelegate: discoverGridDelegate,
              delegate: SliverChildBuilderDelegate((_, i) {
                final profile = state.profiles[i];
                return FadeSlideIn(
                  // Index + id: unique even when a profile repeats.
                  key: ValueKey('$i-${profile.id}'),
                  delay: Duration(
                    milliseconds: (i % 2) * 70 + (i ~/ 2).clamp(0, 3) * 60,
                  ),
                  child: DiscoverProfileCard(
                    profile: profile,
                    index: i,
                    hero: firstIndex[profile.id] == i,
                  ),
                );
              }, childCount: state.profiles.length),
            ),
          ),
          // Next batch: a row of skeleton cards under the existing ones.
          if (state.isLoadingMore)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                AppDimensions.lg,
                0,
                AppDimensions.lg,
                AppDimensions.lg,
              ),
              sliver: SliverGrid(
                key: const ValueKey('discover-more-shimmer'),
                gridDelegate: discoverGridDelegate,
                delegate: SliverChildBuilderDelegate(
                  (_, _) => Shimmer(child: const _ShimmerCard()),
                  childCount: 2,
                ),
              ),
            ),
          SliverToBoxAdapter(child: _GridFooter(state: state)),
        ],
      ),
    );
  }
}

class _GridFooter extends StatelessWidget {
  const _GridFooter({required this.state});

  final DiscoverState state;

  @override
  Widget build(BuildContext context) {
    final Widget child;
    if (state.loadMoreFailed) {
      child = TextButton(
        onPressed: () =>
            context.read<DiscoverBloc>().add(const DiscoverLoadMore()),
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
      // Room for the floating bottom bar.
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      child: Center(child: child),
    );
  }
}

/// Skeleton of the grid, same layout and card shape as [_ProfileCard].
class _DiscoverShimmerGrid extends StatelessWidget {
  const _DiscoverShimmerGrid();

  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: GridView.builder(
        key: const ValueKey('discover-shimmer'),
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppDimensions.lg,
          AppDimensions.sm,
          AppDimensions.lg,
          AppDimensions.lg,
        ),
        gridDelegate: discoverGridDelegate,
        itemCount: 8,
        itemBuilder: (_, _) => const _ShimmerCard(),
      ),
    );
  }
}

class _ShimmerCard extends StatelessWidget {
  const _ShimmerCard();

  @override
  Widget build(BuildContext context) {
    // Same shape as DiscoverProfileCard: one full-bleed photo block.
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      ),
      clipBehavior: Clip.antiAlias,
      child: const ShimmerBox(radius: 0, width: double.infinity),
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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.people_outline_rounded,
                  size: 56,
                  color: AppColors.pinkSoft,
                ),
                const SizedBox(height: AppDimensions.md),
                Text(AppStrings.noProfiles, style: AppTypography.sectionTitle),
                const SizedBox(height: 4),
                Text(
                  AppStrings.noProfilesHint,
                  style: AppTypography.screenSubtitle,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppDimensions.xxxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 56,
              color: AppColors.pinkSoft,
            ),
            const SizedBox(height: AppDimensions.md),
            Text(
              message,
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
