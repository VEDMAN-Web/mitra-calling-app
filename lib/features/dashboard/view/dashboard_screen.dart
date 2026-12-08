import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/mitra_logo.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/shimmer_loading.dart';
import '../../../core/widgets/stat_tile.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/tip_card.dart';
import '../../../data/models/earnings_models.dart';
import '../../users/bloc/users_bloc.dart';
import '../../users/view/user_call_tile.dart';
import '../bloc/dashboard_bloc.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    super.key,
    required this.onOpenRewards,
    required this.onOpenUsers,
  });

  /// Switches the shell to the Rewards tab.
  final VoidCallback onOpenRewards;

  /// Switches the shell to the Users tab.
  final VoidCallback onOpenUsers;

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<DashboardBloc>();
    return MultiBlocListener(
      listeners: [
        BlocListener<DashboardBloc, DashboardState>(
          listenWhen: (p, c) => p.actionErrorId != c.actionErrorId,
          listener: (context, state) =>
              AppSnackbar.error(context, state.actionError!),
        ),
        BlocListener<DashboardBloc, DashboardState>(
          listenWhen: (p, c) => p.toggleCount != c.toggleCount,
          listener: (context, state) => AppSnackbar.show(
            context,
            state.isOnline ? AppStrings.nowOnline : AppStrings.nowOffline,
          ),
        ),
      ],
      child: LightBackground(
        child: SafeArea(
          bottom: false,
          child: BlocBuilder<DashboardBloc, DashboardState>(
            builder: (context, state) {
              final summary = state.summary;
              final gifts = state.gifts;
              return RefreshIndicator(
                onRefresh: () async {
                  bloc.add(const DashboardStarted());
                  await bloc.stream.firstWhere((s) => !s.isRefreshing);
                },
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: ContentWidth(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Header(
                          name: state.profile?.displayName ?? '',
                          isOnline: state.isOnline,
                          isToggling: state.isToggling,
                          onToggle: (v) => bloc.add(DashboardOnlineToggled(v)),
                        ),
                        if (summary != null && gifts != null)
                          _Body(
                            summary: summary,
                            gifts: gifts,
                            onOpenRewards: onOpenRewards,
                            onOpenUsers: onOpenUsers,
                          )
                        else if (state.error != null)
                          ErrorRetryView(
                            message: state.error!,
                            compact: true,
                            onRetry: () => bloc.add(const DashboardStarted()),
                          )
                        else
                          const ShimmerPage(
                            heroHeight: 130,
                            rows: 1,
                            scrollable: false,
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.name,
    required this.isOnline,
    required this.isToggling,
    required this.onToggle,
  });

  final String name;
  final bool isOnline;
  final bool isToggling;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final minHeight = (MediaQuery.sizeOf(context).height * 0.41).clamp(
      250.0,
      380.0,
    );
    return Container(
      constraints: BoxConstraints(minHeight: minHeight),
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.pagePadding,
        10,
        AppDimensions.pagePadding,
        AppDimensions.xxl,
      ),
      decoration: const BoxDecoration(
        gradient: AppColors.dashboardHeaderGradient,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              MitraLogo(fontSize: 26),
              SizedBox(width: 8),
              PartnerBadge(fontSize: 10),
              Spacer(),
              Text('🔔', style: TextStyle(fontSize: 26)),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            '${AppStrings.hiPrefix}$name 👋',
            style: TextStyle(
              fontSize: 14,
              color: Colors.white.withValues(alpha: 0.88),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            AppStrings.readyForToday,
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w700,
              color: AppColors.white,
            ),
          ),
          const SizedBox(height: 14),
          _OnlineCard(
            isOnline: isOnline,
            isToggling: isToggling,
            onToggle: onToggle,
          ),
        ],
      ),
    );
  }
}

class _OnlineCard extends StatelessWidget {
  const _OnlineCard({
    required this.isOnline,
    required this.isToggling,
    required this.onToggle,
  });

  final bool isOnline;

  /// A change is waiting for the server; taps are ignored meanwhile.
  final bool isToggling;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final color = isOnline ? AppColors.success : AppColors.textSecondary;
    return PressableScale(
      onTap: isToggling ? null : () => onToggle(!isOnline),
      scale: 0.99,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        height: 57,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: isOnline ? AppColors.onlineCard : AppColors.surface,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                isOnline ? AppStrings.youAreOnline : AppStrings.youAreOffline,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ),
            _Toggle(value: isOnline, isLoading: isToggling),
          ],
        ),
      ),
    );
  }
}

/// Green pill switch matching the design (the whole card is the tap target).
class _Toggle extends StatelessWidget {
  const _Toggle({required this.value, this.isLoading = false});

  final bool value;

