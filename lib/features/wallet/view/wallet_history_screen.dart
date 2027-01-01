import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/avatar_image.dart';
import '../../../core/widgets/blocked_badge.dart';
import '../../../core/widgets/coin_icon.dart';
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/network_image_fallback.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/shimmer.dart';
import '../../../data/models/diamond_history_response.dart';
import '../../../data/repositories/diamond_repository.dart';
import '../../../data/repositories/safety_repository.dart';
import '../../partner_safety/view/unblock_partner_dialog.dart';

class WalletHistoryScreen extends StatefulWidget {
  const WalletHistoryScreen({super.key});

  @override
  State<WalletHistoryScreen> createState() => _WalletHistoryScreenState();
}

class _WalletHistoryScreenState extends State<WalletHistoryScreen> {
  static const int _pageSize = 20;
  static const String _allTypes = 'purchase,gift_sent,call_deduction';

  static const List<({String key, String label})> _filters = [
    (key: _allTypes, label: 'All'),
    (key: 'purchase', label: 'Purchased'),
    (key: 'call_deduction', label: 'Calls'),
    (key: 'gift_sent', label: 'Gifts'),
  ];

  final ScrollController _scroll = ScrollController();
  StreamSubscription<BlockStatusChange>? _blockSub;

  String _selectedType = _allTypes;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  int _diamondBalance = 0;
  DiamondHistorySummary _summary = const DiamondHistorySummary();
  List<DiamondTransaction> _items = const [];
  int _page = 1;
  bool _hasMore = false;

  @override
  void initState() {
    super.initState();
    _diamondBalance = context.read<DiamondRepository>().latestBalance ?? 0;
    _scroll.addListener(_onScroll);
    try {
      _blockSub = context.read<SafetyRepository>().blockChanges.listen((
        change,
      ) {
        if (!mounted) return;
        setState(() {
          _items = [
            for (final tx in _items)
              if (tx.partner?.id == change.partnerId)
                tx.copyWith(
                  partner: tx.partner!.copyWith(isBlocked: change.isBlocked),
                )
              else
                tx,
          ];
        });
      });
    } catch (_) {}
    _load(page: 1);
  }

  @override
  void dispose() {
    _blockSub?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final pos = _scroll.position;
    if (pos.extentAfter < 240 && _hasMore && !_loading && !_loadingMore) {
      _load(page: _page + 1);
    }
  }

