import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/app_bottom_sheet_container.dart';
import 'block_partner_dialog.dart';
import 'report_partner_dialog.dart';
import 'unblock_partner_dialog.dart';

/// "Report" / "Block" (or "Unblock" when [isBlocked] is true) options for
/// one partner, from any screen: Profile Details, Chat Details, and calls.
Future<void> showPartnerSafetySheet(
  BuildContext context, {
  required String partnerId,
  required String partnerName,
  bool isBlocked = false,
}) async {
  final choice = await showModalBottomSheet<_SafetyChoice>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (_) => _PartnerSafetySheet(isBlocked: isBlocked),
  );
  if (choice == null || !context.mounted) return;
  switch (choice) {
    case _SafetyChoice.report:
      await showReportPartnerDialog(
        context,
        partnerId: partnerId,
        partnerName: partnerName,
      );
    case _SafetyChoice.block:
      await showBlockPartnerDialog(
        context,
        partnerId: partnerId,
        partnerName: partnerName,
      );
    case _SafetyChoice.unblock:
      await showUnblockPartnerDialog(
        context,
        partnerId: partnerId,
        partnerName: partnerName,
      );
  }
}

enum _SafetyChoice { report, block, unblock }

class _PartnerSafetySheet extends StatelessWidget {
  const _PartnerSafetySheet({required this.isBlocked});

  final bool isBlocked;

  @override
  Widget build(BuildContext context) {
    return AppBottomSheetContainer(
      key: const ValueKey('partner-safety-sheet'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: AppDimensions.lg),
          _SafetyOption(
            key: const ValueKey('partner-safety-report'),
            icon: Icons.flag_outlined,
            label: AppStrings.reportAction,
            onTap: () => Navigator.of(context).pop(_SafetyChoice.report),
          ),
          const SizedBox(height: AppDimensions.sm),
          if (isBlocked)
            _SafetyOption(
              key: const ValueKey('partner-safety-unblock'),
              icon: Icons.lock_open_rounded,
              label: AppStrings.unblockAction,
              onTap: () => Navigator.of(context).pop(_SafetyChoice.unblock),
            )
          else
            _SafetyOption(
              key: const ValueKey('partner-safety-block'),
              icon: Icons.block_rounded,
              label: AppStrings.blockAction,
              onTap: () => Navigator.of(context).pop(_SafetyChoice.block),
            ),
        ],
      ),
    );
  }
}

class _SafetyOption extends StatelessWidget {
  const _SafetyOption({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppDimensions.radiusMd - 2);
    return Material(
      color: AppColors.surface,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimensions.md,
            vertical: AppDimensions.md,
          ),
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                  color: AppColors.pinkTint,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 19, color: AppColors.pinkDeep),
              ),
              const SizedBox(width: AppDimensions.md),
              Text(
                label,
                style: AppTypography.bodyBold.copyWith(
                  fontSize: 15,
                  color: AppColors.heading,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
