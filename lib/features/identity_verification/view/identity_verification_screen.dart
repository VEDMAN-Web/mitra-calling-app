import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/icon_tile.dart';
import '../../../core/widgets/list_card.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/partner_app_bar.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/step_dots.dart';

/// Explains the three verification steps. Static content, so no bloc.
class IdentityVerificationScreen extends StatelessWidget {
  const IdentityVerificationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const check = Icon(
      Icons.check_rounded,
      size: 20,
      color: AppColors.textSecondary,
    );
    const rowPadding = EdgeInsets.symmetric(horizontal: 13, vertical: 19);
    return Scaffold(
      body: LightBackground(
        child: SafeArea(
          child: Column(
            children: [
              const PartnerAppBar(title: AppStrings.identityVerification),
              Expanded(
                child: ContentWidth(
                  child: FillScrollView(
                    child: Column(
                      children: [
                        const SizedBox(height: 16),
                        const StepDots(count: 4, active: 3),
                        const SizedBox(height: 30),
                        const _VerifyBadge(),
                        const SizedBox(height: 26),
                        const Text(
                          AppStrings.verifyIdentity,
                          textAlign: TextAlign.center,
                          style: AppTypography.headline,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          AppStrings.verifyIdentitySubtitle,
                          textAlign: TextAlign.center,
                          style: AppTypography.subtitle,
                        ),
                        const SizedBox(height: 38),
                        const ListCard(
                          children: [
                            ListCardRow(
                              padding: rowPadding,
                              leading: IconTile(icon: Icons.badge_outlined),
                              title: AppStrings.proofOfAge,
                              subtitle: AppStrings.proofOfAgeDesc,
                              trailing: check,
                            ),
                            ListCardRow(
                              padding: rowPadding,
                              leading: IconTile(
                                icon: Icons.radio_button_checked_rounded,
                              ),
                              title: AppStrings.selfieVerification,
                              subtitle: AppStrings.selfieVerificationDesc,
                              trailing: check,
                            ),
                            ListCardRow(
                              padding: rowPadding,
                              leading: IconTile(
                                icon: Icons.verified_user_outlined,
                              ),
                              title: AppStrings.partnerApproval,
                              subtitle: AppStrings.partnerApprovalDesc,
                              trailing: check,
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        const _PrivacyNote(),
                        const SizedBox(height: 24),
                        const Spacer(),
                        PrimaryButton(
                          label: AppStrings.startVerification,
                          showArrow: true,
                          onPressed: () =>
                              Navigator.of(context)
                                  .pushNamed(AppRoutes.uploadId),
                        ),
                        const SizedBox(height: AppDimensions.xxl),
                      ],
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

class _VerifyBadge extends StatelessWidget {
  const _VerifyBadge();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 112,
      height: 110,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 110,
            height: 110,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(34),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFF8D9F8), Color(0xFFEACDF5)],
              ),
            ),
            child: Transform.rotate(
              angle: 0.785398,
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.purpleBright, width: 1.6),
                ),
              ),
            ),
          ),
          Positioned(
            right: -2,
            bottom: 8,
            child: Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: AppColors.verifiedBadge,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                color: AppColors.white,
                size: 22,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PrivacyNote extends StatelessWidget {
  const _PrivacyNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(15, 18, 15, 18),
      decoration: BoxDecoration(
        color: AppColors.privacyBg,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '🔒 ${AppStrings.privacyTitle}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: AppColors.privacyTitle,
            ),
          ),
          SizedBox(height: 6),
          Text(
            AppStrings.privacyDesc,
            style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
