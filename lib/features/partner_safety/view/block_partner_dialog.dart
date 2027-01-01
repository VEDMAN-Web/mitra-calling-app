import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/soft_button.dart';
import '../../../data/repositories/safety_repository.dart';
import '../../home/home_actions.dart';
import '../bloc/block_partner_bloc.dart';

/// "Block `<name>`?" confirmation, in the app's dialog style (same card as
/// the Delete Account dialog). Confirming calls the block-partner API;
/// once it succeeds a toast confirms it and the dialog closes by itself.
Future<bool> showBlockPartnerDialog(
  BuildContext context, {
  required String partnerId,
  required String partnerName,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => BlocProvider(
      create: (ctx) => BlockPartnerBloc(
        partnerId: partnerId,
        repository: ctx.read<SafetyRepository>(),
      ),
      child: _BlockPartnerDialog(partnerName: partnerName),
    ),
  );
  return result == true;
}

class _BlockPartnerDialog extends StatelessWidget {
  const _BlockPartnerDialog({required this.partnerName});

  final String partnerName;

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<BlockPartnerBloc, BlockPartnerState>(
      listenWhen: (a, b) => a.status != b.status,
      listener: (context, state) {
        if (state.status != BlockPartnerStatus.success) return;
        // The blocked profile disappears from Discover & Reels at once, with
        // no manual refresh.
        try {
          context.read<HomeActions>().partnerBlocked(
            context.read<BlockPartnerBloc>().partnerId,
          );
        } catch (_) {}
        AppToast.show(
          context,
          message: AppStrings.blockPartnerSuccess(partnerName),
          icon: Icons.block_rounded,
        );
        Navigator.of(context).pop(true);
      },
      builder: (context, state) {
        final busy = state.isLoading;
        return PopScope(
          // No closing (back / outside tap) while blocking.
          canPop: !busy,
          child: Dialog(
            key: const ValueKey('block-partner-dialog'),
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
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.purpleMid.withValues(
                                alpha: 0.18,
                              ),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.block_rounded,
                          size: 30,
                          color: AppColors.pinkDeep,
                        ),
                      ),
                      const SizedBox(height: AppDimensions.md),
                      Text(
                        AppStrings.blockPartnerTitle(partnerName),
                        textAlign: TextAlign.center,
                        style: AppTypography.sectionTitle.copyWith(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: AppColors.title,
                        ),
                      ),
                      const SizedBox(height: AppDimensions.sm),
                      Text(
                        AppStrings.blockPartnerMessage,
                        textAlign: TextAlign.center,
                        style: AppTypography.body.copyWith(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                          height: 1.4,
                        ),
                      ),
                      if (state.status == BlockPartnerStatus.failure &&
                          (state.errorMessage ?? '').isNotEmpty) ...[
                        const SizedBox(height: AppDimensions.md),
                        Text(
                          state.errorMessage!,
                          key: const ValueKey('block-partner-error'),
                          textAlign: TextAlign.center,
                          style: AppTypography.caption.copyWith(
                            color: AppColors.pinkDeep,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppDimensions.xl),
                      Row(
                        children: [
                          Expanded(
                            child: SoftButton(
                              key: const ValueKey('block-partner-cancel'),
                              label: AppStrings.blockPartnerCancel,
                              onPressed: busy
                                  ? null
                                  : () => Navigator.of(context).pop(false),
                            ),
                          ),
                          const SizedBox(width: AppDimensions.md),
                          Expanded(
                            child: PrimaryButton(
                              key: const ValueKey('block-partner-confirm'),
                              label: AppStrings.blockPartnerConfirm,
                              isLoading: busy,
                              onPressed: busy
                                  ? null
                                  : () => context.read<BlockPartnerBloc>().add(
                                      const BlockPartnerRequested(),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
