import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/network_image_fallback.dart';
import '../../../core/widgets/primary_button.dart';

/// Beautiful "Partner is Busy" dialog shown when:
/// - Case 2: Partner is online & declines the call within 10s (`call:declined`).
/// - Case 5: `POST /api/calls/agora-token` returns 404 `"No unwatched videos remaining"`.
Future<void> showPartnerBusyDialog(
  BuildContext context, {
  String? partnerName,
  String? avatarUrl,
  bool noDiamondsDeducted = false,
  bool isNoVideos = false,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: AppColors.purpleDeep.withValues(alpha: 0.45),
    builder: (_) => _PartnerBusyDialog(
      partnerName: partnerName,
      avatarUrl: avatarUrl,
      noDiamondsDeducted: noDiamondsDeducted,
      isNoVideos: isNoVideos,
    ),
  );
}

class _PartnerBusyDialog extends StatelessWidget {
  const _PartnerBusyDialog({
    this.partnerName,
    this.avatarUrl,
    this.noDiamondsDeducted = false,
    this.isNoVideos = false,
  });

  final String? partnerName;
  final String? avatarUrl;
  final bool noDiamondsDeducted;
  final bool isNoVideos;

  @override
  Widget build(BuildContext context) {
    void close() {
      if (ModalRoute.of(context)?.isCurrent ?? false) {
        Navigator.of(context).pop();
      }
    }

    final hasName = partnerName != null && partnerName!.trim().isNotEmpty;
    final hasAvatar = avatarUrl != null && avatarUrl!.trim().isNotEmpty;
    final baseSubtitle = isNoVideos
        ? AppStrings.partnerBusyNoVideosSubtitle
        : AppStrings.partnerBusySubtitle;

    return Dialog(
      key: const ValueKey('partner-busy-dialog'),
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.xxl,
        vertical: AppDimensions.lg,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppDimensions.radiusXl),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.pinkTint,
                AppColors.surface,
                AppColors.pinkTint,
              ],
              stops: [0, 0.55, 1],
            ),
            border: Border.all(color: AppColors.surface, width: 2),
            boxShadow: [
              BoxShadow(
                color: AppColors.purpleDeep.withValues(alpha: 0.28),
                blurRadius: 32,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.xl,
                  AppDimensions.xxl + 4,
                  AppDimensions.xl,
                  AppDimensions.xl,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _BusyHeaderBadge(
                      hasAvatar: hasAvatar,
                      avatarUrl: avatarUrl,
                    ),
                    const SizedBox(height: AppDimensions.md),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            AppColors.pink.withValues(alpha: 0.16),
                            AppColors.purpleBright.withValues(alpha: 0.16),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusPill,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: AppColors.pinkDeep,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'BUSY',
                            style: AppTypography.captionSmall.copyWith(
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.9,
                              color: AppColors.pinkDeep,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppDimensions.md),
                    Text(
                      AppStrings.partnerBusyTitle,
                      textAlign: TextAlign.center,
                      style: AppTypography.sectionTitle.copyWith(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppColors.title,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: AppDimensions.sm),
                    Text(
                      hasName
                          ? '${partnerName!.trim()} — $baseSubtitle'
                          : baseSubtitle,
                      textAlign: TextAlign.center,
                      style: AppTypography.body.copyWith(
                        color: AppColors.textSecondary,
                        fontSize: 13.5,
                        height: 1.45,
                      ),
                    ),
                    if (noDiamondsDeducted) ...[
                      const SizedBox(height: AppDimensions.md),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppDimensions.md,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.online.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(
                            AppDimensions.radiusPill,
                          ),
                          border: Border.all(
                            color: AppColors.online.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.verified_rounded,
                              size: 15,
                              color: AppColors.onlineText,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                AppStrings.partnerBusyNoDiamondsDeducted,
                                style: AppTypography.captionSmall.copyWith(
                                  color: AppColors.onlineText,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: AppDimensions.xl),
                    PrimaryButton(
                      key: const ValueKey('partner-busy-ok'),
                      label: AppStrings.partnerBusyOk,
                      icon: Icons.explore_rounded,
                      onPressed: close,
                    ),
                  ],
                ),
              ),
              Positioned(
                top: AppDimensions.md,
                right: AppDimensions.md,
                child: Material(
                  color: AppColors.surface,
                  shape: const CircleBorder(),
                  elevation: 2,
                  shadowColor: AppColors.purpleMid.withValues(alpha: 0.25),
                  child: InkWell(
                    key: const ValueKey('partner-busy-close'),
                    customBorder: const CircleBorder(),
                    onTap: close,
                    child: const SizedBox(
                      width: 34,
                      height: 34,
                      child: Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: AppColors.heading,
                      ),
                    ),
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

class _BusyHeaderBadge extends StatelessWidget {
  const _BusyHeaderBadge({
    required this.hasAvatar,
    required this.avatarUrl,
  });

  final bool hasAvatar;
  final String? avatarUrl;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        Container(
          width: 92,
          height: 92,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                AppColors.pinkDeep.withValues(alpha: 0.20),
                AppColors.pinkDeep.withValues(alpha: 0.02),
              ],
            ),
          ),
        ),
        Container(
          width: 74,
          height: 74,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: hasAvatar
                ? null
                : const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.purpleMid, AppColors.pinkDeep],
                  ),
            color: hasAvatar ? AppColors.sayHelloBg : null,
            border: Border.all(color: AppColors.surface, width: 3),
            boxShadow: [
              BoxShadow(
                color: AppColors.pinkDeep.withValues(alpha: 0.25),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: hasAvatar
              ? NetworkImageFallback(url: avatarUrl)
              : const Icon(
                  Icons.phone_in_talk_rounded,
                  size: 32,
                  color: Colors.white,
                ),
        ),
        if (hasAvatar)
          Positioned(
            right: 4,
            bottom: 4,
            child: Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                gradient: AppColors.buttonGradient,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.surface, width: 2.5),
              ),
              child: const Icon(
                Icons.phone_in_talk_rounded,
                size: 13,
                color: Colors.white,
              ),
            ),
          ),
      ],
    );
  }
}
