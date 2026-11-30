import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/outline_pill_button.dart';
import '../../../core/widgets/primary_button.dart';

/// Resolves to `true` only when the user taps "Agree and continue".
Future<bool> showAgreementDialog(BuildContext context) async {
  final agreed = await showDialog<bool>(
    context: context,
    builder: (_) => const _AgreementDialog(),
  );
  return agreed ?? false;
}

class _AgreementDialog extends StatelessWidget {
  const _AgreementDialog();

  /// Light grey-purple for the policy links under the button.
  static const Color _lightLink = Color(0xFFB3ABC2);

  @override
  Widget build(BuildContext context) {
    const link = TextStyle(
      decoration: TextDecoration.underline,
      color: _lightLink,
    );
    return Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.xxl,
        vertical: AppDimensions.xxl,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppDimensions.radiusXl),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppDimensions.xl,
          AppDimensions.md,
          AppDimensions.xl,
          AppDimensions.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: GestureDetector(
                onTap: () => Navigator.of(context).pop(false),
                child: const Padding(
                  padding: EdgeInsets.all(AppDimensions.xs),
                  child: Icon(
                    Icons.close_rounded,
                    size: 22,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ),
            const Text(
              AppStrings.agreeTitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AppColors.heading,
                height: 1.3,
              ),
            ),
            const SizedBox(height: AppDimensions.xxl),
            PrimaryButton(
              label: AppStrings.agreeAndContinue,
              height: OutlinePillButton.height,
              borderRadius: 14,
              onPressed: () => Navigator.of(context).pop(true),
            ),
            const SizedBox(height: AppDimensions.lg),
            Text.rich(
              TextSpan(
                style: AppTypography.caption.copyWith(
                  fontSize: 13,
                  color: _lightLink,
                ),
                children: const [
                  TextSpan(text: AppStrings.userAgreement, style: link),
                  TextSpan(text: ' ${AppStrings.and} '),
                  TextSpan(text: AppStrings.privacyPolicy, style: link),
                ],
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
