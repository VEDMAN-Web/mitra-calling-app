import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/status_indicator.dart';
import '../../../data/models/profile_model.dart';
import '../bloc/discover_bloc.dart';
import '../bloc/discover_video_call_bloc.dart';
import 'discover_card_media.dart';
import 'discover_spotlight_tour.dart';
import 'partner_offline_dialog.dart';

/// Discover grid card: full-bleed photo / preview video with the name,
/// online status and a video-call button over a dark bottom fade.
class DiscoverProfileCard extends StatelessWidget {
  const DiscoverProfileCard({
    super.key,
    required this.profile,
    required this.index,
    this.hero = true,
  });

  final ProfileModel profile;

  /// Position in the list: the first cards play their preview video.
  final int index;

  /// Whether this card's photo is the Hero shared with Profile Details.
  final bool hero;

  static const double _radius = AppDimensions.radiusMd;

  @override
  Widget build(BuildContext context) {
    const accent = AppColors.pinkDeep;
    return PressableScale(
      onTap: () async {
        final bloc = context.read<DiscoverBloc>();
        final updated = await Navigator.of(
          context,
        ).pushNamed<ProfileModel>(AppRoutes.profileDetails, arguments: profile);
        // Keep the heart in sync if it was changed on the profile screen.
        if (updated != null) {
          bloc.add(FavoriteSynced(updated.id, updated.isFavorited));
        }
      },
      child: Container(
        key: ValueKey('exclusive-card-${profile.id}'),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(_radius),
          boxShadow: [
            BoxShadow(
              color: AppColors.navy.withValues(alpha: 0.16),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            DiscoverCardMedia(profile: profile, index: index, hero: hero),
            // Bottom fade so the white text stays readable on any photo.
            const Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0.5, 1],
                      colors: [Color(0x001A082C), Color(0xDB1A082C)],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: AppDimensions.sm,
              right: AppDimensions.sm,
              child: index == 0
                  ? KeyedSubtree(
                      key: DiscoverSpotlightTour.firstFavoriteButtonKey,
                      child: _FavoriteButton(profile: profile),
                    )
                  : _FavoriteButton(profile: profile),
            ),
            Positioned(
              left: AppDimensions.md,
              right: AppDimensions.sm,
              bottom: AppDimensions.md,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(child: _NameAndStatus(profile: profile)),
                  const SizedBox(width: AppDimensions.xs),
                  index == 0
                      ? KeyedSubtree(
                          key: DiscoverSpotlightTour.firstCallButtonKey,
                          child: _CallBadge(profile: profile, accent: accent),
                        )
                      : _CallBadge(profile: profile, accent: accent),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FavoriteButton extends StatelessWidget {
  const _FavoriteButton({required this.profile});

  final ProfileModel profile;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: ValueKey('favorite-${profile.id}'),
      behavior: HitTestBehavior.opaque,
      onTap: () =>
          context.read<DiscoverBloc>().add(FavoriteToggled(profile.id)),
      child: Container(
        width: 38,
        height: 38,
        decoration: Glass.onPhoto(),
        // The heart pops when it changes.
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          switchInCurve: Curves.easeOutBack,
          transitionBuilder: (child, animation) =>
              ScaleTransition(scale: animation, child: child),
          child: Icon(
            profile.isFavorited
                ? Icons.favorite_rounded
                : Icons.favorite_border_rounded,
            key: ValueKey(profile.isFavorited),
            size: 19,
            color: profile.isFavorited ? AppColors.pink : Colors.white,
          ),
        ),
      ),
    );
  }
}

class _NameAndStatus extends StatelessWidget {
  const _NameAndStatus({required this.profile});

  final ProfileModel profile;

  static const _shadow = [Shadow(color: Color(0x66000000), blurRadius: 4)];

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          profile.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.bodyBold.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: Colors.white,
            shadows: _shadow,
          ),
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            StatusDot(isOnline: profile.isOnline, size: 8),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                profile.isOnline ? AppStrings.online : AppStrings.offline,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.captionSmall.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  shadows: _shadow,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Round video-call badge: starts a video call with this card's partner
/// (free the first time, then through the "Diamonds Ran Out" dialog).
class _CallBadge extends StatelessWidget {
  const _CallBadge({required this.profile, required this.accent});

  final ProfileModel profile;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: ValueKey('video-call-${profile.id}'),
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (!profile.isOnline) {
          showPartnerOfflineDialog(
            context,
            partnerName: profile.name,
            avatarUrl: profile.selfieUrl,
          );
          return;
        }
        context.read<DiscoverVideoCallBloc>().add(
          DiscoverVideoCallRequested(profile),
        );
      },
      child: _badge(MediaQuery.sizeOf(context).width < 380 ? 38 : 46),
    );
  }

  /// [size]: smaller on narrow phones, so the name keeps its room.
  Widget _badge(double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: profile.isOnline ? AppColors.buttonGradient : null,
        color: profile.isOnline ? null : Colors.white.withValues(alpha: 0.3),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.5)),
        boxShadow: [
          if (profile.isOnline)
            BoxShadow(
              color: accent.withValues(alpha: 0.5),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
        ],
      ),
      child: Icon(Icons.videocam_rounded, size: size / 2, color: Colors.white),
    );
  }
}
