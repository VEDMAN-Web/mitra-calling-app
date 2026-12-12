import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/icon_tile.dart';
import '../../../core/widgets/list_card.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/partner_app_bar.dart';
import '../../../core/widgets/shimmer_loading.dart';
import '../../../core/widgets/stat_tile.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/tip_card.dart';
import '../../../data/models/earnings_models.dart';
import '../../../data/models/gift_record.dart';
import '../../../data/models/paginated_list.dart';
import '../bloc/gift_rewards_bloc.dart';

class GiftRewardsScreen extends StatelessWidget {
  const GiftRewardsScreen({super.key, required this.onBack});

  /// Back chevron: returns to the Home tab.
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return LightBackground(
      child: SafeArea(
        bottom: false,
        child: ContentWidth(
          child: Column(
            children: [
              PartnerAppBar(title: AppStrings.giftRewards, onBack: onBack),
              Expanded(
                child: BlocBuilder<GiftRewardsBloc, GiftRewardsState>(
                  builder: (context, state) {
                    final bloc = context.read<GiftRewardsBloc>();
                    if (state.summary != null) {
                      return RefreshIndicator(
                        onRefresh: () async {
                          bloc.add(const GiftRewardsStarted());
                          await bloc.stream.firstWhere((s) => !s.isRefreshing);
                        },
                        child: LoadMoreListener(
                          onLoadMore: () =>
                              bloc.add(const GiftRewardsMoreRequested()),
                          child: _Content(
                            summary: state.summary!,
                            gifts: state.gifts,
                          ),
                        ),
                      );
                    }
                    if (state.error != null) {
                      return ErrorRetryView(
                        message: state.error!,
                        onRetry: () => bloc.add(const GiftRewardsStarted()),
                      );
                    }
                    return const ShimmerPage();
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
  const _Content({required this.summary, required this.gifts});

  final GiftSummary summary;
  final PagedItems<GiftRecord> gifts;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.pagePadding,
        16,
        AppDimensions.pagePadding,
        AppDimensions.xxl,
      ),
      children: [
        _BonusCard(summary: summary),
        const SizedBox(height: 17),
        Row(
          children: [
            Expanded(
              child: StatTile(
                label: AppStrings.giftValue,
                value: Formatters.diamonds(summary.giftDiamonds),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: StatTile(
                label: AppStrings.yourShare,
                value: '${summary.sharePercent}%',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: StatTile(
                label: AppStrings.totalGifts,
                value: '${summary.giftsCount}',
              ),
            ),
          ],
        ),
        const SizedBox(height: 30),
        const Text(AppStrings.giftHistory, style: AppTypography.sectionTitle),
        const SizedBox(height: 15),
        if (gifts.items.isEmpty)
          const EmptyStateView(message: AppStrings.noGiftsYet, emoji: '🎁')
        else
          ListCard(
            dividerIndent: 15,
            padding: const EdgeInsets.symmetric(vertical: 10),
            children: [
              for (final gift in gifts.items)
                ListCardRow(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  leading: IconTile(
                    emoji: gift.emoji,
                    size: 40,
                    radius: 12,
                    background: AppColors.giftTint,
                  ),
                  title: gift.name,
                  subtitle: [
                    if (gift.from.isNotEmpty) gift.from,
                    if (gift.createdAt != null)
                      Formatters.dateTime(gift.createdAt!),
                    '${AppStrings.valuePrefix}'
                        '${Formatters.diamonds(gift.valueDiamonds)}',
                  ].join(' • '),
                  trailing: Text(
                    '+${Formatters.rupees(gift.bonus)}',
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.success,
                    ),
                  ),
                ),
            ],
          ),
        // if (gifts.isLoadingMore) const LoadMoreIndicator(),
        // const SizedBox(height: 15),
        // const TipCard(
        //   title: AppStrings.howThisWorks,
        //   text: AppStrings.howThisWorksDesc,
        //   padding: EdgeInsets.fromLTRB(16, 20, 16, 18),
        // ),
      ],
    );
  }
}

class _BonusCard extends StatelessWidget {
  const _BonusCard({required this.summary});

  final GiftSummary summary;

  @override
  Widget build(BuildContext context) {
    final soft = Colors.white.withValues(alpha: 0.88);
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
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
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppStrings.todaysGiftBonus,
                  style: TextStyle(fontSize: 13.5, color: soft),
                ),
                const SizedBox(height: 4),
                Text(
                  Formatters.rupees(summary.bonusInr),
                  style: AppTypography.amount.copyWith(fontSize: 30),
                ),
                const SizedBox(height: 14),
                Text(
                  AppStrings.giftShareToday,
                  style: TextStyle(fontSize: 11, color: soft),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 53,
            height: 53,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: AppColors.badgePink,
              shape: BoxShape.circle,
            ),
            child: const Text('🎁', style: TextStyle(fontSize: 26)),
          ),
        ],
      ),
    );
  }
}
