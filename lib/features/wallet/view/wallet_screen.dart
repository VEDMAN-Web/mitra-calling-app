import '../../../core/widgets/diamond_price_text.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_images.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/fade_slide_in.dart';
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/shimmer.dart';
import '../../../data/models/diamond_package_model.dart';
import '../../../data/models/purchase_notice.dart';
import '../bloc/diamond_bloc.dart';
import '../bloc/wallet_bloc.dart';

/// The "Coins" tab: diamond balance, diamond packs and purchase, all from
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
        topLight: const Color(0xFFFFE39A),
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
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: AppColors.title,
                        ),
                      ),
                      const SizedBox(height: AppDimensions.md),
                      const _PackGrid(),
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

/// The app's diamond artwork (`diamond_icon.png`) in a [size] square.
class _Diamond extends StatelessWidget {
  const _Diamond({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return Image.asset(
      AppImages.diamondIcon,
      width: size,
      height: size,
      fit: BoxFit.contain,
      // Decode at the drawn size, not the file's size.
      cacheWidth: (size * dpr).round(),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: SizedBox(
        height: AppDimensions.headerHeight,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimensions.lg),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  AppStrings.myWalletTitle,
                  style: AppTypography.sectionTitle.copyWith(
                    color: AppColors.heading,
                    fontSize: 25,
                    letterSpacing: -0.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              BlocBuilder<DiamondBloc, DiamondState>(
                buildWhen: (a, b) =>
                    a.balance != b.balance ||
                    a.balanceStatus != b.balanceStatus,
                builder: (context, state) => Container(
                  key: const ValueKey('wallet-balance-chip'),
                  height: 42,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppDimensions.md,
                  ),
                  decoration: Glass.card(radius: AppDimensions.radiusPill),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const _Diamond(size: 19),
                      const SizedBox(width: 6),
                      Text(
                        state.balanceStatus == DiamondBalanceStatus.success
                            ? DiamondPackageModel.groupThousands(
                                '${state.balance}',
                              )
                            : '—',
                        style: AppTypography.bodyBold.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.add_rounded,
                        color: AppColors.pinkDeep,
                        size: 18,
                      ),
                    ],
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

class _BalanceCard extends StatelessWidget {
  const _BalanceCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: AppColors.walletCardGradient,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Colors.white.withValues(alpha: 0.7)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x52B7791F),
            blurRadius: 30,
            offset: Offset(0, 14),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Glow behind the big diamond.
          Positioned(
            right: -20,
            top: -10,
            bottom: -10,
            child: Container(
              width: 160,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    Colors.white.withValues(alpha: 0.65),
                    Colors.white.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppDimensions.xxl,
              AppDimensions.xxl,
              AppDimensions.lg,
              AppDimensions.xxl,
            ),
            child: Row(
              children: [
                const Expanded(child: _BalanceDetails()),
                const SizedBox(width: AppDimensions.sm),
                SizedBox(
                  width: 88,
                  height: 88,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      const Center(child: _Diamond(size: 80)),
                      Positioned(
                        left: 2,
                        bottom: 12,
                        child: Icon(
                          Icons.auto_awesome,
                          size: 14,
                          color: AppColors.goldLight.withValues(alpha: 0.95),
                        ),
                      ),
                      const Positioned(
                        right: 0,
                        top: 4,
                        child: Icon(
                          Icons.auto_awesome,
                          size: 12,
                          color: AppColors.goldLight,
                        ),
                      ),
                      const Positioned(
                        right: 4,
                        bottom: 4,
                        child: Icon(
                          Icons.auto_awesome,
                          size: 16,
                          color: AppColors.goldLight,
                        ),
                      ),
                    ],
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

class _BalanceDetails extends StatelessWidget {
  const _BalanceDetails();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<DiamondBloc, DiamondState>(
      buildWhen: (a, b) =>
          a.balance != b.balance ||
          a.balanceStatus != b.balanceStatus ||
          a.balanceError != b.balanceError,
      builder: (context, state) {
        final failed = state.balanceStatus == DiamondBalanceStatus.failure;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppStrings.yourDiamonds,
              style: AppTypography.body.copyWith(
                color: AppColors.onGold,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: AppDimensions.sm),
            Row(
              children: [
                const _Diamond(size: 34),
                const SizedBox(width: AppDimensions.sm),
                Flexible(
                  child: state.balanceStatus == DiamondBalanceStatus.loading
                      ? const Shimmer(
                          key: ValueKey('balance-shimmer'),
                          child: ShimmerBox(width: 90, height: 36, radius: 10),
                        )
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            failed
                                ? '—'
                                : DiamondPackageModel.groupThousands(
                                    '${state.balance}',
                                  ),
                            style: const TextStyle(
                              fontSize: 38,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -1,
                              color: AppColors.onGold,
                              height: 1.1,
                            ),
                          ),
                        ),
                ),
              ],
            ),
            const SizedBox(height: AppDimensions.sm),
            if (failed)
              GestureDetector(
                key: const ValueKey('balance-retry'),
                behavior: HitTestBehavior.opaque,
                onTap: () => context.read<DiamondBloc>().add(
                  const DiamondBalanceRequested(),
                ),
                child: Text(
                  '${state.balanceError ?? ''} ${AppStrings.tapToRetry}',
                  style: AppTypography.captionSmall.copyWith(
                    color: AppColors.onGold,
                    fontSize: 12,
                  ),
                ),
              )
            else
              Text(
                AppStrings.diamondsBalanceHint,
                style: AppTypography.captionSmall.copyWith(
                  color: AppColors.onGold,
                  fontSize: 12,
                  height: 1.3,
                ),
              ),
          ],
        );
      },
    );
  }
}

const double _cardHeight = 128;

class _PackGrid extends StatelessWidget {
  const _PackGrid();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<DiamondBloc, DiamondState>(
      buildWhen: (a, b) =>
          a.packs != b.packs ||
          a.packsStatus != b.packsStatus ||
          a.packsError != b.packsError ||
          a.selectedId != b.selectedId ||
          a.purchasingId != b.purchasingId,
      builder: (context, state) {
        void retry() =>
            context.read<DiamondBloc>().add(const DiamondPackagesRequested());

        if (state.packsStatus == DiamondPacksStatus.loading) {
          return Shimmer(
            child: _gridOf(context, [
              for (var i = 0; i < 6; i++)
                const ShimmerBox(radius: AppDimensions.radiusMd),
            ], key: const ValueKey('packs-shimmer')),
          );
        }
        if (state.packsStatus == DiamondPacksStatus.failure) {
          return _PacksMessage(
            icon: const Icon(
              Icons.cloud_off_rounded,
              size: 44,
              color: AppColors.pinkSoft,
            ),
            title: state.packsError ?? '',
            onRetry: retry,
          );
        }
        if (state.packs.isEmpty) {
          return _PacksMessage(
            icon: const _Diamond(size: 44),
            title: AppStrings.noDiamondPacks,
            hint: AppStrings.noPacksHint,
            onRetry: retry,
          );
        }
        return Column(
          children: [
            _gridOf(context, [
              for (final (i, pack) in state.packs.indexed)
                FadeSlideIn(
                  delay: Duration(milliseconds: 100 + i * 60),
                  child: _PackCard(
                    key: ValueKey('diamond-pack-${pack.id}'),
                    pack: pack,
                    selected: pack.id == state.selectedId,
                    enabled: !state.isPurchasing,
                  ),
                ),
            ]),
            const SizedBox(height: AppDimensions.xxl),
            PrimaryButton(
              key: const ValueKey('diamond-continue'),
              label: AppStrings.buyDiamondsContinue,
              trailingIcon: Icons.arrow_forward_rounded,
              height: 56,
              isLoading: state.isPurchasing,
              onPressed: state.selectedPack == null
                  ? null
                  : () => context.read<DiamondBloc>().add(
                      const DiamondPurchaseRequested(),
                    ),
            ),
          ],
        );
      },
    );
  }

  static Widget _gridOf(
    BuildContext context,
    List<Widget> children, {
    Key? key,
  }) {
    return GridView(
      key: key,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      // Room for the discount badge that sticks out above the first row.
      padding: const EdgeInsets.only(top: 10),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: AppDimensions.lg,
        crossAxisSpacing: AppDimensions.md,
        // Grows with the phone's text size.
        mainAxisExtent:
            _cardHeight - 50 + MediaQuery.textScalerOf(context).scale(50),
      ),
      children: children,
    );
  }
}

class _PackCard extends StatelessWidget {
  const _PackCard({
    super.key,
    required this.pack,
    required this.selected,
    required this.enabled,
  });

