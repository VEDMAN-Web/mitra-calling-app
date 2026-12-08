import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/avatars.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../data/models/partner_user.dart';
import '../../outgoing_call/view/outgoing_call_screen.dart';

/// A user's name and photo with a video-call button, used by the Users tab
/// grid and the Home screen's Users preview section.
class UserCallTile extends StatelessWidget {
  const UserCallTile({super.key, required this.user});

  final PartnerUser user;

  @override
  Widget build(BuildContext context) {
    final photo = RingAvatar.imageFor(url: user.avatarUrl);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      // The photo shrinks to whatever space is left after the fixed-size
      // name and call button, so the tile never overflows a narrow cell.
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: 1,
                child: ClipOval(
                  child: photo == null
                      ? LetterAvatar(name: user.name, size: 64, fontSize: 24)
                      : Image(
                          image: photo,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => LetterAvatar(
                            name: user.name,
                            size: 64,
                            fontSize: 24,
                          ),
                        ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            user.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AppTypography.rowTitle,
          ),
          const SizedBox(height: 8),
          PressableScale(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => OutgoingCallScreen(user: user),
              ),
            ),
            child: Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                gradient: AppColors.buttonGradient,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.videocam_rounded,
                size: 18,
                color: AppColors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
