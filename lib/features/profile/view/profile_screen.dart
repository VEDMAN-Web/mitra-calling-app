import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/avatars.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/shimmer_loading.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/models/earnings_models.dart';
import '../../../data/models/partner_profile.dart';
import '../bloc/profile_bloc.dart';
import 'profile_media.dart';
import 'profile_media_detail_screen.dart';
import 'profile_settings_screen.dart';

/// Instagram-style profile: header with settings, avatar + stats, bio, and
/// a Posts / Reels grid (placeholder media for now).
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.onOpenAvailability});

  /// Availability lives on the Home tab's online toggle.
  final VoidCallback onOpenAvailability;

  void _openSettings(BuildContext context) {
    final bloc = context.read<ProfileBloc>();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'profile_settings'),
        builder: (_) => BlocProvider.value(
          value: bloc,
          child: ProfileSettingsScreen(onOpenAvailability: onOpenAvailability),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LightBackground(
      child: SafeArea(
        bottom: false,
        child: ContentWidth(
          child: BlocConsumer<ProfileBloc, ProfileState>(
            listenWhen: (p, c) =>
                (!p.loggedOut && c.loggedOut) ||
                (p.logoutError != c.logoutError && c.logoutError != null),
            listener: (context, state) {
              if (state.loggedOut) {
                AppSnackbar.show(context, AppStrings.loggedOut);
                // Drop every screen so Back can't return to the app.
                Navigator.of(context)
                    .pushNamedAndRemoveUntil(AppRoutes.login, (_) => false);
              } else {
                AppSnackbar.error(context, state.logoutError!);
              }
            },
            builder: (context, state) {
              final bloc = context.read<ProfileBloc>();
              final profile = state.profile;
              return Column(
                children: [
                  _Header(
                    title: profile == null || profile.displayName.isEmpty
                        ? AppStrings.myProfile
                        : profile.displayName,
                    onSettings: () => _openSettings(context),
                  ),
                  Expanded(
                    child: state.hasData
                        ? RefreshIndicator(
                            onRefresh: () async {
                              bloc.add(const ProfileStarted());
                              await bloc.stream.firstWhere(
                                (s) => !s.isRefreshing,
                              );
                            },
                            child: _Content(
                              profile: state.profile!,
                              summary: state.summary!,
                            ),
                          )
                        : state.error != null
                        ? ErrorRetryView(
                            message: state.error!,
                            onRetry: () => bloc.add(const ProfileStarted()),
                          )
                        : const _ProfileSkeleton(),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.title, required this.onSettings});

  final String title;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: AppDimensions.appBarHeight,
      child: Padding(
        padding: const EdgeInsets.only(
          left: AppDimensions.pagePadding,
          right: AppDimensions.md,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppColors.heading,
                ),
              ),
            ),
            PressableScale(
              key: const Key('profile-settings'),
              onTap: onSettings,
              child: Container(
                width: 42,
                height: 42,
                decoration: const BoxDecoration(
                  color: AppColors.iconTint,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.settings_rounded,
                  size: 22,
                  color: AppColors.purpleMid,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Content extends StatefulWidget {
  const _Content({required this.profile, required this.summary});

  final PartnerProfile profile;
  final DashboardSummary summary;

  @override
  State<_Content> createState() => _ContentState();
}

class _ContentState extends State<_Content> {
  bool _showReels = false;

  void _open(ProfileMedia media) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'profile_media_detail'),
        builder: (_) => ProfileMediaDetailScreen(
          media: media,
          name: widget.profile.displayName,
          avatarUrl: widget.profile.avatarUrl,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _showReels ? dummyReels : dummyPosts;
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: _ProfileInfo(profile: widget.profile, summary: widget.summary),
        ),
        SliverToBoxAdapter(
          child: _MediaTabs(
            showReels: _showReels,
            onChanged: (v) => setState(() => _showReels = v),
          ),
        ),
        if (items.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Text(
                _showReels ? AppStrings.noReelsYet : AppStrings.noPostsYet,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              AppDimensions.pagePadding,
              AppDimensions.md,
              AppDimensions.pagePadding,
              AppDimensions.xxl,
            ),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
                childAspectRatio: _showReels ? 0.62 : 1,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, i) =>
                    _MediaTile(media: items[i], onTap: () => _open(items[i])),
                childCount: items.length,
              ),
            ),
          ),
      ],
    );
  }
}

class _ProfileInfo extends StatelessWidget {
  const _ProfileInfo({required this.profile, required this.summary});

  final PartnerProfile profile;
  final DashboardSummary summary;

  @override
  Widget build(BuildContext context) {
    final navigator = Navigator.of(context);
    final bloc = context.read<ProfileBloc>();
    final status = profile.verificationStatus;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.pagePadding,
        AppDimensions.sm,
        AppDimensions.pagePadding,
        AppDimensions.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  RingAvatar(
                    image: RingAvatar.imageFor(url: profile.avatarUrl),
                    size: 92,
                    ringWidth: 3.5,
                    ringColor: AppColors.pinkSoft,
                  ),
                  if (profile.isOnline)
                    Positioned(
                      right: 4,
                      bottom: 4,
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: AppColors.online,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.white, width: 3),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: AppDimensions.lg),
              Expanded(
                child: Row(
                  children: [
                    Expanded(
                      child: _Stat(
                        value: dummyPosts.length,
                        label: AppStrings.posts,
                      ),
                    ),
                    Expanded(
                      child: _Stat(
                        value: dummyReels.length,
                        label: AppStrings.reels,
                      ),
                    ),
                    Expanded(
                      child: _Stat(
                        value: summary.callsCompleted,
                        label: AppStrings.calls,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(
                profile.age == null
                    ? profile.displayName
                    : '${profile.displayName}, ${profile.age}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.heading,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: profile.isVerified
                      ? AppColors.successTint
                      : AppColors.iconTint,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (profile.isVerified) ...[
                      const Icon(
                        Icons.verified_rounded,
                        size: 13,
                        color: AppColors.success,
                      ),
                      const SizedBox(width: 3),
                    ],
                    Text(
                      switch (status) {
                        VerificationStatus.approved =>
                          AppStrings.verifiedPartner,
                        VerificationStatus.inReview => AppStrings.underReview,
                        VerificationStatus.rejected =>
                          AppStrings.verificationRejectedBadge,
                        VerificationStatus.notSubmitted =>
                          AppStrings.notVerified,
                      },
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: profile.isVerified
                            ? AppColors.success
                            : AppColors.purpleBright,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${AppStrings.partnerIdPrefix}${profile.partnerId}',
            style: const TextStyle(
              fontSize: 11.5,
              color: AppColors.textSecondary,
            ),
          ),
          if (profile.about.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              profile.about,
              style: const TextStyle(
                fontSize: 14,
                height: 1.4,
                color: AppColors.heading,
              ),
            ),
          ],
          if (profile.languages.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final l in profile.languages)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.chipBg,
                      borderRadius: BorderRadius.circular(
                        AppDimensions.radiusPill,
                      ),
                    ),
                    child: Text(
                      l,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.chipText,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          PressableScale(
            onTap: () async {
              await navigator.pushNamed(
                AppRoutes.createProfile,
                arguments: true,
              );
              bloc.add(const ProfileStarted());
            },
            child: Container(
              height: 40,
              width: double.infinity,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.iconTint,
                borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
              ),
              child: const Text(
                AppStrings.editProfile,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.purpleMid,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            compactCount(value),
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: AppColors.heading,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Posts / Reels switcher with a gradient underline on the active tab.
class _MediaTabs extends StatelessWidget {
  const _MediaTabs({required this.showReels, required this.onChanged});

  final bool showReels;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget tab({
      required Key key,
      required IconData icon,
      required String label,
      required bool selected,
      required bool reels,
    }) {
      final color = selected ? AppColors.purpleMid : AppColors.textSecondary;
      return Expanded(
        child: PressableScale(
          key: key,
          onTap: () => onChanged(reels),
          scale: 0.97,
          child: Container(
            height: 46,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: selected ? AppColors.pinkDeep : Colors.transparent,
                  width: 2.5,
                ),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 22, color: color),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      child: Row(
        children: [
          tab(
            key: const Key('profile-tab-posts'),
            icon: Icons.grid_on_rounded,
            label: AppStrings.posts,
            selected: !showReels,
            reels: false,
          ),
          tab(
            key: const Key('profile-tab-reels'),
            icon: Icons.play_circle_outline_rounded,
            label: AppStrings.reels,
            selected: showReels,
            reels: true,
          ),
        ],
      ),
    );
  }
}

class _MediaTile extends StatelessWidget {
  const _MediaTile({required this.media, required this.onTap});

  final ProfileMedia media;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      scale: 0.97,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppDimensions.radiusSm - 4),
        child: DecoratedBox(
          decoration: BoxDecoration(gradient: media.gradient),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Center(
                child: Icon(
                  media.icon,
                  size: 40,
                  color: AppColors.white.withValues(alpha: 0.35),
                ),
              ),
              if (media.isReel) ...[
                const Positioned(
                  top: 6,
                  right: 6,
                  child: Icon(
                    Icons.movie_creation_rounded,
                    size: 16,
                    color: AppColors.white,
                  ),
                ),
                Positioned(
                  left: 6,
                  bottom: 6,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.play_arrow_rounded,
                        size: 16,
                        color: AppColors.white,
                      ),
                      Text(
                        compactCount(media.views),
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileSkeleton extends StatelessWidget {
  const _ProfileSkeleton();

  @override
  Widget build(BuildContext context) {
    return AppShimmer(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppDimensions.pagePadding,
          16,
          AppDimensions.pagePadding,
          AppDimensions.xxl,
        ),
        children: const [
          Row(
            children: [
              ShimmerBox(width: 92, height: 92, circle: true),
              SizedBox(width: 16),
              Expanded(child: ShimmerBox(height: 40, radius: 12)),
            ],
          ),
          SizedBox(height: 16),
          ShimmerBox(width: 160, height: 20, radius: 8),
          SizedBox(height: 10),
          ShimmerBox(height: 14, radius: 8),
          SizedBox(height: 20),
          ShimmerBox(height: 220, radius: AppDimensions.radiusMd),
        ],
      ),
    );
  }
}
