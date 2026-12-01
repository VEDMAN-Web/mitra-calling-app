import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/avatars.dart';
import '../../../core/widgets/icon_tile.dart';
import '../../../core/widgets/list_card.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/partner_app_bar.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../data/models/daily_summary.dart';
import '../../../data/models/partner_profile.dart';
import '../bloc/profile_bloc.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.onOpenAvailability});

  /// Availability lives on the Home tab's online toggle.
  final VoidCallback onOpenAvailability;

  @override
  Widget build(BuildContext context) {
    return LightBackground(
      child: SafeArea(
        bottom: false,
        child: ContentWidth(
          child: Column(
            children: [
              PartnerAppBar(
                title: AppStrings.myProfile,
                showBack: false,
                trailing: PressableScale(
                  onTap: onOpenAvailability,
                  child: const Icon(
                    Icons.settings_rounded,
                    size: 24,
                    color: AppColors.purpleMid,
                  ),
                ),
              ),
              Expanded(
                child: BlocBuilder<ProfileBloc, ProfileState>(
                  builder: (context, state) => state.isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : _Content(
                          profile: state.profile!,
                          summary: state.summary!,
                          onOpenAvailability: onOpenAvailability,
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

class _Content extends StatelessWidget {
  const _Content({
    required this.profile,
    required this.summary,
    required this.onOpenAvailability,
  });

  final PartnerProfile profile;
  final DailySummary summary;
  final VoidCallback onOpenAvailability;

  @override
  Widget build(BuildContext context) {
    final navigator = Navigator.of(context);
    final bloc = context.read<ProfileBloc>();
    const rowPadding = EdgeInsets.symmetric(horizontal: 13, vertical: 14);
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.pagePadding,
        16,
        AppDimensions.pagePadding,
        AppDimensions.xxl,
      ),
      children: [
        _ProfileCard(profile: profile),
        const SizedBox(height: 20),
        ListCard(
          children: [
            ListCardRow(
              padding: rowPadding,
              leading: const IconTile(icon: Icons.edit_rounded),
              title: AppStrings.editProfile,
              subtitle: AppStrings.editProfileDesc,
              trailing: const RowChevron(),
              onTap: () async {
                await navigator.pushNamed(
                  AppRoutes.createProfile,
                  arguments: true,
                );
                bloc.add(const ProfileStarted());
              },
            ),
            ListCardRow(
              padding: rowPadding,
              leading: const IconTile(emoji: '📄'),
              title: AppStrings.verificationStatus,
              subtitle: AppStrings.verificationStatusDesc,
              trailing: const RowChevron(),
              onTap: () => navigator.pushNamed(AppRoutes.applicationStatus),
            ),
            ListCardRow(
              padding: rowPadding,
              leading: const IconTile(emoji: '📊'),
              title: AppStrings.kpiPayoutPolicy,
              subtitle: AppStrings.kpiPayoutPolicyDesc,
              trailing: const RowChevron(),
              onTap: () => navigator.pushNamed(AppRoutes.payoutSummary),
            ),
            ListCardRow(
              padding: rowPadding,
              leading: const IconTile(emoji: '🟢'),
              title: AppStrings.availabilitySettings,
              subtitle: AppStrings.availabilitySettingsDesc,
              trailing: const RowChevron(),
              onTap: onOpenAvailability,
            ),
            ListCardRow(
              padding: rowPadding,
              leading: const IconTile(emoji: '🛟'),
              title: AppStrings.helpSafety,
              subtitle: AppStrings.helpSafetyDesc,
              trailing: const RowChevron(),
              onTap: () {},
            ),
          ],
        ),
        const SizedBox(height: 15),
        _TodayStatusCard(
          summary: summary,
          onTap: () => navigator.pushNamed(AppRoutes.payoutSummary),
        ),
      ],
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.profile});

  final PartnerProfile profile;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          RingAvatar(
            asset: profile.photo,
            size: 105,
            ringWidth: 4,
            ringColor: AppColors.pinkSoft,
          ),
          const SizedBox(height: 14),
          Text(
            '${profile.displayName}, ${profile.age}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.w800,
              color: AppColors.heading,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: profile.isVerified
                  ? AppColors.successTint
                  : AppColors.iconTint,
              borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
            ),
            child: Text(
              profile.isVerified
                  ? AppStrings.verifiedPartner
                  : AppStrings.underReview,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: profile.isVerified
                    ? AppColors.success
                    : AppColors.purpleBright,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '${AppStrings.partnerIdPrefix}${profile.partnerId}',
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _TodayStatusCard extends StatelessWidget {
  const _TodayStatusCard({required this.summary, required this.onTap});

  final DailySummary summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      scale: 0.99,
      child: Container(
        padding: const EdgeInsets.fromLTRB(15, 16, 12, 16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(
                      text: AppStrings.todaysStatus,
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    TextSpan(
                      text: AppStrings.todaysStatusText(
                        summary.talkMinutes,
                        summary.callsCompleted,
                      ),
                    ),
                  ],
                ),
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.45,
                  color: AppColors.heading,
                ),
              ),
            ),
            const SizedBox(width: 8),
            const RowChevron(),
          ],
        ),
      ),
    );
  }
}