  Future<void> _load({required int page, bool refresh = false}) async {
    final isFirst = page == 1;
    if (isFirst && !refresh) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else if (!isFirst) {
      setState(() => _loadingMore = true);
    }

    final requestedType = _selectedType;
    try {
      final res = await context.read<DiamondRepository>().getHistory(
        page: page,
        limit: _pageSize,
        type: requestedType,
      );
      if (!mounted || requestedType != _selectedType) return;
      setState(() {
        _diamondBalance = res.diamondBalance;
        _summary = res.summary;
        _page = res.page;
        _hasMore = res.hasMore;
        _items = isFirst
            ? res.transactions
            : [..._items, ...res.transactions];
        _loading = false;
        _loadingMore = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted || requestedType != _selectedType) return;
      final msg = e is ApiException ? e.message : AppStrings.somethingWentWrong;
      if (isFirst) {
        setState(() {
          _loading = false;
          _loadingMore = false;
          _error = msg;
        });
      } else {
        setState(() => _loadingMore = false);
      }
    }
  }

  void _selectFilter(String type) {
    if (_selectedType == type) return;
    setState(() {
      _selectedType = type;
      _items = const [];
      _page = 1;
      _hasMore = false;
    });
    _load(page: 1);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SoftBackdrop(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _Header(balance: _diamondBalance),
              _FilterBar(
                filters: _filters,
                selected: _selectedType,
                onSelect: _selectFilter,
              ),
              Expanded(
                child: _loading
                    ? const _HistoryShimmer()
                    : _error != null
                    ? _ErrorView(
                        message: _error!,
                        onRetry: () => _load(page: 1),
                      )
                    : RefreshIndicator(
                        color: AppColors.pinkDeep,
                        onRefresh: () => _load(page: 1, refresh: true),
                        child: _items.isEmpty
                            ? const _EmptyView()
                            : ListView.builder(
                                controller: _scroll,
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: EdgeInsets.fromLTRB(
                                  AppDimensions.lg,
                                  AppDimensions.xs,
                                  AppDimensions.lg,
                                  MediaQuery.paddingOf(context).bottom +
                                      AppDimensions.xl,
                                ),
                                itemCount:
                                    _items.length + 1 + (_loadingMore ? 1 : 0),
                                itemBuilder: (context, index) {
                                  if (index == 0) {
                                    return Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: AppDimensions.md,
                                      ),
                                      child: _SummaryCard(
                                        balance: _diamondBalance,
                                        summary: _summary,
                                      ),
                                    );
                                  }
                                  final itemIndex = index - 1;
                                  if (itemIndex >= _items.length) {
                                    return const Padding(
                                      padding: EdgeInsets.symmetric(
                                        vertical: AppDimensions.md,
                                      ),
                                      child: Center(
                                        child: SizedBox(
                                          width: 24,
                                          height: 24,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.5,
                                            color: AppColors.pinkDeep,
                                          ),
                                        ),
                                      ),
                                    );
                                  }
                                  return _TransactionTile(
                                    tx: _items[itemIndex],
                                  );
                                },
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

class _Header extends StatelessWidget {
  const _Header({required this.balance});

  final int balance;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.md,
        AppDimensions.sm,
        AppDimensions.lg,
        AppDimensions.sm,
      ),
      child: Row(
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Navigator.of(context).maybePop(),
              child: Container(
                width: 40,
                height: 40,
                decoration: Glass.card(radius: 20),
                child: const Icon(
                  Icons.arrow_back_rounded,
                  size: 20,
                  color: AppColors.heading,
                ),
              ),
            ),
          ),
          const SizedBox(width: AppDimensions.md),
          Expanded(
            child: Text(
              'Wallet History',
              style: AppTypography.screenTitle.copyWith(fontSize: 22),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: Glass.card(radius: 20),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CoinIcon(size: 16),
                const SizedBox(width: 5),
                Text(
                  '$balance',
                  style: AppTypography.bodyBold.copyWith(
                    fontSize: 13.5,
                    color: AppColors.heading,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.filters,
    required this.selected,
    required this.onSelect,
  });

  final List<({String key, String label})> filters;
  final String selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: AppDimensions.lg,
          vertical: 4,
        ),
        itemCount: filters.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppDimensions.sm),
        itemBuilder: (context, index) {
          final f = filters[index];
          final active = f.key == selected;
          return GestureDetector(
            onTap: () => onSelect(f.key),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                gradient: active ? AppColors.buttonGradient : null,
                color: active ? null : Colors.white.withValues(alpha: 0.78),
                borderRadius: BorderRadius.circular(20),
                border: active
                    ? null
                    : Border.all(
                        color: AppColors.purpleBright.withValues(alpha: 0.14),
                      ),
              ),
              alignment: Alignment.center,
              child: Text(
                f.label,
                style: AppTypography.bodyBold.copyWith(
                  fontSize: 13,
                  color: active ? Colors.white : AppColors.textPrimary,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.balance, required this.summary});

  final int balance;
  final DiamondHistorySummary summary;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppDimensions.lg),
      decoration: Glass.card(radius: 22),
      child: Row(
        children: [
          _SummaryStat(
            label: 'Balance',
            value: '$balance',
            color: AppColors.purpleDeep,
          ),
          _divider(),
          _SummaryStat(
            label: 'Credited',
            value: '+${summary.totalCredited}',
            color: AppColors.onlineText,
          ),
          _divider(),
          _SummaryStat(
            label: 'Spent',
            value: '-${summary.totalSpent}',
            color: AppColors.pinkDeep,
          ),
        ],
      ),
    );
  }

