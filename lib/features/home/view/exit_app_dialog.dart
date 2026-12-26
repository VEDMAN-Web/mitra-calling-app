import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/soft_button.dart';

bool _exitDialogOpen = false;

/// "Are you sure you want to exit the app?" (back pressed on Home), in the
/// app's dialog style. Yes closes the app; No (or tapping outside) keeps
/// the user where they are.
Future<void> showExitAppDialog(BuildContext context) async {
  if (_exitDialogOpen || !context.mounted) return;
  _exitDialogOpen = true;
  try {
    final exit = await showDialog<bool>(
      context: context,
      builder: (_) => const _ExitAppDialog(),
    );
    if (exit == true) await SystemNavigator.pop();
  } finally {
    _exitDialogOpen = false;
  }
}

class _ExitAppDialog extends StatelessWidget {
  const _ExitAppDialog();

  @override
  Widget build(BuildContext context) {
    // Ignore a second tap while the dialog is already closing.
    void close(bool exit) {
      if (ModalRoute.of(context)?.isCurrent ?? false) {
        Navigator.of(context).pop(exit);
      }
    }

    return Dialog(
      key: const ValueKey('exit-app-dialog'),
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
              Text(
                AppStrings.exitAppMessage,
                textAlign: TextAlign.center,
                style: AppTypography.sectionTitle.copyWith(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.title,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: AppDimensions.xl),
              Row(
                children: [
                  Expanded(
                    child: SoftButton(
                      key: const ValueKey('exit-app-no'),
                      label: AppStrings.exitAppNo,
                      onPressed: () => close(false),
                    ),
                  ),
                  const SizedBox(width: AppDimensions.md),
                  Expanded(
                    child: PrimaryButton(
                      key: const ValueKey('exit-app-yes'),
                      label: AppStrings.exitAppYes,
                      onPressed: () => close(true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
