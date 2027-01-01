import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/payments/google_play_payments.dart';
import '../../../core/payments/payment_checkout.dart';
import '../../../core/router/popup_route_observer.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/shining_diamond.dart';
import '../../../data/models/purchase_notice.dart';
import '../../../data/repositories/diamond_repository.dart';
import '../../wallet/bloc/diamond_bloc.dart';
import '../../wallet/view/diamond_packs.dart';

/// "Buy Diamonds" sheet. Packs come from `GET /api/diamonds/packages`; the
/// button buys the selected pack by its `packageId`. Shown when Home opens,
/// on insufficient-diamond calls, and after a call. Returns the updated
/// diamond balance when a purchase succeeds, or null if closed without
/// buying.
Future<int?> showDiamondPurchaseDialog(
  BuildContext context, {
  String? title,
  String? subtitle,
}) {
  return showModalBottomSheet<int>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    routeSettings: const RouteSettings(
      name: PopupRouteObserver.diamondPurchaseRouteName,
    ),
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0xB31C0838),
    constraints: const BoxConstraints(maxWidth: 520),
    builder: (_) => BlocProvider(
      create: (ctx) => DiamondBloc(
        repository: ctx.read<DiamondRepository>(),
        checkout: ctx.read<PaymentCheckout>(),
        play: ctx.read<PlayPayments?>(),
      )..add(const DiamondPackagesRequested()),
      child: _PurchaseSheet(
        title: title ?? AppStrings.buyDiamondsTitle,
        subtitle: subtitle ?? AppStrings.buyDiamondsSubtitle,
      ),
    ),
  );
}

class _PurchaseSheet extends StatelessWidget {
  const _PurchaseSheet({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  static const _top = BorderRadius.vertical(
    top: Radius.circular(AppDimensions.radiusXl),
  );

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
    return BlocListener<DiamondBloc, DiamondState>(
      listenWhen: (a, b) => b.notice != null && a.notice != b.notice,
      listener: (context, state) {
        final notice = state.notice!;
        _showNotice(context, notice);
        // A successful purchase closes the sheet with the updated balance.
        if (!notice.isError && !notice.isPending) {
          Navigator.of(context).maybePop(state.balance);
        }
      },
      child: Container(
        key: const ValueKey('call-limit-dialog'),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.92,
        ),
        decoration: const BoxDecoration(
          color: AppColors.background,
          borderRadius: _top,
        ),
        clipBehavior: Clip.antiAlias,
        // The button stays in sight; the packs scroll on a small phone.
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    _Banner(title: title, subtitle: subtitle),
                    const Padding(
                      padding: EdgeInsets.all(AppDimensions.lg),
                      child: DiamondPacks(keyPrefix: 'call-limit'),
                    ),
                  ],
                ),
              ),
            ),
            const SafeArea(
              top: false,
              minimum: EdgeInsets.only(bottom: AppDimensions.lg),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  AppDimensions.lg,
                  AppDimensions.xs,
                  AppDimensions.lg,
                  0,
                ),
                child: DiamondBuyButton(keyPrefix: 'call-limit'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Purple top of the sheet: the shining diamond, title and reason.
class _Banner extends StatelessWidget {
  const _Banner({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        gradient: AppColors.splashGradient,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppDimensions.xxl,
              AppDimensions.md,
              AppDimensions.xxl,
              AppDimensions.xl,
            ),
            child: Column(
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: AppDimensions.sm),
                ShiningDiamond(
                  size: MediaQuery.sizeOf(context).height < 700 ? 48 : 68,
                ),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.screenTitle.copyWith(
                    fontSize: 27,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: AppTypography.screenSubtitle.copyWith(
                    color: const Color(0xFFF1DDFB),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: IconButton(
              key: const ValueKey('call-limit-close'),
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              onPressed: () => Navigator.of(context).pop(),
              icon: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.close_rounded,
                  size: 20,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
