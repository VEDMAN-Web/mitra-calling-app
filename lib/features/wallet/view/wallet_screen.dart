import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/icon_tile.dart';
import '../../../core/widgets/list_card.dart';
import '../../../core/widgets/outline_pill_button.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/partner_app_bar.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/shimmer_loading.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/models/wallet_models.dart';
import '../../../data/repositories/wallet_repository.dart';
import '../bloc/wallet_bloc.dart';

/// Wallet balance, payout details, ledger and withdrawals.
class WalletScreen extends StatelessWidget {
  const WalletScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) =>
          WalletBloc(repository: ctx.read<WalletRepository>())
            ..add(const WalletStarted()),
      child: BlocListener<WalletBloc, WalletState>(
        listenWhen: (p, c) => p.noticeId != c.noticeId,
        listener: (context, state) =>
            AppSnackbar.show(context, state.notice!, isError: state.isError),
        child: Scaffold(
          body: LightBackground(
            child: SafeArea(
              child: ContentWidth(
                child: Column(
                  children: [
                    const PartnerAppBar(title: AppStrings.wallet),
                    Expanded(
                      child: BlocBuilder<WalletBloc, WalletState>(
                        builder: (context, state) {
                          final bloc = context.read<WalletBloc>();
                          if (state.wallet != null) {
                            return RefreshIndicator(
                              onRefresh: () async {
                                bloc.add(const WalletStarted());
                                await bloc.stream.firstWhere(
                                  (s) => !s.isRefreshing,
                                );
                              },
                              child: LoadMoreListener(
                                onLoadMore: () =>
                                    bloc.add(const WalletMoreRequested()),
                                child: _Content(state: state),
                              ),
                            );
                          }
                          if (state.error != null) {
                            return ErrorRetryView(
                              message: state.error!,
                              onRetry: () => bloc.add(const WalletStarted()),
                            );
                          }
                          return const ShimmerPage(heroHeight: 170, tiles: 0);
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.state});

  final WalletState state;

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<WalletBloc>();
    final wallet = state.wallet!;
    final isTransactions = state.tab == WalletTab.transactions;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.pagePadding,
        16,
        AppDimensions.pagePadding,
        AppDimensions.xxl,
      ),
      children: [
        _BalanceCard(
          wallet: wallet,
          isWithdrawing: state.isWithdrawing,
          onWithdraw: () => _withdraw(context, wallet),
        ),
        const SizedBox(height: 15),
        _PayoutAccountCard(
          account: state.account,
          onTap: () async {
            final saved = await Navigator.of(context)
                .pushNamed(AppRoutes.payoutAccount, arguments: state.account);
            if (saved == true) bloc.add(const WalletStarted());
          },
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: _TabChip(
                label: AppStrings.transactions,
                selected: isTransactions,
                onTap: () =>
                    bloc.add(const WalletTabSelected(WalletTab.transactions)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _TabChip(
                label: AppStrings.withdrawals,
                selected: !isTransactions,
                onTap: () =>
                    bloc.add(const WalletTabSelected(WalletTab.withdrawals)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (isTransactions) ..._transactions(state) else ..._withdrawals(state),
      ],
    );
  }

  List<Widget> _transactions(WalletState state) {
    final items = state.transactions.items;
    if (items.isEmpty) {
      return const [
        EmptyStateView(message: AppStrings.noTransactions, emoji: '🧾'),
      ];
    }
    return [
      ListCard(
        dividerIndent: 15,
        padding: const EdgeInsets.symmetric(vertical: 6),
        children: [
          for (final t in items)
            ListCardRow(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
              leading: IconTile(
                icon: t.isCredit
                    ? Icons.south_west_rounded
                    : Icons.north_east_rounded,
                size: 36,
                iconColor: t.isCredit ? AppColors.success : AppColors.decline,
                background: t.isCredit
                    ? AppColors.successTint
                    : AppColors.giftTint,
              ),
              title: t.label,
              subtitle: t.createdAt == null
                  ? null
                  : Formatters.dateTime(t.createdAt!),
              trailing: Text(
                '${t.isCredit ? '+' : '−'}'
                '${Formatters.paise(t.amountPaise.abs())}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: t.isCredit ? AppColors.success : AppColors.heading,
                ),
              ),
            ),
        ],
      ),
      if (state.transactions.isLoadingMore) const LoadMoreIndicator(),
    ];
  }

  List<Widget> _withdrawals(WalletState state) {
    final items = state.withdrawals.items;
    if (items.isEmpty) {
      return const [
        EmptyStateView(message: AppStrings.noWithdrawalRequests, emoji: '🏦'),
      ];
    }
    return [
      ListCard(
        dividerIndent: 15,
        padding: const EdgeInsets.symmetric(vertical: 6),
        children: [
          for (final w in items)
            ListCardRow(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
              leading: const IconTile(emoji: '🏦', size: 36),
              title: Formatters.paise(w.amountPaise),
              subtitle: [
                if (w.createdAt != null) Formatters.dateTime(w.createdAt!),
                if (w.note != null && w.note!.isNotEmpty) w.note!,
              ].join(' • '),
              trailing: StatusPill(status: w.status),
            ),
        ],
      ),
      if (state.withdrawals.isLoadingMore) const LoadMoreIndicator(),
    ];
  }

  Future<void> _withdraw(BuildContext context, WalletSummary wallet) async {
    if (!wallet.canWithdraw) {
      AppSnackbar.error(context, wallet.whyNot ?? AppStrings.loadFailed);
      return;
    }
    final bloc = context.read<WalletBloc>();
    final amount = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppDimensions.radiusLg),
        ),
      ),
      builder: (_) => _WithdrawSheet(availablePaise: wallet.availablePaise),
    );
    if (amount != null) bloc.add(WalletWithdrawRequested(amount));
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.wallet,
    required this.isWithdrawing,
    required this.onWithdraw,
  });

  final WalletSummary wallet;
  final bool isWithdrawing;
  final VoidCallback onWithdraw;

  @override
  Widget build(BuildContext context) {
    final soft = Colors.white.withValues(alpha: 0.88);
    Widget stat(String label, int paise) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 11, color: soft)),
          const SizedBox(height: 2),
          Text(
            Formatters.paise(paise),
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppColors.white,
            ),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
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
            AppStrings.availableBalance,
            style: TextStyle(fontSize: 13, color: soft),
          ),
          const SizedBox(height: 4),
          Text(
            Formatters.paise(wallet.availablePaise),
            style: AppTypography.amount.copyWith(fontSize: 30),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              stat(AppStrings.pendingLabel, wallet.pendingPaise),
              stat(AppStrings.earnedToday, wallet.earnedTodayPaise),
            ],
          ),
          const SizedBox(height: 16),
          if (isWithdrawing)
            const Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: AppColors.white,
                ),
              ),
            )
          else
            OutlinePillButton(
              label: AppStrings.withdraw,
              height: 42,
              onPressed: onWithdraw,
            ),
          if (!wallet.canWithdraw && wallet.whyNot != null) ...[
            const SizedBox(height: 10),
            Text(
              wallet.whyNot!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: soft),
            ),
          ],
        ],
      ),
    );
  }
}

