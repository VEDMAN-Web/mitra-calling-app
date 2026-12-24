import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_images.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/shimmer.dart';
import '../../../data/models/diamond_package_model.dart';
import '../bloc/diamond_bloc.dart';

/// The diamond packs to choose from: the same on the Balance screen and in
/// the purchase sheet, with [DiamondBuyButton] under them. Needs a
/// [DiamondBloc].
class DiamondPacks extends StatelessWidget {
  const DiamondPacks({super.key, required this.keyPrefix});

  /// Both places can be on screen at once; keeps their keys apart.
  final String keyPrefix;

  static const int _placeholders = 6;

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
        final bloc = context.read<DiamondBloc>();
        if (state.packsStatus == DiamondPacksStatus.loading) {
          return Shimmer(
            child: _grid(context, 'shimmer', [
              for (var i = 0; i < _placeholders; i++)
                const ShimmerBox(radius: AppDimensions.radiusMd),
            ]),
          );
        }
        final failed = state.packsStatus == DiamondPacksStatus.failure;
        if (failed || state.packs.isEmpty) {
          return _Message(
            keyPrefix: keyPrefix,
            failed: failed,
            text: failed ? state.packsError ?? '' : AppStrings.noDiamondPacks,
            onRetry: () => bloc.add(const DiamondPackagesRequested()),
          );
        }
        return _grid(context, 'packs', [
          for (final (i, pack) in state.packs.indexed)
            _PackCard(
              key: ValueKey('$keyPrefix-pack-${pack.id}'),
              priceKey: ValueKey('$keyPrefix-price-${pack.id}'),
              pack: pack,
              // Bigger packs show a bigger diamond.
              weight: state.packs.length < 2 ? 1 : i / (state.packs.length - 1),
              selected: pack.id == state.selectedId,
              onTap: state.isPurchasing
                  ? null
                  : () => bloc.add(DiamondPackSelected(pack.id)),
            ),
        ]);
      },
    );
  }

  Widget _grid(BuildContext context, String name, List<Widget> children) {
    return GridView(
      key: ValueKey('$keyPrefix-$name'),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      // Room for the badges on the top edge of the first row.
      padding: const EdgeInsets.only(top: 12),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: AppDimensions.lg,
        crossAxisSpacing: 10,
        // Grows with the phone's text size.
        mainAxisExtent: 98 + MediaQuery.textScalerOf(context).scale(48),
      ),
      children: children,
    );
  }
}

/// Buys the chosen pack and says what it costs.
class DiamondBuyButton extends StatelessWidget {
  const DiamondBuyButton({super.key, required this.keyPrefix});

  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<DiamondBloc, DiamondState>(
      buildWhen: (a, b) =>
          a.packs != b.packs ||
          a.selectedId != b.selectedId ||
          a.purchasingId != b.purchasingId,
      builder: (context, state) {
        final chosen = state.selectedPack;
        // Nothing to buy yet.
        if (chosen == null) return const SizedBox.shrink();
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PrimaryButton(
              key: ValueKey('$keyPrefix-continue'),
              label: AppStrings.getDiamondsFor(
                DiamondPackageModel.groupThousands('${chosen.diamonds}'),
                chosen.priceLabel,
              ),
              height: 56,
              isLoading: state.isPurchasing,
              onPressed: () => context.read<DiamondBloc>().add(
                const DiamondPurchaseRequested(),
              ),
            ),
            const SizedBox(height: AppDimensions.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.verified_user_rounded,
                  size: 15,
                  color: AppColors.onlineText,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    AppStrings.securePayment,
                    style: AppTypography.caption,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _PackCard extends StatelessWidget {
  const _PackCard({
    super.key,
    required this.priceKey,
    required this.pack,
    required this.weight,
    required this.selected,
    required this.onTap,
  });

  final Key priceKey;
  final DiamondPackageModel pack;
  final double weight;
  final bool selected;
  final VoidCallback? onTap;

  static const Duration _change = Duration(milliseconds: 200);

  /// "60% Off" when the server sends a discount, else "Best value" on the
  /// best-value pack.
  String? get _badge {
    final discount = pack.discountPercent;
    if (discount != null) return AppStrings.percentOff(discount);
    return pack.bestValue ? AppStrings.buyDiamondsBestValue : null;
  }

  @override
  Widget build(BuildContext context) {
    final badge = _badge;
    final original = pack.originalPriceLabel;
    final diamond = 30 + 12 * weight;
    return PressableScale(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          Positioned.fill(
            child: AnimatedContainer(
              duration: _change,
              padding: const EdgeInsets.fromLTRB(6, 12, 6, 6),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: selected
                      ? const [Color(0xFFFFF3FA), Color(0xFFFFDCEE)]
                      : const [Colors.white, Color(0xFFFCF7FF)],
                ),
                borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                border: Border.all(
                  color: selected ? AppColors.pinkDeep : AppColors.border,
                  width: 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: (selected ? AppColors.pinkDeep : AppColors.navy)
                        .withValues(alpha: selected ? 0.24 : 0.07),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                children: [
                  SizedBox(
                    height: 42,
                    child: Center(
                      child: Image.asset(
                        AppImages.diamondIcon,
                        width: diamond,
                        height: diamond,
                        cacheWidth:
                            (diamond * MediaQuery.devicePixelRatioOf(context))
                                .round(),
                      ),
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      DiamondPackageModel.groupThousands('${pack.diamonds}'),
                      style: AppTypography.sectionTitle.copyWith(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppColors.heading,
                        height: 1.15,
                      ),
                    ),
                  ),
                  // The price before the discount, else the pack's name.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      original ?? pack.label,
                      style: AppTypography.captionSmall.copyWith(
                        height: 1.2,
                        decoration: original == null
                            ? null
                            : TextDecoration.lineThrough,
                        decorationColor: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  const Spacer(),
                  AnimatedContainer(
                    key: priceKey,
                    duration: _change,
                    height: 32,
                    width: double.infinity,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.packBestValue
                          : AppColors.sayHelloBg,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        pack.priceLabel,
                        style: AppTypography.bodyBold.copyWith(
                          color: selected
                              ? Colors.white
                              : AppColors.sayHelloText,
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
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
              top: -11,
              left: 4,
              right: 4,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    gradient: AppColors.goldGradient,
                    borderRadius: BorderRadius.circular(
                      AppDimensions.radiusPill,
                    ),
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      badge,
                      style: AppTypography.bodyBold.copyWith(
                        color: AppColors.onGold,
                        fontSize: 11.5,
                        height: 1.15,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// No packs: why, and a button that asks again.
class _Message extends StatelessWidget {
  const _Message({
    required this.keyPrefix,
    required this.failed,
    required this.text,
    required this.onRetry,
  });

  final String keyPrefix;
  final bool failed;
  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: ValueKey('$keyPrefix-message'),
      padding: const EdgeInsets.symmetric(vertical: AppDimensions.xl),
      child: Center(
        child: Column(
          children: [
            Icon(
              failed ? Icons.cloud_off_rounded : Icons.inventory_2_outlined,
              size: 44,
              color: AppColors.pinkSoft,
            ),
            const SizedBox(height: AppDimensions.md),
            Text(
              text,
              textAlign: TextAlign.center,
              style: AppTypography.body.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppDimensions.lg),
            SizedBox(
              width: 160,
              child: PrimaryButton(
                key: ValueKey('$keyPrefix-retry'),
                label: AppStrings.retry,
                height: 48,
                onPressed: onRetry,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
