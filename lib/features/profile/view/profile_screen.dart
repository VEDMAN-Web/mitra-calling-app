import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/avatars.dart';
import '../../../core/widgets/icon_tile.dart';
import '../../../core/widgets/list_card.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/partner_app_bar.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/shimmer_loading.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/models/earnings_models.dart';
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
                child: BlocConsumer<ProfileBloc, ProfileState>(
                  listenWhen: (p, c) =>
                      (!p.loggedOut && c.loggedOut) ||
                      (p.logoutError != c.logoutError && c.logoutError != null),
                  listener: (context, state) {
                    if (state.loggedOut) {
                      AppSnackbar.show(context, AppStrings.loggedOut);
                      // Drop every screen so Back can't return to the app.
                      Navigator.of(
                        context,
                      ).pushNamedAndRemoveUntil(AppRoutes.login, (_) => false);
                    } else {
                      AppSnackbar.error(context, state.logoutError!);
                    }
                  },
                  builder: (context, state) {
                    final bloc = context.read<ProfileBloc>();
                    if (state.hasData) {
                      return RefreshIndicator(
                        onRefresh: () async {
                          bloc.add(const ProfileStarted());
                          await bloc.stream.firstWhere((s) => !s.isRefreshing);
                        },
                        child: _Content(
                          profile: state.profile!,
                          summary: state.summary!,
                          onOpenAvailability: onOpenAvailability,
                        ),
                      );
                    }
                    if (state.error != null) {
                      return ErrorRetryView(
                        message: state.error!,
                        onRetry: () => bloc.add(const ProfileStarted()),
                      );
                    }
                    return const _ProfileSkeleton();
                  },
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
  final DashboardSummary summary;
  final VoidCallback onOpenAvailability;

  Future<void> _confirmLogout(BuildContext context) {
    final bloc = context.read<ProfileBloc>();
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          BlocProvider.value(value: bloc, child: const _LogoutDialog()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final navigator = Navigator.of(context);
    final bloc = context.read<ProfileBloc>();
    const rowPadding = EdgeInsets.symmetric(horizontal: 13, vertical: 14);
    final status = profile.verificationStatus;
    final needsDocuments =
        status == VerificationStatus.notSubmitted ||
        status == VerificationStatus.rejected;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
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
              subtitle: switch (status) {
                VerificationStatus.approved =>
                  AppStrings.verificationStatusDesc,
                VerificationStatus.inReview =>
                  AppStrings.verificationInReviewShort,
                VerificationStatus.rejected =>
                  AppStrings.verificationRejectedDesc,
                VerificationStatus.notSubmitted =>
                  AppStrings.verificationNotSubmittedDesc,
              },
              trailing: const RowChevron(),
              onTap: () async {
                await navigator.pushNamed(
                  needsDocuments
                      ? AppRoutes.identityVerification
                      : AppRoutes.applicationStatus,
                );
                bloc.add(const ProfileStarted());
              },
            ),
            ListCardRow(
              padding: rowPadding,
              leading: const IconTile(emoji: '💰'),
              title: AppStrings.walletPayouts,
              subtitle: AppStrings.walletPayoutsDesc,
              trailing: const RowChevron(),
              onTap: () => navigator.pushNamed(AppRoutes.wallet),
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
            ListCardRow(
              padding: rowPadding,
              leading: const IconTile(
                icon: Icons.logout_rounded,
                iconColor: AppColors.decline,
              ),
              title: AppStrings.logout,
              subtitle: AppStrings.logoutDesc,
              trailing: const RowChevron(),
              onTap: () => _confirmLogout(context),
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

/// Asks before logging out, then shows progress until the request ends.
///
/// On success the screen's listener replaces the whole stack with Login.
/// On failure the dialog closes and the screen shows the error.
class _LogoutDialog extends StatelessWidget {
  const _LogoutDialog();

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ProfileBloc, ProfileState>(
      listenWhen: (p, c) => p.isLoggingOut && !c.isLoggingOut && !c.loggedOut,
      listener: (context, _) => Navigator.of(context).pop(),
      builder: (context, state) {
        final busy = state.isLoggingOut || state.loggedOut;
        return PopScope(
          canPop: !busy,
          child: Dialog(
            backgroundColor: AppColors.surface,
            surfaceTintColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: AppDimensions.xxxl,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppDimensions.radiusXl),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.xxl,
                  AppDimensions.xxxl,
                  AppDimensions.xxl,
                  AppDimensions.xxl,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const _LogoutBadge(),
                    const SizedBox(height: AppDimensions.xl),
                    Text(
                      AppStrings.logoutConfirm,
                      textAlign: TextAlign.center,
                      style: AppTypography.appBarTitle,
                    ),
                    const SizedBox(height: AppDimensions.sm),
                    Text(
                      AppStrings.logoutConfirmDesc,
                      textAlign: TextAlign.center,
                      style: AppTypography.subtitle,
                    ),
                    const SizedBox(height: AppDimensions.xxl),
                    PrimaryButton(
                      key: const Key('logout-confirm'),
                      label: AppStrings.logout,
                      isLoading: busy,
                      gradient: _logoutGradient,
                      leading: const Icon(
                        Icons.logout_rounded,
                        size: 20,
                        color: AppColors.white,
                      ),
                      onPressed: () => context.read<ProfileBloc>().add(
                        const ProfileLogoutRequested(),
                      ),
                    ),
                    const SizedBox(height: AppDimensions.md),
                    AnimatedOpacity(
                      duration: const Duration(milliseconds: 200),
                      opacity: busy ? 0.45 : 1,
                      child: PressableScale(
                        onTap: busy ? null : () => Navigator.of(context).pop(),
                        child: Container(
                          height: AppDimensions.buttonHeight,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppColors.iconTint,
                            borderRadius: BorderRadius.circular(
                              AppDimensions.radiusMd,
                            ),
                          ),
                          child: Text(
                            AppStrings.cancel,
                            style: AppTypography.button.copyWith(
                              color: AppColors.purpleMid,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Pink-to-red, so the confirm action reads as destructive.
const LinearGradient _logoutGradient = LinearGradient(
  colors: [AppColors.pink, AppColors.decline],
);

/// Gradient logout icon in soft pink halos.
class _LogoutBadge extends StatelessWidget {
  const _LogoutBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 92,
      height: 92,
      padding: const EdgeInsets.all(10),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.tipBg,
      ),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.giftTint,
        ),
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: _logoutGradient,
            boxShadow: [
              BoxShadow(
                color: AppColors.decline.withValues(alpha: 0.35),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: const Icon(
            Icons.logout_rounded,
            size: 26,
            color: AppColors.white,
          ),
        ),
      ),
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
            image: RingAvatar.imageFor(url: profile.avatarUrl),
            size: 105,
            ringWidth: 4,
            ringColor: AppColors.pinkSoft,
          ),
          const SizedBox(height: 14),
          Text(
            profile.age == null
                ? profile.displayName
                : '${profile.displayName}, ${profile.age}',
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
              switch (profile.verificationStatus) {
                VerificationStatus.approved => AppStrings.verifiedPartner,
                VerificationStatus.inReview => AppStrings.underReview,
                VerificationStatus.rejected =>
                  AppStrings.verificationRejectedBadge,
                VerificationStatus.notSubmitted => AppStrings.notVerified,
              },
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

class _ProfileSkeleton extends StatelessWidget {
  const _ProfileSkeleton();

  @override
  Widget build(BuildContext context) {
    return AppShimmer(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppDimensions.pagePadding,
          16,
          AppDimensions.pagePadding,
          AppDimensions.xxl,
        ),
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 18),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
            ),
            child: const Column(
              children: [
                ShimmerBox(width: 105, height: 105, circle: true),
                SizedBox(height: 14),
                ShimmerBox(width: 140, height: 20, radius: 8),
                SizedBox(height: 10),
                ShimmerBox(width: 100, height: 16, radius: 8),
              ],
            ),
          ),
          const SizedBox(height: 20),
          for (var i = 0; i < 5; i++) ...[
            const ShimmerBox(height: 58, radius: AppDimensions.radiusMd),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

class _TodayStatusCard extends StatelessWidget {
  const _TodayStatusCard({required this.summary, required this.onTap});

  final DashboardSummary summary;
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
                        summary.onlineMinutes,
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
