import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/coin_chip.dart';
import '../../../core/widgets/fade_slide_in.dart';
import '../../../core/widgets/mitra_logo.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/shimmer.dart';
import '../../home/bloc/home_bloc.dart';
import '../../profile/bloc/profile_bloc.dart';
import '../../video_call/view/call_limit_dialog.dart';
import '../../wallet/bloc/diamond_bloc.dart';
import '../bloc/discover_bloc.dart';
import 'discover_card_media.dart';
import 'discover_layout.dart';
import 'discover_profile_card.dart';
import 'favorite_toast.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  final _ScrollTick _scrollTick = _ScrollTick();

  /// Card videos per tab. They live as long as this screen, so scrolling or
  /// switching tabs never reloads them; only pull-to-refresh does.
  final DiscoverVideoCache _exclusiveVideos = DiscoverVideoCache();
  final DiscoverVideoCache _vipVideos = DiscoverVideoCache();

  @override
  void dispose() {
    _tabs.dispose();
    _scrollTick.dispose();
    _exclusiveVideos.dispose();
    _vipVideos.dispose();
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
      child: Column(
        children: [
          const _DiscoverHeader(),
          _DiscoverTabs(controller: _tabs),
          Expanded(
            child: NotificationListener<ScrollNotification>(
              onNotification: (_) {
                _scrollTick.ping();
                return false;
              },
              child: DiscoverScrollTick(
                notifier: _scrollTick,
                child: TabBarView(
                  controller: _tabs,
                  children: [
                    _ProfilesTab(vip: false, videos: _exclusiveVideos),
                    _ProfilesTab(vip: true, videos: _vipVideos),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScrollTick extends ChangeNotifier {
  void ping() => notifyListeners();
}

/// Pill tab switcher; the highlight slides and changes color to gold on VIP.
class _DiscoverTabs extends StatelessWidget {
  const _DiscoverTabs({required this.controller});

  final TabController controller;

  static const double _height = 44;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.background,
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.lg,
        AppDimensions.md,
        AppDimensions.lg,
        0,
      ),
      child: AnimatedBuilder(
        animation: controller.animation!,
        builder: (context, _) {
          final t = controller.animation!.value.clamp(0.0, 1.0);
          return Container(
            height: _height,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Color.lerp(AppColors.pinkTint, AppColors.vipTint, t),
              borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
              border: Border.all(
                color: Color.lerp(AppColors.border, AppColors.goldLight, t)!,
              ),
            ),
            child: Stack(
              children: [
                Align(
                  alignment: Alignment(-1 + 2 * t, 0),
                  child: FractionallySizedBox(
                    widthFactor: 0.5,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Color.lerp(
                              const Color(0xFFFF63AD),
                              AppColors.goldLight,
                              t,
                            )!,
                            Color.lerp(AppColors.pinkDeep, AppColors.gold, t)!,
                          ],
                        ),
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusPill,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Color.lerp(
                              AppColors.pinkDeep,
                              AppColors.gold,
                              t,
                            )!.withValues(alpha: 0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Row(
                  children: [
                    _TabLabel(
                      key: const ValueKey('tab-exclusive'),
                      label: AppStrings.tabExclusive,
                      icon: Icons.auto_awesome_rounded,
                      selected: t < 0.5,
                      selectedColor: Colors.white,
                      onTap: () => controller.animateTo(0),
                    ),
                    _TabLabel(
                      key: const ValueKey('tab-vip'),
                      label: AppStrings.tabVip,
                      icon: Icons.workspace_premium_rounded,
                      selected: t >= 0.5,
                      selectedColor: AppColors.vipDark,
                      onTap: () => controller.animateTo(1),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _TabLabel extends StatelessWidget {
  const _TabLabel({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.selectedColor,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final Color selectedColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? selectedColor : AppColors.textPrimary;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: AppTypography.bodyBold.copyWith(
                    fontSize: 14,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One Discover tab. Both tabs use the Discover API; Exclusive reads
/// [DiscoverBloc] (`isVip=false`), VIP reads [VipDiscoverBloc]
/// (`isVip=true`). The VIP list loads the first time its tab is opened and
/// both keep their data while switching tabs.
class _ProfilesTab extends StatefulWidget {
  const _ProfilesTab({required this.vip, required this.videos});

  final bool vip;
  final DiscoverVideoCache videos;

  @override
  State<_ProfilesTab> createState() => _ProfilesTabState();
}

class _ProfilesTabState extends State<_ProfilesTab> {
  late final DiscoverBloc _bloc = widget.vip
      ? context.read<VipDiscoverBloc>()
      : context.read<DiscoverBloc>();

  @override
  void initState() {
    super.initState();
    if (_bloc.state.status == DiscoverStatus.initial) {
      _bloc.add(const DiscoverLoaded());
    }
    // The VIP lock comes from /users/me: if that failed earlier, ask again
    // (once, when this tab opens) instead of leaving the cards locked.
    if (widget.vip) {
      final profile = context.read<ProfileBloc>();
      if (profile.state.status == ProfileStatus.failure) {
        profile.add(const ProfileLoaded(silent: true));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Everything below reads "the" DiscoverBloc: this tab's own list.
    return BlocProvider<DiscoverBloc>.value(
      value: _bloc,
      child: BlocListener<DiscoverBloc, DiscoverState>(
        // A new list arrived (pull-to-refresh, or a first load / retry):
        // its videos load fresh. Loading more keeps the cached ones.
        listenWhen: (a, b) =>
            b.status == DiscoverStatus.success &&
            (a.status != DiscoverStatus.success ||
                (a.isRefreshing && !b.isRefreshing && b.errorMessage == null)),
        listener: (_, _) => widget.videos.clear(),
        child: DiscoverVideoScope(
          cache: widget.videos,
          child: _TabBody(vip: widget.vip),
        ),
      ),
    );
  }
}

class _TabBody extends StatelessWidget {
  const _TabBody({required this.vip});

  final bool vip;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: vip
          ? const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [AppColors.vipTint, AppColors.background],
              ),
            )
          : const BoxDecoration(color: AppColors.background),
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
            if (state.isLoading) return _DiscoverShimmerGrid(vip: vip);
            if (state.status == DiscoverStatus.failure) {
              return _ErrorView(
                message: state.errorMessage ?? 'Something went wrong.',
                onRetry: () =>
                    context.read<DiscoverBloc>().add(const DiscoverLoaded()),
              );
            }
            return RefreshIndicator(
              color: vip ? AppColors.goldDeep : AppColors.pinkDeep,
              onRefresh: () {
                final bloc = context.read<DiscoverBloc>();
                bloc.add(const DiscoverRefreshed());
                return bloc.stream.firstWhere((s) => !s.isRefreshing);
              },
              child: state.isEmpty
                  ? const _EmptyView()
                  : _ProfileGrid(state: state, vip: vip),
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
    return Container(
      decoration: const BoxDecoration(gradient: AppColors.headerGradient),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: AppDimensions.headerHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppDimensions.lg),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const MitraLogo(fontSize: 24),
                // Same DiamondBloc as the Coins tab (provided by Home).
                BlocBuilder<DiamondBloc, DiamondState>(
                  buildWhen: (a, b) => a.balance != b.balance,
                  builder: (context, state) => CoinChip(
                    coins: state.balance,
                    onTap: () async {
                      final diamonds = context.read<DiamondBloc>();
                      await showDiamondPurchaseDialog(context);
                      // The dialog buys with its own bloc; reload the shared
                      // balance so Discover and Coins show the new number.
                      if (!diamonds.isClosed) {
                        diamonds.add(
                          const DiamondBalanceRequested(silent: true),
                        );
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The profile grid with infinite scrolling.
class _ProfileGrid extends StatefulWidget {
  const _ProfileGrid({required this.state, required this.vip});

  final DiscoverState state;
  final bool vip;

  @override
  State<_ProfileGrid> createState() => _ProfileGridState();
}

class _ProfileGridState extends State<_ProfileGrid> {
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
    // VIP cards stay closed until /users/me says `isVipUnlock: true`: a
    // spinner while it is being checked, the lock when it is false or the
    // request failed (no access without the answer).
    final access = widget.vip
        ? context.select<ProfileBloc, VipAccess>((b) => b.state.vipAccess)
        : VipAccess.unlocked;
    // Pulling past the end (no scroll movement) also asks for more, e.g.
    // after a batch that held only profiles already shown.
    return NotificationListener<OverscrollNotification>(
      onNotification: (n) {
        if (n.overscroll > 0) _loadMoreIfNearBottom();
        return false;
      },
      child: CustomScrollView(
        // Keeps the scroll position when switching tabs and back.
        key: PageStorageKey(widget.vip ? 'discover-vip' : 'discover-exclusive'),
        controller: _controller,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.all(AppDimensions.lg),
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
                    vip: widget.vip,
                    hero: firstIndex[profile.id] == i,
                    locked: widget.vip && access != VipAccess.unlocked,
                    verifying: access == VipAccess.verifying,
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
                  (_, _) => Shimmer(child: _ShimmerCard(vip: widget.vip)),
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
      padding: const EdgeInsets.only(bottom: AppDimensions.xxl),
      child: Center(child: child),
    );
  }
}

/// Skeleton of the grid, same layout and card shape as [_ProfileCard].
class _DiscoverShimmerGrid extends StatelessWidget {
  const _DiscoverShimmerGrid({this.vip = false});

  final bool vip;

  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: GridView.builder(
        key: const ValueKey('discover-shimmer'),
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppDimensions.lg),
        gridDelegate: discoverGridDelegate,
        itemCount: 8,
        itemBuilder: (_, _) => _ShimmerCard(vip: vip),
      ),
    );
  }
}

class _ShimmerCard extends StatelessWidget {
  const _ShimmerCard({this.vip = false});

  final bool vip;

  @override
  Widget build(BuildContext context) {
    // Same shape as DiscoverProfileCard: one full-bleed photo block.
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: vip ? Border.all(color: AppColors.goldLight) : null,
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
          child: const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.people_outline_rounded,
                  size: 56,
                  color: AppColors.pinkSoft,
                ),
                SizedBox(height: AppDimensions.md),
                Text(AppStrings.noProfiles, style: AppTypography.sectionTitle),
                SizedBox(height: 4),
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
