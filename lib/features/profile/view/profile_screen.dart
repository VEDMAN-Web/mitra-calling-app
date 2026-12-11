import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/services/media_picker.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/avatars.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/shimmer_loading.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/models/earnings_models.dart';
import '../../../data/models/partner_profile.dart';
import '../bloc/profile_bloc.dart';
import 'profile_media_detail_screen.dart';
import 'profile_settings_screen.dart';

/// Instagram-style profile: header with settings, avatar + stats, bio, and
/// a Posts / Reels grid (from `partner.assets` / `partner.reels`).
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
  bool _uploadingReel = false;

  Future<void> _addPost() async {
    final bloc = context.read<ProfileBloc>();
    try {
      final paths = await context.read<MediaPicker>().pickMultiImage();
      if (paths.isEmpty) return;
      _uploadingReel = false;
      bloc.add(ProfileMediaUploadRequested(paths: paths, isReel: false));
    } catch (_) {
      if (mounted) AppSnackbar.error(context, AppStrings.photoPickFailed);
    }
  }

  /// Videos only: the picker is the gallery's video chooser.
  Future<void> _addReel() async {
    final bloc = context.read<ProfileBloc>();
    try {
      final path = await context.read<MediaPicker>().pickVideo();
      if (path == null) return;
      _uploadingReel = true;
      bloc.add(ProfileMediaUploadRequested(paths: [path], isReel: true));
    } catch (_) {
      if (mounted) AppSnackbar.error(context, AppStrings.videoPickFailed);
    }
  }

  void _open(PartnerMedia media) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'profile_media_detail'),
        builder: (_) => ProfileMediaDetailScreen(
          media: media,
          isReel: _showReels,
          name: widget.profile.displayName,
          avatarUrl: widget.profile.avatarUrl,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _showReels ? widget.profile.reels : widget.profile.assets;
    return BlocListener<ProfileBloc, ProfileState>(
      listenWhen: (p, c) =>
          p.uploadDone != c.uploadDone ||
          (p.uploadError != c.uploadError && c.uploadError != null),
      listener: (context, state) {
        if (state.uploadError != null) {
          AppSnackbar.error(context, state.uploadError!);
        } else {
          AppSnackbar.show(
            context,
            _uploadingReel ? AppStrings.reelUploaded : AppStrings.postUploaded,
          );
        }
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: _ProfileInfo(
              profile: widget.profile,
              summary: widget.summary,
            ),
          ),
          SliverToBoxAdapter(
            child: _AddMediaBar(onAddPost: _addPost, onAddReel: _addReel),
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
                  // Posts are shown larger (2 per row); reels stay 3 per row.
                  crossAxisCount: _showReels ? 3 : 2,
                  mainAxisSpacing: _showReels ? 6 : 10,
                  crossAxisSpacing: _showReels ? 6 : 10,
                  childAspectRatio: _showReels ? 0.62 : 1,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, i) => _MediaTile(
                    media: items[i],
                    isReel: _showReels,
                    onTap: () => _open(items[i]),
                  ),
                  childCount: items.length,
                ),
              ),
            ),
        ],
      ),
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
                        value: profile.assets.length,
                        label: AppStrings.posts,
                      ),
                    ),
                    Expanded(
                      child: _Stat(
                        value: profile.reels.length,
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
              // Container(
              //   padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              //   decoration: BoxDecoration(
              //     color: profile.isVerified
              //         ? AppColors.successTint
              //         : AppColors.iconTint,
              //     borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
              //   ),
              //   child: Row(
              //     mainAxisSize: MainAxisSize.min,
              //     children: [
              //       if (profile.isVerified) ...[
              //         const Icon(
              //           Icons.verified_rounded,
              //           size: 13,
              //           color: AppColors.success,
              //         ),
              //         const SizedBox(width: 3),
              //       ],
              //       Text(
              //         switch (status) {
              //           VerificationStatus.approved =>
              //             AppStrings.verifiedPartner,
              //           VerificationStatus.inReview => AppStrings.underReview,
              //           VerificationStatus.rejected =>
              //             AppStrings.verificationRejectedBadge,
              //           VerificationStatus.notSubmitted =>
              //             AppStrings.notVerified,
              //         },
              //         style: TextStyle(
              //           fontSize: 11,
              //           fontWeight: FontWeight.w800,
              //           color: profile.isVerified
              //               ? AppColors.success
              //               : AppColors.purpleBright,
              //         ),
              //       ),
              //     ],
              //   ),
              // ),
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

/// "Add Post (+)" and "Add Reel (+)", with upload progress underneath.
class _AddMediaBar extends StatelessWidget {
  const _AddMediaBar({required this.onAddPost, required this.onAddReel});

  final VoidCallback onAddPost;
  final VoidCallback onAddReel;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ProfileBloc, ProfileState>(
      buildWhen: (p, c) =>
          p.isUploading != c.isUploading ||
          p.uploadProgress != c.uploadProgress,
      builder: (context, state) {
        final busy = state.isUploading;
        Widget button({
          required Key key,
          required String label,
          required IconData icon,
          required VoidCallback onTap,
          required bool filled,
        }) {
          final fg = filled ? AppColors.white : AppColors.purpleMid;
          return Expanded(
            child: Opacity(
              opacity: busy ? 0.5 : 1,
              child: PressableScale(
                key: key,
                onTap: busy ? null : onTap,
                scale: 0.97,
                child: Container(
                  height: 48,
                  decoration: BoxDecoration(
                    gradient: filled ? AppColors.purpleButtonGradient : null,
                    color: filled ? null : AppColors.iconTint,
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                    boxShadow: filled
                        ? [
                            BoxShadow(
                              color: AppColors.purpleDeep.withValues(
                                alpha: 0.25,
                              ),
                              blurRadius: 12,
                              offset: const Offset(0, 5),
                            ),
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, size: 20, color: fg),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: fg,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(
            AppDimensions.pagePadding,
            0,
            AppDimensions.pagePadding,
            AppDimensions.md,
          ),
          child: Column(
            children: [
              Row(
                children: [
                  button(
                    key: const Key('add-post'),
                    label: AppStrings.addPost,
                    icon: Icons.add_photo_alternate_rounded,
                    onTap: onAddPost,
                    filled: true,
                  ),
                  const SizedBox(width: 10),
                  button(
                    key: const Key('add-reel'),
                    label: AppStrings.addReel,
                    icon: Icons.video_call_rounded,
                    onTap: onAddReel,
                    filled: false,
                  ),
                ],
              ),
              if (busy) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
                  child: LinearProgressIndicator(
                    value: state.uploadProgress,
                    minHeight: 5,
                  ),
                ),
              ],
            ],
          ),
        );
      },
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
  const _MediaTile({
    required this.media,
    required this.isReel,
    required this.onTap,
  });

  final PartnerMedia media;
  final bool isReel;
  final VoidCallback onTap;

  static const _placeholder = DecoratedBox(
    decoration: BoxDecoration(color: AppColors.iconTint),
    child: Center(
      child: Icon(Icons.image_outlined, size: 32, color: AppColors.purpleMid),
    ),
  );

  @override
  Widget build(BuildContext context) {
    // Posts show their image; reels show a still when the API gives one.
    final imageUrl = isReel ? media.thumbnailUrl : media.url;
    return PressableScale(
      onTap: onTap,
      scale: 0.97,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppDimensions.radiusSm - 4),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (imageUrl == null)
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.purpleDeep, AppColors.purpleBright],
                  ),
                ),
              )
            else
              Image.network(
                imageUrl,
                fit: BoxFit.cover,
                loadingBuilder: (_, child, progress) =>
                    progress == null ? child : _placeholder,
                errorBuilder: (_, _, _) => _placeholder,
              ),
            if (isReel)
              const Center(
                child: Icon(
                  Icons.play_circle_fill_rounded,
                  size: 36,
                  color: AppColors.white,
                ),
              ),
          ],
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

String compactCount(int n) =>
    n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}K' : '$n';
