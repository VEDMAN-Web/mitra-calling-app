import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/icon_tile.dart';
import '../../../core/widgets/list_card.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/partner_app_bar.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../data/models/earnings_models.dart';
import '../../../data/models/partner_profile.dart';
import '../../safety/view/help_safety_screen.dart';
import '../../web_page/view/web_page_screen.dart';
import '../bloc/profile_bloc.dart';

/// Profile-related options (edit profile, verification, wallet, availability,
/// help, log out), opened from the gear icon on the profile header.
class ProfileSettingsScreen extends StatelessWidget {
  const ProfileSettingsScreen({super.key, required this.onOpenAvailability});

  /// Availability lives on the Home tab's online toggle.
  final VoidCallback onOpenAvailability;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LightBackground(
        child: SafeArea(
          bottom: false,
          child: ContentWidth(
            child: Column(
              children: [
                const PartnerAppBar(title: AppStrings.settings),
                Expanded(
                  child: BlocBuilder<ProfileBloc, ProfileState>(
                    builder: (context, state) {
                      if (!state.hasData) return const SizedBox.shrink();
                      return _SettingsList(
                        profile: state.profile!,
                        summary: state.summary!,
                        onOpenAvailability: () {
                          Navigator.of(context).pop();
                          onOpenAvailability();
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsList extends StatelessWidget {
  const _SettingsList({
    required this.profile,
    required this.summary,
    required this.onOpenAvailability,
  });

  final PartnerProfile profile;
  final DashboardSummary summary;
  final VoidCallback onOpenAvailability;

  Future<void> _confirmLogout(BuildContext context, {bool delete = false}) {
    final bloc = context.read<ProfileBloc>();
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => BlocProvider.value(
        value: bloc,
        child: _LogoutDialog(deleteAccount: delete),
      ),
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
        ListCard(
          children: [
            ListCardRow(
              padding: rowPadding,
              leading: const IconTile(icon: Icons.edit_rounded),
              title: AppStrings.editProfile,
              analyticsName: AppStrings.editProfile,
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
              analyticsName: AppStrings.verificationStatus,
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
            // ListCardRow(
            //   padding: rowPadding,
            //   leading: const IconTile(emoji: '💰'),
            //   title: AppStrings.walletPayouts,
            //   analyticsName: AppStrings.walletPayouts,
            //   subtitle: AppStrings.walletPayoutsDesc,
            //   trailing: const RowChevron(),
            //   onTap: () => navigator.pushNamed(AppRoutes.wallet),
            // ),
            ListCardRow(
              padding: rowPadding,
              leading: const IconTile(emoji: '📊'),
              title: AppStrings.kpiPayoutPolicy,
              analyticsName: AppStrings.kpiPayoutPolicy,
              subtitle: AppStrings.kpiPayoutPolicyDesc,
              trailing: const RowChevron(),
              onTap: () => navigator.pushNamed(AppRoutes.payoutSummary),
            ),
            // ListCardRow(
            //   padding: rowPadding,
            //   leading: const IconTile(emoji: '🟢'),
            //   title: AppStrings.availabilitySettings,
            //   analyticsName: AppStrings.availabilitySettings,
            //   subtitle: AppStrings.availabilitySettingsDesc,
            //   trailing: const RowChevron(),
            //   onTap: onOpenAvailability,
            // ),
            // ListCardRow(
            //   padding: rowPadding,
            //   leading: const IconTile(emoji: '🛟'),
            //   title: AppStrings.helpSafety,
            //   analyticsName: AppStrings.helpSafety,
            //   subtitle: AppStrings.helpSafetyDesc,
            //   trailing: const RowChevron(),
            //   onTap: () => navigator.push(
            //     MaterialPageRoute<void>(
            //       settings: const RouteSettings(name: 'help_safety'),
            //       builder: (_) => const HelpSafetyScreen(),
            //     ),
            //   ),
            // ),
            ListCardRow(
              padding: rowPadding,
              leading: const IconTile(icon: Icons.description_rounded),
              title: AppStrings.termsConditions,
              analyticsName: AppStrings.termsConditions,
              subtitle: AppStrings.termsConditionsDesc,
              trailing: const RowChevron(),
              onTap: () => navigator.push(
                MaterialPageRoute<void>(
                  settings: const RouteSettings(name: 'terms-conditions'),
                  builder: (_) => const WebPageScreen(
                    title: AppStrings.termsConditions,
                    url: 'https://crushcallspartnerapp.blogspot.com/p/terms-conditions.html',
                  ),
                ),
              ),
            ),
            ListCardRow(
              padding: rowPadding,
              leading: const IconTile(icon: Icons.privacy_tip_rounded),
              title: AppStrings.privacyPolicy,
              analyticsName: AppStrings.privacyPolicy,
              subtitle: AppStrings.privacyPolicyDesc,
              trailing: const RowChevron(),
              onTap: () => navigator.push(
                MaterialPageRoute<void>(
                  settings: const RouteSettings(name: 'privacy-policy'),
                  builder: (_) => const WebPageScreen(
                    title: AppStrings.privacyPolicy,
                    url: 'https://crushcallspartnerapp.blogspot.com/p/privacy-policy.html',
                  ),
                ),
              ),
            ),
            ListCardRow(
              padding: rowPadding,
              leading: const IconTile(icon: Icons.support_agent_rounded),
              title: AppStrings.helpSupport,
              analyticsName: AppStrings.helpSupport,
              subtitle: AppStrings.helpSupportDesc,
              trailing: const RowChevron(),
              onTap: () => navigator.push(
                MaterialPageRoute<void>(
                  settings: const RouteSettings(name: 'help-support'),
                  builder: (_) => const WebPageScreen(
                    title: AppStrings.helpSupport,
                    url: 'https://crushcallspartnerapp.blogspot.com/p/help-support.html',
                  ),
                ),
              ),
            ),
            ListCardRow(
              padding: rowPadding,
              leading: const IconTile(
                icon: Icons.logout_rounded,
                iconColor: AppColors.decline,
              ),
              title: AppStrings.logout,
              analyticsName: AppStrings.logout,
              subtitle: AppStrings.logoutDesc,
              trailing: const RowChevron(),
              onTap: () => _confirmLogout(context),
            ),
            ListCardRow(
              padding: rowPadding,
              leading: const IconTile(
                icon: Icons.delete_forever_rounded,
                iconColor: AppColors.decline,
              ),
              title: AppStrings.deleteAccount,
              analyticsName: AppStrings.deleteAccount,
              subtitle: AppStrings.deleteAccountDesc,
              trailing: const RowChevron(),
              onTap: () => _confirmLogout(context, delete: true),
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

/// Asks before logging out (or deleting the account), then shows progress
/// until the request ends.
///
/// On success the screen's listener replaces the whole stack with Login.
/// On failure the dialog closes and the screen shows the error.
class _LogoutDialog extends StatelessWidget {
  const _LogoutDialog({this.deleteAccount = false});

  final bool deleteAccount;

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
                    _LogoutBadge(
                      icon: deleteAccount
                          ? Icons.delete_forever_rounded
                          : Icons.logout_rounded,
                    ),
                    const SizedBox(height: AppDimensions.xl),
                    Text(
                      deleteAccount
                          ? AppStrings.deleteAccountConfirm
                          : AppStrings.logoutConfirm,
                      textAlign: TextAlign.center,
                      style: AppTypography.appBarTitle,
                    ),
                    const SizedBox(height: AppDimensions.sm),
                    Text(
                      deleteAccount
                          ? AppStrings.deleteAccountConfirmDesc
                          : AppStrings.logoutConfirmDesc,
                      textAlign: TextAlign.center,
                      style: AppTypography.subtitle,
                    ),
                    const SizedBox(height: AppDimensions.xxl),
                    PrimaryButton(
                      key: Key(
                        deleteAccount ? 'delete-account-confirm' : 'logout-confirm',
                      ),
                      label: deleteAccount
                          ? AppStrings.deleteAccount
                          : AppStrings.logout,
                      isLoading: busy,
                      gradient: _logoutGradient,
                      leading: Icon(
                        deleteAccount
                            ? Icons.delete_forever_rounded
                            : Icons.logout_rounded,
                        size: 20,
                        color: AppColors.white,
                      ),
                      onPressed: () => context.read<ProfileBloc>().add(
                        deleteAccount
                            ? const ProfileDeleteAccountRequested()
                            : const ProfileLogoutRequested(),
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
  const _LogoutBadge({this.icon = Icons.logout_rounded});

  final IconData icon;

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
          child: Icon(icon, size: 26, color: AppColors.white),
        ),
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