  Widget _divider() => Container(
    width: 1,
    height: 30,
    color: AppColors.divider,
    margin: const EdgeInsets.symmetric(horizontal: AppDimensions.sm),
  );
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: AppTypography.captionSmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              const CoinIcon(size: 14),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyBold.copyWith(
                    fontSize: 15,
                    color: color,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TransactionTile extends StatelessWidget {
  const _TransactionTile({required this.tx});

  final DiamondTransaction tx;

  ({IconData icon, Color fg, Color bg, String tag}) get _style =>
      switch (tx.type) {
        'purchase' => (
          icon: Icons.add_card_rounded,
          fg: const Color(0xFF0E8F5B),
          bg: const Color(0xFFE3F7EB),
          tag: 'Purchase',
        ),
        'signup_bonus' => (
          icon: Icons.card_giftcard_rounded,
          fg: AppColors.purpleBright,
          bg: const Color(0xFFF3EAFF),
          tag: 'Bonus',
        ),
        'gift_sent' => (
          icon: Icons.redeem_rounded,
          fg: const Color(0xFFD97706),
          bg: const Color(0xFFFFF3E0),
          tag: tx.giftLabel ?? 'Gift',
        ),
        _ => (
          icon: Icons.videocam_rounded,
          fg: AppColors.pinkDeep,
          bg: AppColors.sayHelloBg,
          tag: 'Video Call',
        ),
      };

  Widget _giftBadgeIcon({required double size, required Color fallbackColor}) {
    if (tx.giftImageUrl != null && tx.giftImageUrl!.isNotEmpty) {
      return ClipOval(
        child: SizedBox(
          width: size,
          height: size,
          child: NetworkImageFallback(
            url: tx.giftImageUrl,
            fit: BoxFit.cover,
          ),
        ),
      );
    }
    if (tx.giftEmoji != null && tx.giftEmoji!.isNotEmpty) {
      return Text(
        tx.giftEmoji!,
        style: TextStyle(fontSize: size * 0.82, height: 1),
      );
    }
    return Icon(Icons.redeem_rounded, size: size * 0.85, color: fallbackColor);
  }

  @override
  Widget build(BuildContext context) {
    final style = _style;
    final credit = tx.isCredit;
    final amountText = credit
        ? '+${tx.amount.abs()}'
        : '-${tx.amount.abs()}';
    final amountColor = credit ? AppColors.onlineText : const Color(0xFFB3123B);
    final isGift = tx.type == 'gift_sent';
    final partner = tx.partner;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: partner == null
          ? null
          : () => Navigator.of(
              context,
            ).pushNamed(AppRoutes.profileDetails, arguments: partner),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(AppDimensions.md),
        decoration: Glass.card(radius: 20),
        child: Row(
          children: [
            if (tx.partnerAvatarUrl != null && tx.partnerAvatarUrl!.isNotEmpty)
              Stack(
                clipBehavior: Clip.none,
                children: [
                  AvatarImage(
                    asset: tx.partnerAvatarUrl!,
                    size: 46,
                    radius: 23,
                  ),
                  Positioned(
                    right: -3,
                    bottom: -3,
                    child: Container(
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: style.bg,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                      child: isGift
                          ? _giftBadgeIcon(size: 13, fallbackColor: style.fg)
                          : Icon(style.icon, size: 12, color: style.fg),
                    ),
                  ),
                ],
              )
            else
              Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: style.bg,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: isGift
                    ? _giftBadgeIcon(size: 24, fallbackColor: style.fg)
                    : Icon(style.icon, size: 22, color: style.fg),
              ),
            const SizedBox(width: AppDimensions.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tx.label.isNotEmpty ? tx.label : style.tag,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyBold.copyWith(
                      fontSize: 14.5,
                      color: AppColors.heading,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: style.bg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isGift) ...[
                              _giftBadgeIcon(size: 12, fallbackColor: style.fg),
                              const SizedBox(width: 4),
                            ],
                            Text(
                              style.tag,
                              style: AppTypography.captionSmall.copyWith(
                                color: style.fg,
                                fontWeight: FontWeight.w700,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (tx.callDurationSeconds != null &&
                          tx.callDurationSeconds! > 0)
                        Text(
                          _formatDuration(tx.callDurationSeconds!),
                          style: AppTypography.captionSmall.copyWith(
                            color: AppColors.textSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                      if (tx.createdAt != null)
                        Text(
                          _formatDateTime(tx.createdAt!),
                          style: AppTypography.captionSmall.copyWith(
                            color: AppColors.textSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                      if (partner != null && partner.isBlocked) ...[
                        const BlockedBadge(compact: true),
                        GestureDetector(
                          key: ValueKey('wallet-unblock-${partner.id}'),
                          onTap: () => showUnblockPartnerDialog(
                            context,
                            partnerId: partner.id,
                            partnerName: partner.name,
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.sayHelloBg,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              AppStrings.unblockAction,
                              style: AppTypography.captionSmall.copyWith(
                                color: AppColors.sayHelloText,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                height: 1.1,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppDimensions.sm),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CoinIcon(size: 14),
                    const SizedBox(width: 4),
                    Text(
                      amountText,
                      style: AppTypography.bodyBold.copyWith(
                        fontSize: 15,
                        color: amountColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Bal: ${tx.balanceAfter}',
                  style: AppTypography.captionSmall.copyWith(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryShimmer extends StatelessWidget {
  const _HistoryShimmer();

  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppDimensions.lg,
          AppDimensions.xs,
          AppDimensions.lg,
          AppDimensions.xl,
        ),
        children: [
          Container(
            height: 76,
            margin: const EdgeInsets.only(bottom: AppDimensions.md),
            decoration: Glass.card(radius: 22),
            padding: const EdgeInsets.symmetric(horizontal: AppDimensions.lg),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                ShimmerBox(width: 68, height: 32, radius: 10),
                ShimmerBox(width: 68, height: 32, radius: 10),
                ShimmerBox(width: 68, height: 32, radius: 10),
              ],
            ),
          ),
          for (var i = 0; i < 7; i++)
            Container(
              height: 76,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(AppDimensions.md),
              decoration: Glass.card(radius: 20),
              child: const Row(
                children: [
                  ShimmerBox(width: 46, height: 46, radius: 23),
                  SizedBox(width: AppDimensions.md),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ShimmerBox(width: 150, height: 14, radius: 7),
                        SizedBox(height: 8),
                        ShimmerBox(width: 105, height: 11, radius: 6),
                      ],
                    ),
                  ),
                  SizedBox(width: AppDimensions.sm),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      ShimmerBox(width: 46, height: 14, radius: 7),
                      SizedBox(height: 8),
                      ShimmerBox(width: 38, height: 10, radius: 5),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView();

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.55,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.receipt_long_rounded,
                  size: 48,
                  color: AppColors.pinkSoft,
                ),
                const SizedBox(height: AppDimensions.md),
                Text(
                  'No transactions yet',
                  style: AppTypography.bodyBold.copyWith(
                    color: AppColors.heading,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Your diamond purchases, calls and gifts will appear here.',
                  textAlign: TextAlign.center,
                  style: AppTypography.caption,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppDimensions.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 44,
              color: AppColors.pinkSoft,
            ),
            const SizedBox(height: AppDimensions.md),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTypography.caption,
            ),
            const SizedBox(height: AppDimensions.lg),
            SizedBox(
              width: 160,
              child: PrimaryButton(label: AppStrings.retry, onPressed: onRetry),
            ),
          ],
        ),
      ),
    );
  }
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _formatDateTime(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.day} ${_months[d.month - 1]}, ${two(d.hour)}:${two(d.minute)}';
}

String _formatDuration(int seconds) {
  if (seconds < 60) return '${seconds}s';
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return s == 0 ? '${m}m' : '${m}m ${s}s';
}
