import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/status_indicator.dart';
import '../../../data/models/profile_model.dart';
import '../../home/view/vip_access_dialog.dart';
import '../bloc/discover_bloc.dart';
import '../bloc/discover_video_call_bloc.dart';
import 'discover_card_media.dart';
import 'vip_locked_overlay.dart';

/// Discover grid card: full-bleed photo / preview video with the name,
/// online status and a video-call button over a dark bottom fade. The
/// accent is pink on Exclusive and gold on VIP ([vip]).
class DiscoverProfileCard extends StatelessWidget {
  const DiscoverProfileCard({
    super.key,
    required this.profile,
    required this.index,
    this.vip = false,
    this.hero = true,
    this.locked = false,
    this.verifying = false,
  });

  final ProfileModel profile;

  /// Position in the list: the first cards play their preview video.
  final int index;

  /// VIP tab card (gold accent) instead of Exclusive (pink accent).
  final bool vip;

  /// Whether this card's photo is the Hero shared with Profile Details.
  final bool hero;

  /// A VIP card while VIP access is locked: frosted glass with a lock. A tap
  /// on it opens the "Get VIP Access" dialog (never Partner Details); the
  /// heart and the call button on it do nothing.
  final bool locked;

  /// With [locked]: the VIP status is still being checked (a spinner in
  /// the disc instead of the lock).
  final bool verifying;

  static const double _radius = AppDimensions.radiusMd;

  @override
  Widget build(BuildContext context) {
    final accent = vip ? AppColors.gold : AppColors.pinkDeep;
    return PressableScale(
      onTap: locked
          // Locked: the existing VIP dialog. While the status is still being
          // checked a tap does nothing (it may turn out to be unlocked).
          ? (verifying ? null : () => _showVipDialog(context))
          : () async {
              final bloc = context.read<DiscoverBloc>();
              final updated = await Navigator.of(context)
                  .pushNamed<ProfileModel>(
                    AppRoutes.profileDetails,
                    arguments: profile,
                  );
              // Keep the heart in sync if it was changed on the profile screen.
              if (updated != null) {
                bloc.add(FavoriteSynced(updated.id, updated.isFavorited));
              }
            },
      child: Container(
        key: ValueKey('${vip ? 'vip' : 'exclusive'}-card-${profile.id}'),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(_radius),
          boxShadow: [
            BoxShadow(
              color: (vip ? AppColors.gold : AppColors.purpleMid).withValues(
                alpha: vip ? 0.18 : 0.10,
              ),
              blurRadius: 12,
              offset: const Offset(0, 4),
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
                      colors: [Colors.transparent, Color(0xCC000000)],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: AppDimensions.sm,
              right: AppDimensions.sm,
              child: _FavoriteButton(profile: profile),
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
                  _CallBadge(profile: profile, vip: vip, accent: accent),
                ],
              ),
            ),
            if (locked) VipLockedOverlay(verifying: verifying),
          ],
        ),
      ),
    );
  }
}

/// The VIP dialog for a tap on a locked card. Nothing is opened when another
/// route (e.g. the dialog itself) is already on top of this screen.
Future<void> _showVipDialog(BuildContext context) async {
  if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
  await showVipAccessDialog(context);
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
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.35),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withValues(alpha: 0.6)),
        ),
        child: Icon(
          profile.isFavorited
              ? Icons.favorite_rounded
              : Icons.favorite_border_rounded,
          size: 16,
          color: profile.isFavorited ? AppColors.pink : Colors.white,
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
            fontSize: 15,
            color: Colors.white,
            shadows: _shadow,
          ),
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            StatusDot(isOnline: profile.isOnline, size: 8),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                profile.isOnline ? AppStrings.online : AppStrings.offline,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.captionSmall.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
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
  const _CallBadge({
    required this.profile,
    required this.vip,
    required this.accent,
  });

  final ProfileModel profile;
  final bool vip;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: ValueKey('video-call-${profile.id}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => context.read<DiscoverVideoCallBloc>().add(
        DiscoverVideoCallRequested(profile),
      ),
      child: _badge(),
    );
  }

  Widget _badge() {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        gradient: vip ? AppColors.goldGradient : AppColors.buttonGradient,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.45),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: const Icon(Icons.videocam_rounded, size: 18, color: Colors.white),
    );
  }
}
