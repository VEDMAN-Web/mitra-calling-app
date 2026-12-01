import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/outline_pill_button.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/partner_app_bar.dart';
import '../../../core/widgets/shimmer_loading.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/models/partner_profile.dart';
import '../../../data/repositories/partner_repository.dart';
import '../../home/view/home_screen.dart';
import '../bloc/application_status_bloc.dart';

class ApplicationStatusScreen extends StatelessWidget {
  const ApplicationStatusScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final white = Colors.white.withValues(alpha: 0.9);
    return BlocProvider(
      create: (ctx) =>
          ApplicationStatusBloc(repository: ctx.read<PartnerRepository>())
            ..add(const ApplicationStatusStarted()),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          body: DecoratedBox(
            decoration: const BoxDecoration(gradient: AppColors.statusGradient),
            child: SafeArea(
              child: Column(
                children: [
                  const PartnerAppBar(
                    title: AppStrings.applicationStatus,
                    foreground: AppColors.white,
                  ),
                  Expanded(
                    child: ContentWidth(
                      child: FillScrollView(
                        child: Column(
                          children: [
                            const Spacer(flex: 2),
                            const SizedBox(height: 40),
                            Container(
                              width: 115,
                              height: 115,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withValues(alpha: 0.14),
                              ),
                              child: const Icon(
                                Icons.pie_chart_outline_rounded,
                                size: 54,
                                color: AppColors.reviewIcon,
                              ),
                            ),
                            const SizedBox(height: 28),
                            BlocBuilder<
                              ApplicationStatusBloc,
                              ApplicationStatusState
                            >(
                              buildWhen: (p, c) => p.status != c.status,
                              builder: (context, state) {
                                final (title, desc) = switch (state.status) {
                                  VerificationStatus.approved => (
                                    AppStrings.verificationApproved,
                                    AppStrings.verificationApprovedDesc,
                                  ),
                                  VerificationStatus.rejected => (
                                    AppStrings.verificationRejected,
                                    AppStrings.verificationRejectedLongDesc,
                                  ),
                                  _ => (
                                    AppStrings.verificationInReview,
                                    AppStrings.verificationInReviewDesc,
                                  ),
                                };
                                return Column(
                                  children: [
                                    Text(
                                      title,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 30,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      desc,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 15,
                                        height: 1.55,
                                        color: white,
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 32),
                            BlocBuilder<
                              ApplicationStatusBloc,
                              ApplicationStatusState
                            >(
                              builder: (context, state) => _StepsCard(
                                state: state,
                                onRetry: () => context
                                    .read<ApplicationStatusBloc>()
                                    .add(const ApplicationStatusStarted()),
                              ),
                            ),
                            const SizedBox(height: 25),
                            const _NotifyCard(),
                            const SizedBox(height: 35),
                            const Spacer(),
                            BlocBuilder<
                              ApplicationStatusBloc,
                              ApplicationStatusState
                            >(
                              buildWhen: (p, c) => p.status != c.status,
                              builder: (context, state) =>
                                  state.status == VerificationStatus.rejected
                                  ? OutlinePillButton(
                                      label: AppStrings.submitAgain,
                                      borderRadius: AppDimensions.radiusLg,
                                      onPressed: () => Navigator.of(context)
                                          .pushNamed(
                                            AppRoutes.identityVerification,
                                          ),
                                    )
                                  : OutlinePillButton(
                                      label: AppStrings.viewSubmittedProfile,
                                      borderRadius: AppDimensions.radiusLg,
                                      onPressed: () => Navigator.of(context)
                                          .pushNamedAndRemoveUntil(
                                            AppRoutes.home,
                                            (_) => false,
                                            arguments: HomeTab.me.index,
                                          ),
                                    ),
                            ),
                            const SizedBox(height: AppDimensions.lg),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StepsCard extends StatelessWidget {
  const _StepsCard({required this.state, required this.onRetry});

  final ApplicationStatusState state;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final steps = state.steps;
    return Container(
      constraints: const BoxConstraints(minHeight: 170),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (state.isLoading)
            AppShimmer(
              child: Column(
                children: [
                  for (var i = 0; i < 3; i++)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: ShimmerBox(height: 28, radius: 8),
                    ),
                ],
              ),
            ),
          if (state.error != null)
            ErrorRetryView(
              message: state.error!,
              onRetry: onRetry,
              compact: true,
            ),
          for (var i = 0; i < steps.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppColors.divider),
            SizedBox(
              height: 56,
              child: Row(
                children: [
                  Icon(
                    steps[i].isDone
                        ? Icons.check_rounded
                        : Icons.pie_chart_outline_rounded,
                    size: 17,
                    color: steps[i].isDone
                        ? AppColors.success
                        : AppColors.purpleBright,
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Text(
                      steps[i].title,
                      style: AppTypography.rowTitle.copyWith(fontSize: 13.5),
                    ),
                  ),
                  Text(
                    steps[i].isDone ? AppStrings.done : AppStrings.pending,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: steps[i].isDone
                          ? AppColors.success
                          : AppColors.pendingText,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NotifyCard extends StatelessWidget {
  const _NotifyCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
      ),
      child: Column(
        children: [
          const Text('🔔', style: TextStyle(fontSize: 17)),
          const SizedBox(height: 6),
          const Text(
            AppStrings.weWillNotify,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: AppColors.white,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            AppStrings.weWillNotifyDesc,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              color: Colors.white.withValues(alpha: 0.85),
            ),
          ),
        ],
      ),
    );
  }
}