class _PayoutAccountCard extends StatelessWidget {
  const _PayoutAccountCard({required this.account, required this.onTap});

  final PayoutAccount? account;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final account = this.account;
    return ListCard(
      children: [
        ListCardRow(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 14),
          leading: IconTile(emoji: account == null ? '➕' : '🏦'),
          title: account == null
              ? AppStrings.addPayoutDetails
              : '${AppStrings.payoutDetails} • ${account.method.label}',
          subtitle: account == null
              ? AppStrings.addPayoutDetailsDesc
              : [
                  account.summary,
                  if (account.rejectionReason != null &&
                      account.status == 'rejected')
                    account.rejectionReason!,
                ].where((s) => s.isNotEmpty).join('\n'),
          trailing: account == null
              ? const RowChevron()
              : StatusPill(status: account.status),
          onTap: onTap,
        ),
      ],
    );
  }
}

/// Coloured label for pending / approved / paid / rejected.
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (label, color, background) = switch (status) {
      'approved' => (
        AppStrings.statusApproved,
        AppColors.success,
        AppColors.successTint,
      ),
      'paid' || 'completed' => (
        AppStrings.statusPaid,
        AppColors.success,
        AppColors.successTint,
      ),
      'rejected' => (
        AppStrings.statusRejected,
        AppColors.decline,
        AppColors.giftTint,
      ),
      _ => (
        AppStrings.statusPending,
        AppColors.purpleBright,
        AppColors.iconTint,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}

class _TabChip extends StatelessWidget {
  const _TabChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          gradient: selected ? AppColors.buttonGradient : null,
          color: selected ? null : AppColors.surface,
          borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
          border: Border.all(
            color: selected ? Colors.transparent : AppColors.border,
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: selected ? AppColors.white : AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}

/// Amount entry; pops with the amount in paise.
class _WithdrawSheet extends StatefulWidget {
  const _WithdrawSheet({required this.availablePaise});

  final int availablePaise;

  @override
  State<_WithdrawSheet> createState() => _WithdrawSheetState();
}

class _WithdrawSheetState extends State<_WithdrawSheet> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final rupees = double.tryParse(_controller.text.trim());
    final paise = rupees == null ? 0 : (rupees * 100).round();
    if (paise <= 0 || paise > widget.availablePaise) {
      setState(() => _error = AppStrings.invalidAmount);
      return;
    }
    Navigator.of(context).pop(paise);
  }

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
      borderSide: const BorderSide(color: AppColors.fieldBorder),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppDimensions.pagePadding,
        22,
        AppDimensions.pagePadding,
        MediaQuery.viewInsetsOf(context).bottom + AppDimensions.xxl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            AppStrings.withdrawMoney,
            style: AppTypography.sectionTitle,
          ),
          const SizedBox(height: 4),
          Text(
            AppStrings.maxWithdrawal(Formatters.paise(widget.availablePaise)),
            style: AppTypography.caption,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
            ],
            onSubmitted: (_) => _submit(),
            style: AppTypography.field,
            decoration: InputDecoration(
              hintText: AppStrings.amountHint,
              prefixText: '💎 ',
              errorText: _error,
              isDense: true,
              border: border,
              enabledBorder: border,
              focusedBorder: border,
            ),
          ),
          const SizedBox(height: 18),
          PrimaryButton(
            label: AppStrings.requestWithdrawal,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
