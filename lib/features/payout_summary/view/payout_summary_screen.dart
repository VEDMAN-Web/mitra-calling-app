import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/list_card.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/partner_app_bar.dart';
import '../../../data/models/daily_summary.dart';
import '../../../data/repositories/partner_repository.dart';
import '../bloc/payout_summary_bloc.dart';

class PayoutSummaryScreen extends StatelessWidget {
  const PayoutSummaryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) =>
          PayoutSummaryBloc(repository: ctx.read<PartnerRepository>())
            ..add(const PayoutSummaryStarted()),
      child: Scaffold(
        body: LightBackground(
          child: SafeArea(
            child: ContentWidth(
              child: Column(
                children: [
                  const PartnerAppBar(title: AppStrings.dailyPayoutSummary),
                  Expanded(
                    child: BlocBuilder<PayoutSummaryBloc, PayoutSummaryState>(
                      builder: (context, state) => state.summary == null
                          ? const Center(child: CircularProgressIndicator())
                          : _Content(summary: state.summary!),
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

class _Content extends StatelessWidget {
  const _Content({required this.summary});

  final DailySummary summary;

  @override
  Widget build(BuildContext context) {
    const minutes = AppStrings.minutes;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.pagePadding,
        16,
        AppDimensions.pagePadding,
        AppDimensions.xxl,
      ),
      children: [
        _TotalCard(summary: summary),
        const SizedBox(height: 15),
        ListCard(
          dividerIndent: 15,
          padding: const EdgeInsets.symmetric(vertical: 12),
          children: [
            _KpiRow(
              label: AppStrings.callsCompleted,
              value: '${summary.callsCompleted}',
            ),
            _KpiRow(
              label: AppStrings.totalTalkTime,
              value: '${summary.talkMinutes} $minutes',
            ),
            _KpiRow(
              label: AppStrings.averageCallDuration,
              value: '${summary.avgCallMinutes} $minutes',
            ),
            _KpiRow(
              label: AppStrings.settlementStatus,
              value: summary.settlementStatus,
              valueColor: AppColors.success,
            ),
          ],
        ),
        const SizedBox(height: 15),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 17, 16, 17),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
            border: Border.all(color: AppColors.border),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(AppStrings.noWithdrawals, style: AppTypography.rowTitle),
              SizedBox(height: 8),
              Text(
                AppStrings.noWithdrawalsDesc,
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.4,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 15),
        const ListCard(
          children: [
            _InfoRow(
              emoji: '📍',
              title: AppStrings.settlementMethod,
              subtitle: AppStrings.settlementMethodDesc,
            ),
            _InfoRow(
              emoji: '📊',
              title: AppStrings.kpiTracking,
              subtitle: AppStrings.kpiTrackingDesc,
            ),
            _InfoRow(
              emoji: '✅',
              title: AppStrings.attendanceEligible,
              subtitle: AppStrings.attendanceEligibleDesc,
            ),
          ],
        ),
      ],
    );
  }
}

class _TotalCard extends StatelessWidget {
  const _TotalCard({required this.summary});

  final DailySummary summary;

  @override
  Widget build(BuildContext context) {
    final soft = Colors.white.withValues(alpha: 0.9);
    final line = Divider(
      height: 1,
      color: Colors.white.withValues(alpha: 0.25),
    );
    Widget row(String label, int amount, {bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: bold ? 15 : 13.5,
                fontWeight: bold ? FontWeight.w900 : FontWeight.w400,
                color: bold ? AppColors.white : soft,
              ),
            ),
          ),
          Text(
            Formatters.rupees(amount),
            style: TextStyle(
              fontSize: bold ? 15 : 13.5,
              fontWeight: FontWeight.w800,
              color: AppColors.white,
            ),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 12),
      decoration: BoxDecoration(
        gradient: AppColors.summaryCardGradient,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
        boxShadow: [
          BoxShadow(
            color: AppColors.purpleBright.withValues(alpha: 0.2),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${AppStrings.forPrefix}${Formatters.date(summary.date)}',
            style: TextStyle(fontSize: 11, color: soft),
          ),
          const SizedBox(height: 2),
          Text(
            '${Formatters.rupees(summary.totalPayout)}${AppStrings.totalSuffix}',
            style: AppTypography.amount.copyWith(fontSize: 24),
          ),
          const SizedBox(height: 8),
          row(AppStrings.fixedDailyPay, summary.fixedPay),
          line,
          row(AppStrings.giftBonusEarned, summary.giftBonus),
          line,
          row(AppStrings.finalDayPayout, summary.totalPayout, bold: true),
        ],
      ),
    );
  }
}

class _KpiRow extends StatelessWidget {
  const _KpiRow({required this.label, required this.value, this.valueColor});

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 190),
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: valueColor ?? AppColors.heading,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.emoji,
    required this.title,
    required this.subtitle,
  });

  final String emoji;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return ListCardRow(
      padding: const EdgeInsets.fromLTRB(15, 15, 15, 14),
      crossAxisAlignment: CrossAxisAlignment.start,
      leading: SizedBox(
        width: 22,
        child: Text(emoji, style: const TextStyle(fontSize: 18)),
      ),
      title: title,
      subtitle: subtitle,
    );
  }
}
