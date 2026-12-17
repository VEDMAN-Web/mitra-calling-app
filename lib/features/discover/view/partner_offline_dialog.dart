import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/network_image_fallback.dart';
import '../../../core/widgets/primary_button.dart';

/// Shown when a partner's `isOnline` flag is false or `call:start` ack
/// returns `"Partner is offline"`.
Future<void> showPartnerOfflineDialog(
  BuildContext context, {
  String? partnerName,
  String? avatarUrl,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: AppColors.purpleDeep.withValues(alpha: 0.45),
    builder: (_) => _PartnerOfflineDialog(
      partnerName: partnerName,
      avatarUrl: avatarUrl,
    ),
  );
}

class _PartnerOfflineDialog extends StatelessWidget {
  const _PartnerOfflineDialog({this.partnerName, this.avatarUrl});

  final String? partnerName;
  final String? avatarUrl;

  @override
  Widget build(BuildContext context) {
    // Ignore a second tap while the dialog is already closing.
    void close() {
      if (ModalRoute.of(context)?.isCurrent ?? false) {
        Navigator.of(context).pop();
      }
    }

    final hasName = partnerName != null && partnerName!.trim().isNotEmpty;
    final hasAvatar = avatarUrl != null && avatarUrl!.trim().isNotEmpty;

    return Dialog(
      key: const ValueKey('partner-offline-dialog'),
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
                    _StatusBadgeHeader(
                      hasAvatar: hasAvatar,
                      avatarUrl: avatarUrl,
                      icon: Icons.wifi_off_rounded,
                      badgeColor: AppColors.offline,
                      haloColor: AppColors.purpleMid,
                    ),
                    const SizedBox(height: AppDimensions.md),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.offline.withValues(alpha: 0.14),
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
                              color: AppColors.offline,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            AppStrings.offline.toUpperCase(),
                            style: AppTypography.captionSmall.copyWith(
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppDimensions.md),
                    Text(
                      AppStrings.partnerOfflineTitle,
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
                          ? '${partnerName!.trim()} — ${AppStrings.partnerOfflineSubtitle}'
                          : AppStrings.partnerOfflineSubtitle,
                      textAlign: TextAlign.center,
                      style: AppTypography.body.copyWith(
                        color: AppColors.textSecondary,
                        fontSize: 13.5,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: AppDimensions.xl),
                    PrimaryButton(
                      key: const ValueKey('partner-offline-ok'),
                      label: AppStrings.partnerOfflineOk,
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
                    key: const ValueKey('partner-offline-close'),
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

class _StatusBadgeHeader extends StatelessWidget {
  const _StatusBadgeHeader({
    required this.hasAvatar,
    required this.avatarUrl,
    required this.icon,
    required this.badgeColor,
    required this.haloColor,
  });

  final bool hasAvatar;
  final String? avatarUrl;
  final IconData icon;
  final Color badgeColor;
  final Color haloColor;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        Container(
          width: 88,
          height: 88,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                haloColor.withValues(alpha: 0.18),
                haloColor.withValues(alpha: 0.03),
              ],
            ),
          ),
        ),
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.sayHelloBg,
            border: Border.all(color: AppColors.surface, width: 3),
            boxShadow: [
              BoxShadow(
                color: haloColor.withValues(alpha: 0.2),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: hasAvatar
              ? NetworkImageFallback(url: avatarUrl)
              : Icon(icon, size: 34, color: AppColors.purpleMid),
        ),
        if (hasAvatar)
          Positioned(
            right: 4,
            bottom: 4,
            child: Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: badgeColor,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.surface, width: 2.5),
              ),
              child: Icon(icon, size: 13, color: Colors.white),
            ),
          ),
      ],
    );
  }
}
