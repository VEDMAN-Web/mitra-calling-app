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
import '../../../core/widgets/state_views.dart';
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
      decoration: BoxDecoration(
        gradient: AppColors.dashboardHeaderGradient,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(34)),
        boxShadow: [
          BoxShadow(
            color: AppColors.purpleDeep.withValues(alpha: 0.28),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(34)),
        child: Stack(
          children: [
            // Soft decorative glows.
            Positioned(
              right: -50,
              top: -40,
              child: _Glow(size: 170, alpha: 0.10),
            ),
            Positioned(
              left: -60,
              bottom: -70,
              child: _Glow(size: 190, alpha: 0.07),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            MitraLogo(fontSize: 26),
                            SizedBox(width: 8),
                            PartnerBadge(fontSize: 10),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Spacer(),
                    Container(
                      width: 42,
                      height: 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.28),
                        ),
                      ),
                      child: const Text('🔔', style: TextStyle(fontSize: 21)),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Text(
                  '${AppStrings.hiPrefix}$name 👋',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  AppStrings.readyForToday,
                  style: TextStyle(
                    fontSize: 25,
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.white,
                  ),
                ),
                const SizedBox(height: 18),
                _OnlineCard(
                  isOnline: isOnline,
                  isToggling: isToggling,
                  onToggle: onToggle,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.size, required this.alpha});

  final double size;
  final double alpha;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: Colors.white.withValues(alpha: alpha),
    ),
  );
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
      analyticsName: 'online_toggle',
      onTap: isToggling ? null : () => onToggle(!isOnline),
      scale: 0.99,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        height: 62,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: isOnline ? AppColors.onlineCard : AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: AppColors.purpleDeep.withValues(alpha: 0.25),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Container(
                width: 11,
                height: 11,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  boxShadow: isOnline
                      ? [
                          BoxShadow(
                            color: color.withValues(alpha: 0.6),
                            blurRadius: 6,
                          ),
                        ]
                      : null,
                ),
              ),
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
      width: 56,
      height: 32,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: value ? AppColors.onlineToggle : AppColors.offline,
        borderRadius: BorderRadius.circular(16),
      ),
      child: AnimatedAlign(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          width: 26,
          height: 26,
          decoration: const BoxDecoration(
            color: AppColors.white,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 4,
                offset: Offset(0, 1),
              ),
            ],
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
                    icon: Icons.account_balance_wallet_rounded,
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
                    icon: Icons.card_giftcard_rounded,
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
          const _SectionTitle(AppStrings.todaysKpis),
          const SizedBox(height: 15),
          Row(
            children: [
              Expanded(
                child: _KpiTile(
                  emoji: '☎️',
                  value: '${summary.callsCompleted}',
                  label: AppStrings.callsCompleted,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _KpiTile(
                  emoji: '⏱️',
                  value: '${summary.talkMinutes}m',
                  label: AppStrings.totalTalkTime,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _KpiTile(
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
          PressableScale(
            analyticsName: 'payout_banner',
            onTap: openPayout,
            scale: 0.99,
            child: _PayoutBanner(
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

/// Section heading with a small brand-gradient accent bar.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 4,
          height: 18,
          decoration: BoxDecoration(
            gradient: AppColors.buttonGradient,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(text, style: AppTypography.sectionTitle),
      ],
    );
  }
}

/// A KPI metric: tinted icon badge, value and label on a soft-shadow card.
class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.emoji,
    required this.value,
    required this.label,
  });

  final String emoji;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.sm,
        vertical: 14,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd + 2),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.purpleBright.withValues(alpha: 0.10),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.pinkTint, AppColors.iconTint],
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(emoji, style: const TextStyle(fontSize: 18, height: 1)),
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                color: AppColors.heading,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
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

/// Total-day payout banner with a brand-tinted background and a chevron.
class _PayoutBanner extends StatelessWidget {
  const _PayoutBanner({required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.tipBg, AppColors.pinkTint],
        ),
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd + 2),
        border: Border.all(color: AppColors.tipBorder),
        boxShadow: [
          BoxShadow(
            color: AppColors.pink.withValues(alpha: 0.12),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: AppColors.buttonGradient,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.payments_rounded,
              size: 22,
              color: AppColors.white,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.tipTitle,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  text,
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.tipTitle),
        ],
      ),
    );
  }
}

class _EarningCard extends StatelessWidget {
  const _EarningCard({
    required this.gradient,
    required this.icon,
    required this.label,
    required this.amount,
    required this.note,
    required this.onTap,
  });

  final Gradient gradient;
  final IconData icon;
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
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: AppColors.purpleBright.withValues(alpha: 0.28),
              blurRadius: 18,
              offset: const Offset(0, 9),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Stack(
            children: [
              Positioned(
                right: -26,
                top: -26,
                child: _Glow(size: 90, alpha: 0.14),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.22),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(icon, size: 16, color: AppColors.white),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: soft,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(amount, style: AppTypography.amount),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      note,
                      style: TextStyle(fontSize: 11, height: 1.35, color: soft),
                    ),
                  ],
                ),
              ),
            ],
          ),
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
                const _SectionTitle(AppStrings.users),
                const Spacer(),
                if (users.isNotEmpty)
                  PressableScale(
                    analyticsName: 'see_all',
                    onTap: onSeeAll,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 6,
                        horizontal: 12,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.iconTint,
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusPill,
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            AppStrings.seeAll,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.purpleMid,
                            ),
                          ),
                          SizedBox(width: 2),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: AppColors.purpleMid,
                          ),
                        ],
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
