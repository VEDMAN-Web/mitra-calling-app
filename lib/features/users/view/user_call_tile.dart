import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/avatars.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../data/models/partner_user.dart';
import '../../outgoing_call/view/outgoing_call_screen.dart';
import '../../outgoing_call/view/user_busy_dialog.dart';
import '../../safety/view/user_safety_actions.dart';
import '../bloc/users_bloc.dart';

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
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd + 6),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.purpleBright.withValues(alpha: 0.12),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // Soft brand tint behind the photo.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 74,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppColors.pinkTint,
                    AppColors.pinkTint.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
            // The photo shrinks to whatever space is left after the
            // fixed-size name and call button, so the tile never overflows
            // a narrow cell.
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: Container(
                        padding: const EdgeInsets.all(2.5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: AppColors.buttonGradient,
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.pink.withValues(alpha: 0.3),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(
                            color: AppColors.white,
                            shape: BoxShape.circle,
                          ),
                          child: ClipOval(
                            child: photo == null
                                ? LetterAvatar(
                                    name: user.name,
                                    size: 64,
                                    fontSize: 24,
                                  )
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
                  analyticsName: 'call_user',
                  onTap: () async {
                    final unanswered = await Navigator.of(context).push<bool>(
                      MaterialPageRoute<bool>(
                        settings: const RouteSettings(name: 'outgoing_call'),
                        builder: (_) => OutgoingCallScreen(user: user),
                      ),
                    );
                    if (unanswered == true && context.mounted) {
                      await showUserBusyDialog(context, name: user.name);
                    }
                  },
                  child: Container(
                    height: 34,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: AppColors.buttonGradient,
                      borderRadius: BorderRadius.circular(17),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.pink.withValues(alpha: 0.35),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.videocam_rounded,
                            size: 18,
                            color: AppColors.white,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Call',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Report / Block menu, floated over the card's top-right corner so
          // the existing layout is untouched.
          Positioned(
            top: 2,
            right: 2,
            child: PopupMenuButton<String>(
              key: Key('user-menu-${user.id}'),
              tooltip: '',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 140),
              icon: const Icon(
                Icons.more_vert_rounded,
                size: 20,
                color: AppColors.textSecondary,
              ),
              iconSize: 20,
              style: IconButton.styleFrom(
                minimumSize: const Size(32, 32),
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onSelected: (value) => _onMenu(context, value),
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'report',
                  child: Text(AppStrings.reportUser),
                ),
                PopupMenuItem(
                  value: 'block',
                  child: Text(AppStrings.blockUser),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _onMenu(BuildContext context, String value) async {
    if (value == 'report') {
      await showReportUserSheet(context, userId: user.id, name: user.name);
      return;
    }
    final blocked = await blockUserFlow(
      context,
      userId: user.id,
      name: user.name,
    );
    if (!blocked || !context.mounted) return;
    // Refresh the Users list so the blocked user's card goes away.
    try {
      context.read<UsersBloc>().add(const UsersStarted());
    } catch (_) {}
  }
}
