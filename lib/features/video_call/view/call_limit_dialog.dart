import '../../../core/widgets/diamond_price_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_images.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/shimmer.dart';
import '../../../data/models/diamond_package_model.dart';
import '../../../data/models/purchase_notice.dart';
import '../../../data/repositories/diamond_repository.dart';
import '../../../core/payments/payment_checkout.dart';
import '../../wallet/bloc/diamond_bloc.dart';

/// "Buy Diamonds" dialog (the Diamond Purchase Dialog). Packs come from
/// `GET /api/diamonds/packages`; Continue buys the selected pack by its
/// `packageId`. Shown when Home opens, on insufficient-diamond calls, and
/// after a call. Returns the updated diamond balance when a purchase succeeds,
/// or null if closed without buying.
Future<int?> showDiamondPurchaseDialog(BuildContext context) {
  return showDialog<int>(
    context: context,
    builder: (_) => BlocProvider(
      create: (ctx) => DiamondBloc(
        repository: ctx.read<DiamondRepository>(),
        checkout: ctx.read<PaymentCheckout>(),
      )..add(const DiamondPackagesRequested()),
      child: const _CallLimitDialog(),
    ),
  );
}

/// Price pill of the cards that are not selected.
const LinearGradient _purplePill = LinearGradient(
  colors: [AppColors.purpleBright, AppColors.purpleMid],
);

