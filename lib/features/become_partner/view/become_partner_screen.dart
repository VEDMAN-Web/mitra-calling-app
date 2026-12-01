import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_images.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/icon_tile.dart';
import '../../../core/widgets/list_card.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/partner_app_bar.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/step_dots.dart';

/// Registration intro: what a Mitra partner earns. Static content, so it has
/// no bloc of its own.
class BecomePartnerScreen extends StatelessWidget {
  const BecomePartnerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LightBackground(
        child: SafeArea(
          child: Column(
            children: [
              PartnerAppBar(
                title: AppStrings.welcome,
                onBack: () => Navigator.of(context).canPop()
                    ? Navigator.of(context).pop()
                    : Navigator.of(context)
                          .pushReplacementNamed(AppRoutes.login),
              ),
              Expanded(
                child: ContentWidth(
                  child: FillScrollView(
                    child: Column(
                      children: [
                        const SizedBox(height: 22),
                        const _Hero(),
                        const SizedBox(height: 14),
                        const StepDots(count: 4, active: 1),
                        const SizedBox(height: 20),
                        Text.rich(
                          const TextSpan(
                            children: [
                              TextSpan(text: AppStrings.becomeA),
                              TextSpan(
                                text: AppStrings.mitraPartner,
                                style: TextStyle(color: AppColors.purpleBright),
                              ),
                            ],
                          ),
                          textAlign: TextAlign.center,
                          style: AppTypography.headline.copyWith(fontSize: 27),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          AppStrings.becomeSubtitle,
                          textAlign: TextAlign.center,
                          style: AppTypography.subtitle,
                        ),
                        const SizedBox(height: 22),
                        const ListCard(
                          children: [
                            ListCardRow(
                              leading: IconTile(
                                icon: Icons.currency_rupee_rounded,
                              ),
                              title: AppStrings.fixedDailyPay,
                              subtitle: AppStrings.fixedDailyPayDesc,
                            ),
                            ListCardRow(
                              leading: IconTile(emoji: '🎁'),
                              title: AppStrings.giftBonus50,
                              subtitle: AppStrings.giftBonus50Desc,
                            ),
                            ListCardRow(
                              leading: IconTile(emoji: '📊'),
                              title: AppStrings.kpisTracked,
                              subtitle: AppStrings.kpisTrackedDesc,
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),
                        PrimaryButton(
                          label: AppStrings.startRegistration,
                          showArrow: true,
                          onPressed: () =>
                              Navigator.of(context)
                                  .pushNamed(AppRoutes.createProfile),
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

/// Arched portrait with a glowing gold rupee coin.
class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    final width = (MediaQuery.sizeOf(context).width * 0.54).clamp(170.0, 240.0);
    final height = width * 1.07;
    final coin = width * 0.23;
    return SizedBox(
      width: width + coin * 0.5,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          Container(
            width: width,
            height: height,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(width / 2),
                bottom: const Radius.circular(AppDimensions.radiusMd),
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.purpleBright.withValues(alpha: 0.18),
                  blurRadius: 60,
                  spreadRadius: 0,
                ),
              ],
            ),
            child: Image.asset(
              AppImages.partnerPortrait,
              fit: BoxFit.cover,
              alignment: const Alignment(0, -0.6),
            ),
          ),
          Positioned(
            top: height * 0.11,
            right: 0,
            child: Container(
              width: coin,
              height: coin,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: AppColors.goldGradient,
                border: Border.all(color: AppColors.goldLight, width: 2.5),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.gold.withValues(alpha: 0.45),
                    blurRadius: 16,
                  ),
                ],
              ),
              child: Icon(
                Icons.currency_rupee_rounded,
                color: AppColors.white,
                size: coin * 0.55,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
