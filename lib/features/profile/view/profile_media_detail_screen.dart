import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/widgets/avatars.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/partner_app_bar.dart';
import 'profile_media.dart';

/// Detail view of a tapped post or reel (placeholder content for now).
class ProfileMediaDetailScreen extends StatelessWidget {
  const ProfileMediaDetailScreen({
    super.key,
    required this.media,
    required this.name,
    this.avatarUrl,
  });

  final ProfileMedia media;
  final String name;
  final String? avatarUrl;

  @override
  Widget build(BuildContext context) {
    final photo = RingAvatar.imageFor(url: avatarUrl);
    return Scaffold(
      body: LightBackground(
        child: SafeArea(
          child: ContentWidth(
            child: Column(
              children: [
                PartnerAppBar(
                  title: media.isReel ? AppStrings.reel : AppStrings.post,
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppDimensions.pagePadding,
                      AppDimensions.sm,
                      AppDimensions.pagePadding,
                      AppDimensions.xxl,
                    ),
                    children: [
                      Row(
                        children: [
                          ClipOval(
                            child: SizedBox.square(
                              dimension: 38,
                              child: photo == null
                                  ? LetterAvatar(
                                      name: name,
                                      size: 38,
                                      fontSize: 16,
                                    )
                                  : Image(
                                      image: photo,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => LetterAvatar(
                                        name: name,
                                        size: 38,
                                        fontSize: 16,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: AppColors.heading,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusLg,
                        ),
                        child: AspectRatio(
                          aspectRatio: media.isReel ? 9 / 14 : 1,
                          child: DecoratedBox(
                            decoration: BoxDecoration(gradient: media.gradient),
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Icon(
                                  media.icon,
                                  size: 96,
                                  color: AppColors.white.withValues(
                                    alpha: 0.35,
                                  ),
                                ),
                                if (media.isReel)
                                  Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.black.withValues(
                                        alpha: 0.3,
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.play_arrow_rounded,
                                      size: 44,
                                      color: AppColors.white,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          const Icon(
                            Icons.favorite_rounded,
                            color: AppColors.pinkDeep,
                            size: 26,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            compactCount(media.likes),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.heading,
                            ),
                          ),
                          const SizedBox(width: 18),
                          const Icon(
                            Icons.chat_bubble_outline_rounded,
                            color: AppColors.heading,
                            size: 24,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            compactCount(media.comments),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.heading,
                            ),
                          ),
                          const Spacer(),
                          if (media.isReel) ...[
                            const Icon(
                              Icons.play_arrow_rounded,
                              color: AppColors.textSecondary,
                              size: 20,
                            ),
                            Text(
                              compactCount(media.views),
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '$name  ',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            TextSpan(text: media.caption),
                          ],
                        ),
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.4,
                          color: AppColors.heading,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        media.daysAgo == 1
                            ? '1 day ago'
                            : '${media.daysAgo} days ago',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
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