class _CallLimitDialog extends StatelessWidget {
  const _CallLimitDialog();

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
    final maxHeight = MediaQuery.sizeOf(context).height * 0.86;
    return BlocListener<DiamondBloc, DiamondState>(
      listenWhen: (a, b) => b.notice != null && a.notice != b.notice,
      listener: (context, state) {
        final notice = state.notice!;
        _showNotice(context, notice);
        // A successful purchase closes the dialog with the updated balance.
        if (!notice.isError) Navigator.of(context).maybePop(state.balance);
      },
      child: Dialog(
        key: const ValueKey('call-limit-dialog'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(
          horizontal: AppDimensions.lg,
          vertical: AppDimensions.lg,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 400, maxHeight: maxHeight),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [AppColors.surface, AppColors.pinkTint],
              ),
              border: Border.all(color: AppColors.surface, width: 2),
              boxShadow: [
                BoxShadow(
                  color: AppColors.purpleDeep.withValues(alpha: 0.25),
                  blurRadius: 30,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Stack(
              children: [
                SingleChildScrollView(
                  padding: const EdgeInsets.all(AppDimensions.lg),
                  child: BlocBuilder<DiamondBloc, DiamondState>(
                    buildWhen: (a, b) =>
                        a.packs != b.packs ||
                        a.packsStatus != b.packsStatus ||
                        a.packsError != b.packsError ||
                        a.selectedId != b.selectedId ||
                        a.purchasingId != b.purchasingId,
                    builder: (context, state) => Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const _Header(),
                        const SizedBox(height: AppDimensions.xl),
                        _Packs(state: state),
                        const SizedBox(height: AppDimensions.xl),
                        _ContinueButton(
                          isLoading: state.isPurchasing,
                          onPressed:
                              state.selectedPack == null || state.isPurchasing
                              ? null
                              : () => context.read<DiamondBloc>().add(
                                  const DiamondPurchaseRequested(),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  top: AppDimensions.md,
                  right: AppDimensions.md,
                  child: Material(
                    color: AppColors.surface,
                    shape: const CircleBorder(),
                    elevation: 2,
                    shadowColor: AppColors.purpleMid.withValues(alpha: 0.3),
                    child: InkWell(
                      key: const ValueKey('call-limit-close'),
                      customBorder: const CircleBorder(),
                      onTap: () => Navigator.of(context).pop(),
                      child: const SizedBox(
                        width: 36,
                        height: 36,
                        child: Icon(
                          Icons.close_rounded,
                          size: 22,
                          color: AppColors.heading,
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
  }
}

/// Diamond artwork, title and subtitle.
class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const _Diamond(size: 64),
        const SizedBox(height: AppDimensions.md),
        Text(
          AppStrings.buyDiamondsTitle,
          textAlign: TextAlign.center,
          style: AppTypography.sectionTitle.copyWith(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            color: AppColors.heading,
          ),
        ),
        const SizedBox(height: AppDimensions.sm),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimensions.lg),
          child: Text(
            AppStrings.buyDiamondsSubtitle,
            textAlign: TextAlign.center,
            style: AppTypography.body.copyWith(
              color: AppColors.textSecondary,
              fontSize: 13,
              height: 1.35,
            ),
          ),
        ),
      ],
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
      cacheWidth: (size * dpr).round(),
    );
  }
}

/// 3-column grid of packs, with loading / error / empty states.
class _Packs extends StatelessWidget {
  const _Packs({required this.state});

  final DiamondState state;

  static const double _cardHeight = 128;

  static const _delegate = SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: 3,
    mainAxisSpacing: 14,
    crossAxisSpacing: 10,
    mainAxisExtent: _cardHeight,
  );

  @override
  Widget build(BuildContext context) {
    if (state.packsStatus == DiamondPacksStatus.loading) {
      return Shimmer(
        child: GridView.builder(
          key: const ValueKey('call-limit-shimmer'),
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.only(top: 10),
          gridDelegate: _delegate,
          itemCount: 6,
          itemBuilder: (_, _) => const ShimmerBox(radius: 18),
        ),
      );
    }
    if (state.packsStatus == DiamondPacksStatus.failure ||
        state.packs.isEmpty) {
      final failed = state.packsStatus == DiamondPacksStatus.failure;
      return Padding(
        key: const ValueKey('call-limit-message'),
        padding: const EdgeInsets.symmetric(vertical: AppDimensions.lg),
        child: Column(
          children: [
            failed
                ? const Icon(
                    Icons.cloud_off_rounded,
                    size: 40,
                    color: AppColors.pinkSoft,
                  )
                : const _Diamond(size: 40),
            const SizedBox(height: AppDimensions.sm),
            Text(
              failed ? (state.packsError ?? '') : AppStrings.noDiamondPacks,
              textAlign: TextAlign.center,
              style: AppTypography.body.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            TextButton(
              key: const ValueKey('call-limit-retry'),
              onPressed: () => context.read<DiamondBloc>().add(
                const DiamondPackagesRequested(),
              ),
              child: Text(
                AppStrings.retry,
                style: AppTypography.bodyBold.copyWith(
                  color: AppColors.pinkDeep,
                ),
              ),
            ),
          ],
        ),
      );
    }
    return GridView.builder(
      key: const ValueKey('call-limit-packs'),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      // Room for the badges that sit on the top edge of a card.
      padding: const EdgeInsets.only(top: 10),
      gridDelegate: _delegate,
      itemCount: state.packs.length,
      itemBuilder: (_, i) {
        final pack = state.packs[i];
        return _PackCard(
          key: ValueKey('call-limit-pack-${pack.id}'),
          pack: pack,
          selected: pack.id == state.selectedId,
          onTap: state.isPurchasing
              ? null
              : () => context.read<DiamondBloc>().add(
                  DiamondPackSelected(pack.id),
                ),
        );
      },
    );
  }
}

class _PackCard extends StatelessWidget {
  const _PackCard({
    super.key,
    required this.pack,
    required this.selected,
    required this.onTap,
  });

  final DiamondPackageModel pack;
  final bool selected;
  final VoidCallback? onTap;

  /// "60% Off" when the API sends a discount, else "Best value" for the
  /// best-value pack, else no badge.
  String? get _badge {
    final discount = pack.discountPercent;
    if (discount != null && discount > 0) {
      return '$discount${AppStrings.buyDiamondsOffSuffix}';
    }
    return pack.bestValue ? AppStrings.buyDiamondsBestValue : null;
  }

  @override
  Widget build(BuildContext context) {
    final badge = _badge;
    final original = pack.originalPriceLabel;
    final small = AppTypography.captionSmall.copyWith(
      color: AppColors.textSecondary,
    );
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
              decoration: BoxDecoration(
                color: selected
                    ? AppColors.pinkTint
                    : AppColors.surface.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: selected ? AppColors.pinkDeep : AppColors.surface,
                  width: selected ? 1.6 : 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.purpleMid.withValues(alpha: 0.08),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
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
                        const _Diamond(size: 26),
                        const SizedBox(width: 4),
                        Text(
                          DiamondPackageModel.groupThousands(
                            '${pack.diamonds}',
                          ),
                          style: AppTypography.sectionTitle.copyWith(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: AppColors.heading,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 2),
                  // Struck-through old price when the API sends one,
                  // otherwise the pack's name.
                  // Text(
                  //   original ?? pack.label,
                  //   maxLines: 1,
                  //   overflow: TextOverflow.ellipsis,
                  //   style: original == null
                  //       ? small
                  //       : small.copyWith(
                  //           decoration: TextDecoration.lineThrough,
                  //           decorationColor: AppColors.textSecondary,
                  //         ),
                  // ),
                  // Same, with the Diamond icon instead of the ₹ symbol.
                  DiamondPriceText(
                    original ?? pack.label,
                    iconSize: 11,
                    style: original == null
                        ? small
                        : small.copyWith(
                            decoration: TextDecoration.lineThrough,
                            decorationColor: AppColors.textSecondary,
                          ),
                  ),
                  const Spacer(),
                  Container(
                    height: 32,
                    width: double.infinity,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: selected
                          ? AppColors.buttonGradient
                          : _purplePill,
                      borderRadius: BorderRadius.circular(
                        AppDimensions.radiusPill,
                      ),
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
                          color: Colors.white,
                          fontSize: pack.priceLabel == 'Free' ? 11 : 15,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (badge != null)
            Positioned(
              top: -10,
              left: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                decoration: const BoxDecoration(
                  gradient: AppColors.buttonGradient,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(18),
                    topRight: Radius.circular(12),
                    bottomRight: Radius.circular(12),
                  ),
                ),
                child: Text(
                  badge,
                  style: AppTypography.bodyBold.copyWith(
                    color: Colors.white,
                    fontSize: 11,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Full-width "Continue →" pill (theme gradient) that buys the selection.
class _ContinueButton extends StatelessWidget {
  const _ContinueButton({required this.isLoading, required this.onPressed});

  final bool isLoading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null || isLoading;
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: AppColors.buttonGradient,
          borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
          boxShadow: [
            BoxShadow(
              color: AppColors.pinkDeep.withValues(alpha: 0.3),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: const ValueKey('call-limit-continue'),
            borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
            onTap: onPressed,
            child: SizedBox(
              height: 52,
              width: double.infinity,
              child: Center(
                child: isLoading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            AppStrings.buyDiamondsContinue,
                            style: AppTypography.bodyBold.copyWith(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.arrow_forward_rounded,
                            color: Colors.white,
                            size: 20,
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
