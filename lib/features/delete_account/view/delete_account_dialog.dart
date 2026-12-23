import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/network/chat_socket_service.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/soft_button.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../../data/repositories/diamond_repository.dart';
import '../../wallet/bloc/wallet_bloc.dart';
import '../bloc/delete_account_bloc.dart';

/// "Delete account?" confirmation, in the app's dialog style. Confirming
/// calls the delete-account API; once it succeeds the saved session is
/// gone, the chat socket is disconnected, and the app goes to Login with
/// every other screen removed (back cannot return).
Future<void> showDeleteAccountDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => BlocProvider(
      create: (ctx) =>
          DeleteAccountBloc(authRepository: ctx.read<AuthRepository>()),
      child: const _DeleteAccountDialog(),
    ),
  );
}

class _DeleteAccountDialog extends StatelessWidget {
  const _DeleteAccountDialog();

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<DeleteAccountBloc, DeleteAccountState>(
      listenWhen: (a, b) => a.status != b.status,
      listener: (context, state) {
        if (state.status != DeleteAccountStatus.success) return;
        // The deleted user's app-wide data is forgotten.
        context.read<WalletBloc>().add(const WalletReset());
        try {
          context.read<DiamondRepository>().resetBalance();
        } catch (_) {}
        context.read<ChatSocketService>().disconnect();
        Navigator.of(
          context,
          rootNavigator: true,
        ).pushNamedAndRemoveUntil(AppRoutes.login, (_) => false);
      },
      builder: (context, state) {
        final busy =
            state.isLoading || state.status == DeleteAccountStatus.success;
        return PopScope(
          // No closing (back / outside tap) while deleting.
          canPop: !busy,
          child: Dialog(
            key: const ValueKey('delete-account-dialog'),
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
                          Icons.delete_forever_rounded,
                          size: 30,
                          color: AppColors.pinkDeep,
                        ),
                      ),
                      const SizedBox(height: AppDimensions.md),
                      Text(
                        AppStrings.deleteAccountTitle,
                        textAlign: TextAlign.center,
                        style: AppTypography.sectionTitle.copyWith(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: AppColors.title,
                        ),
                      ),
                      const SizedBox(height: AppDimensions.sm),
                      Text(
                        AppStrings.deleteAccountMessage,
                        textAlign: TextAlign.center,
                        style: AppTypography.body.copyWith(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                          height: 1.4,
                        ),
                      ),
                      if (state.status == DeleteAccountStatus.failure &&
                          (state.errorMessage ?? '').isNotEmpty) ...[
                        const SizedBox(height: AppDimensions.md),
                        Text(
                          state.errorMessage!,
                          key: const ValueKey('delete-account-error'),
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
                              key: const ValueKey('delete-account-cancel'),
                              label: AppStrings.deleteAccountCancel,
                              onPressed: busy
                                  ? null
                                  : () => Navigator.of(context).pop(),
                            ),
                          ),
                          const SizedBox(width: AppDimensions.md),
                          Expanded(
                            child: PrimaryButton(
                              key: const ValueKey('delete-account-confirm'),
                              label: AppStrings.deleteAccountConfirm,
                              isLoading: busy,
                              onPressed: busy
                                  ? null
                                  : () => context.read<DeleteAccountBloc>().add(
                                      const DeleteAccountRequested(),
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
