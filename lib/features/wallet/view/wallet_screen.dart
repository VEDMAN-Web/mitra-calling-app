import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/fade_slide_in.dart';
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/shimmer.dart';
import '../../../core/widgets/shining_diamond.dart';
import '../../../data/models/diamond_package_model.dart';
import '../../../data/models/purchase_notice.dart';
import '../bloc/diamond_bloc.dart';
import '../bloc/wallet_bloc.dart';
import 'diamond_packs.dart';

/// The "Balance" tab: diamond balance, diamond packs and purchase, all from
/// the `/api/diamonds` endpoints.
class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  @override
  void initState() {
    super.initState();
    // Home builds every tab up front; this load of the app-wide coin
    // balance is what the Discover balance chip relies on. (The startup
    // purchase dialog now loads diamond packs itself.)
    context.read<WalletBloc>().add(const CoinBalanceRequested());
  }

  @override
  Widget build(BuildContext context) {
    // The DiamondBloc is provided by Home, so the Discover header shows the
    // same balance as this screen.
    return const _WalletView();
  }
}

class _WalletView extends StatelessWidget {
  const _WalletView();

  static void _showNotice(BuildContext context, PurchaseNotice notice) {
    AppToast.show(
      context,
      message: notice.message,
      icon: notice.isError
          ? Icons.error_outline_rounded
          : Icons.check_circle_rounded,
      iconColor: notice.isError ? AppColors.pinkDeep : AppColors.onlineText,
      iconBackground: notice.isError
          ? AppColors.pinkTint
          : const Color(0xFFE3F7EB),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: [
        BlocListener<DiamondBloc, DiamondState>(
          listenWhen: (a, b) => b.notice != null && a.notice != b.notice,
          listener: (context, state) => _showNotice(context, state.notice!),
        ),
        // Unchanged behaviour: result toast for coin purchases made from the
        // purchase / call-limit dialogs.
        BlocListener<WalletBloc, WalletState>(
          listenWhen: (a, b) => b.notice != null && a.notice != b.notice,
          listener: (context, state) => _showNotice(context, state.notice!),
        ),
      ],
      child: SoftBackdrop(
        child: Column(
          children: [
            const _Header(),
            Expanded(
              child: RefreshIndicator(
                color: AppColors.pinkDeep,
                onRefresh: () async {
                  final bloc = context.read<DiamondBloc>()
                    ..add(const DiamondBalanceRequested(silent: true))
                    ..add(const DiamondPackagesRequested());
                  await bloc.stream.firstWhere(
                    (s) => s.packsStatus != DiamondPacksStatus.loading,
                  );
                },
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    AppDimensions.lg,
                    AppDimensions.sm,
                    AppDimensions.lg,
                    // Room for the floating bottom bar.
                    MediaQuery.paddingOf(context).bottom + AppDimensions.lg,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const FadeSlideIn(child: _BalanceCard()),
                      const SizedBox(height: AppDimensions.xxl),
                      Text(
                        AppStrings.chooseDiamondPack,
                        style: AppTypography.sectionTitle.copyWith(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: AppDimensions.sm),
                      const DiamondPacks(keyPrefix: 'diamond'),
                      const SizedBox(height: AppDimensions.xl),
                      const DiamondBuyButton(keyPrefix: 'diamond'),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Container(
        height: AppDimensions.headerHeight,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: AppDimensions.lg),
        child: Text(
          AppStrings.myWalletTitle,
          style: AppTypography.screenTitle.copyWith(fontSize: 28),
        ),
      ),
    );
  }
}

/// The balance on a purple card, with the shining diamond.
class _BalanceCard extends StatelessWidget {
  const _BalanceCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: AppColors.splashGradient,
        borderRadius: BorderRadius.circular(30),
        boxShadow: const [
          BoxShadow(
            color: Color(0x4D6A1F9A),
            blurRadius: 28,
            offset: Offset(0, 14),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.xl,
        AppDimensions.xl,
        AppDimensions.md,
        AppDimensions.xl,
      ),
      child: const Row(
        children: [
          Expanded(child: _BalanceDetails()),
          SizedBox(width: AppDimensions.sm),
          ShiningDiamond(size: 74),
        ],
      ),
    );
  }
}

class _BalanceDetails extends StatelessWidget {
  const _BalanceDetails();

  static const Color _soft = Color(0xFFF1DDFB);

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<DiamondBloc, DiamondState>(
      buildWhen: (a, b) =>
          a.balance != b.balance ||
          a.balanceStatus != b.balanceStatus ||
          a.balanceError != b.balanceError,
      builder: (context, state) {
        final failed = state.balanceStatus == DiamondBalanceStatus.failure;
        final hint = AppTypography.caption.copyWith(color: _soft, height: 1.4);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppStrings.yourDiamonds,
              style: AppTypography.bodyBold.copyWith(color: _soft),
            ),
            const SizedBox(height: 2),
            if (state.balanceStatus == DiamondBalanceStatus.loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Shimmer(
                  key: ValueKey('balance-shimmer'),
                  child: ShimmerBox(width: 100, height: 40, radius: 12),
                ),
              )
            else
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  failed
                      ? '—'
                      : DiamondPackageModel.groupThousands('${state.balance}'),
                  style: AppTypography.screenTitle.copyWith(
                    fontSize: 48,
                    color: AppColors.goldLight,
                    height: 1.15,
                  ),
                ),
              ),
            const SizedBox(height: 4),
            if (failed)
              GestureDetector(
                key: const ValueKey('balance-retry'),
                behavior: HitTestBehavior.opaque,
                onTap: () => context.read<DiamondBloc>().add(
                  const DiamondBalanceRequested(),
                ),
                child: Text(
                  '${state.balanceError ?? ''} ${AppStrings.tapToRetry}',
                  style: hint.copyWith(color: Colors.white),
                ),
              )
            else
              Text(AppStrings.diamondsBalanceHint, style: hint),
          ],
        );
      },
    );
  }
}
