import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/primary_button.dart';

/// Shown instead of starting a call when the Discover API's `isOnline`
/// flag for that partner is false.
Future<void> showPartnerOfflineDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _PartnerOfflineDialog(),
  );
}

class _PartnerOfflineDialog extends StatelessWidget {
  const _PartnerOfflineDialog();

  @override
  Widget build(BuildContext context) {
    // Ignore a second tap while the dialog is already closing.
    void close() {
      if (ModalRoute.of(context)?.isCurrent ?? false) {
        Navigator.of(context).pop();
      }
    }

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
          padding: const EdgeInsets.fromLTRB(
            AppDimensions.lg,
            AppDimensions.xxl,
            AppDimensions.lg,
            AppDimensions.lg,
          ),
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
                color: AppColors.purpleDeep.withValues(alpha: 0.25),
                blurRadius: 30,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: AppColors.sayHelloBg,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.wifi_off_rounded,
                  size: 32,
                  color: AppColors.purpleMid,
                ),
              ),
              const SizedBox(height: AppDimensions.md),
              Text(
                AppStrings.partnerOfflineMessage,
                textAlign: TextAlign.center,
                style: AppTypography.sectionTitle.copyWith(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.title,
                  height: 1.3,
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
      ),
    );
  }
}