  /// Shows a small spinner on the knob while the server confirms.
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: 53,
      height: 30,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: value ? AppColors.onlineToggle : AppColors.offline,
        borderRadius: BorderRadius.circular(15),
      ),
      child: AnimatedAlign(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          width: 24,
          height: 24,
          decoration: const BoxDecoration(
            color: AppColors.white,
            shape: BoxShape.circle,
          ),
          child: isLoading
              ? const Padding(
                  padding: EdgeInsets.all(5),
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.onlineToggle,
                  ),
                )
              : null,
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.summary,
    required this.gifts,
    required this.onOpenRewards,
    required this.onOpenUsers,
  });

  final DashboardSummary summary;
  final GiftSummary gifts;
  final VoidCallback onOpenRewards;
  final VoidCallback onOpenUsers;

  @override
  Widget build(BuildContext context) {
    void openPayout() =>
        Navigator.of(context).pushNamed(AppRoutes.payoutSummary);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.pagePadding,
        31,
        AppDimensions.pagePadding,
        AppDimensions.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _EarningCard(
                    gradient: AppColors.fixedPayGradient,
                    label: AppStrings.todaysFixedPay,
                    amount: Formatters.rupees(summary.fixedPay),
                    note: AppStrings.fixedPayNote,
                    onTap: openPayout,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _EarningCard(
                    gradient: AppColors.giftBonusGradient,
                    label: AppStrings.todaysGiftBonus,
                    amount: Formatters.rupees(summary.giftBonus),
                    note: AppStrings.fromGifts(
                      Formatters.diamonds(gifts.giftDiamonds),
                      gifts.sharePercent,
                    ),
                    onTap: onOpenRewards,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),
          const Text(AppStrings.todaysKpis, style: AppTypography.sectionTitle),
          const SizedBox(height: 15),
          Row(
            children: [
              Expanded(
                child: StatTile(
                  emoji: '☎️',
                  value: '${summary.callsCompleted}',
                  label: AppStrings.callsCompleted,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: StatTile(
                  emoji: '⏱️',
                  value: '${summary.talkMinutes}m',
                  label: AppStrings.totalTalkTime,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: StatTile(
                  emoji: '📈',
                  value: '${summary.avgCallMinutes}m',
                  label: AppStrings.avgCallDuration,
                ),
              ),
            ],
          ),
          const SizedBox(height: 26),
          _UsersPreviewSection(onSeeAll: onOpenUsers),
          const SizedBox(height: 15),
          GestureDetector(
            onTap: openPayout,
            child: TipCard(
              title:
                  '${AppStrings.totalDayPayout}'
                  '${Formatters.rupees(summary.totalPayout)}',
              text: AppStrings.totalDayPayoutDesc,
            ),
          ),
        ],
      ),
    );
  }
}

class _EarningCard extends StatelessWidget {
  const _EarningCard({
    required this.gradient,
    required this.label,
    required this.amount,
    required this.note,
    required this.onTap,
  });

  final Gradient gradient;
  final String label;
  final String amount;
  final String note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final soft = Colors.white.withValues(alpha: 0.9);
    return PressableScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: AppColors.purpleBright.withValues(alpha: 0.18),
              blurRadius: 16,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(fontSize: 11.5, color: soft)),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(amount, style: AppTypography.amount),
            ),
            const SizedBox(height: 10),
            Text(
              note,
              style: TextStyle(fontSize: 11, height: 1.35, color: soft),
            ),
          ],
        ),
      ),
    );
  }
}

/// A peek at a few callable users, with a link to the full Users tab.
class _UsersPreviewSection extends StatelessWidget {
  const _UsersPreviewSection({required this.onSeeAll});

  static const int _previewCount = 6;

  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<UsersBloc, UsersState>(
      builder: (context, state) {
        final users = state.users.items.take(_previewCount).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Text(AppStrings.users, style: AppTypography.sectionTitle),
                const Spacer(),
                if (users.isNotEmpty)
                  PressableScale(
                    onTap: onSeeAll,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: 4,
                        horizontal: 2,
                      ),
                      child: Text(
                        AppStrings.seeAll,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppColors.purpleBright,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 15),
            if (state.isLoading)
              const _UsersPreviewShimmer()
            else if (state.error != null && state.users.page == 0)
              ErrorRetryView(
                message: state.error!,
                compact: true,
                onRetry: () =>
                    context.read<UsersBloc>().add(const UsersStarted()),
              )
            else if (users.isEmpty)
              const EmptyStateView(message: AppStrings.noUsers, emoji: '👥')
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 170,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.92,
                ),
                itemCount: users.length,
                itemBuilder: (context, index) =>
                    UserCallTile(user: users[index]),
              ),
          ],
        );
      },
    );
  }
}

class _UsersPreviewShimmer extends StatelessWidget {
  const _UsersPreviewShimmer();

  @override
  Widget build(BuildContext context) {
    return AppShimmer(
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 170,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.92,
        ),
        itemCount: _UsersPreviewSection._previewCount,
        itemBuilder: (context, index) => const ShimmerBox(
          height: double.infinity,
          radius: AppDimensions.radiusMd,
        ),
      ),
    );
  }
}