  final DiamondPackageModel pack;
  final bool selected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final discount = pack.discountPercent;
    final original = pack.originalPriceLabel;
    return PressableScale(
      onTap: enabled
          ? () => context.read<DiamondBloc>().add(DiamondPackSelected(pack.id))
          : null,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.fromLTRB(
                AppDimensions.md,
                AppDimensions.md,
                AppDimensions.md,
                AppDimensions.md,
              ),
              decoration: BoxDecoration(
                color: selected ? const Color(0xFFFFF0F8) : AppColors.surface,
                borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                border: Border.all(
                  color: selected ? AppColors.packBestValue : Colors.white,
                  width: 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: (selected ? AppColors.pinkDeep : AppColors.navy)
                        .withValues(alpha: selected ? 0.22 : 0.08),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const _Diamond(size: 24),
                        const SizedBox(width: 6),
                        Text(
                          DiamondPackageModel.groupThousands(
                            '${pack.diamonds}',
                          ),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                            color: AppColors.heading,
                            height: 1.1,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    pack.label.isNotEmpty
                        ? pack.label
                        : AppStrings.buyDiamondsUnit,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.captionSmall,
                  ),
                  if (original != null)
                    // Old price: Diamond icon instead of the ₹ symbol.
                    // Text(
                    //   original,
                    //   style: AppTypography.captionSmall.copyWith(
                    //     decoration: TextDecoration.lineThrough,
                    //     decorationColor: AppColors.textSecondary,
                    //     fontSize: 11,
                    //   ),
                    // ),
                    DiamondPriceText(
                      original,
                      iconSize: 11,
                      style: AppTypography.captionSmall.copyWith(
                        decoration: TextDecoration.lineThrough,
                        decorationColor: AppColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  const Spacer(),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    key: ValueKey('diamond-price-${pack.id}'),
                    height: 34,
                    width: double.infinity,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected
                          ? const Color(0xFFD3126F)
                          : AppColors.sayHelloBg,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      // Price: Diamond icon instead of the ₹ symbol.
                      // child: Text(
                      //   pack.priceLabel == 'Free'
                      //       ? AppStrings.getFree
                      //       : pack.priceLabel,
                      //   style: AppTypography.bodyBold.copyWith(
                      //     color: Colors.white,
                      //     fontSize: pack.priceLabel == 'Free' ? 11 : 15,
                      //   ),
                      // ),
                      child: DiamondPriceText(
                        pack.priceLabel == 'Free'
                            ? AppStrings.getFree
                            : pack.priceLabel,
                        iconSize: 16,
                        style: AppTypography.bodyBold.copyWith(
                          color: selected
                              ? Colors.white
                              : AppColors.sayHelloText,
                          fontWeight: FontWeight.w800,
                          fontSize: pack.priceLabel == 'Free' ? 11 : 15,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (discount != null)
            Positioned(
              top: -10,
              left: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimensions.md,
                  vertical: 3,
                ),
                decoration: const BoxDecoration(
                  gradient: AppColors.buttonGradient,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(12),
                    topRight: Radius.circular(12),
                    bottomRight: Radius.circular(12),
                    bottomLeft: Radius.circular(4),
                  ),
                ),
                child: Text(
                  AppStrings.percentOff(discount),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PacksMessage extends StatelessWidget {
  const _PacksMessage({
    required this.icon,
    required this.title,
    required this.onRetry,
    this.hint,
  });

  final Widget icon;
  final String title;
  final String? hint;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppDimensions.xl),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          icon,
          const SizedBox(height: AppDimensions.md),
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTypography.bodyBold.copyWith(color: AppColors.packButton),
          ),
          if (hint != null) ...[
            const SizedBox(height: 4),
            Text(hint!, style: AppTypography.caption),
          ],
          const SizedBox(height: AppDimensions.lg),
          SizedBox(
            width: 160,
            child: PrimaryButton(label: AppStrings.retry, onPressed: onRetry),
          ),
        ],
      ),
    );
  }
}
