import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_images.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../home/bloc/home_bloc.dart';
import 'call_limit_dialog.dart';

part 'host_busy_dialog.dart';

/// "Your Diamonds Ran Out!" dialog, shown when Accept is tapped after the
/// free video call was used. "Buy Diamonds & Continue" closes it and opens
/// the existing Diamond Purchase Dialog; "Watch Ad to Continue" closes it
/// and calls [onWatchAd] (no ad is shown yet); "Talk Tomorrow" and × close
/// it. [onDismissed] runs when it closes any way other than the ad.
///
/// [hasEnoughDiamonds] switches it to the `check-eligibility` API's answer
/// (on accepting an incoming call, or a call that ended / was disconnected
/// and may continue): `true` shows "Spend Diamonds & Continue" (calls
/// [onSpendDiamonds]) instead of "Buy Diamonds & Continue"; `false` keeps
/// "Buy Diamonds & Continue" but with this scenario's title. Left null
/// (every other caller), the dialog is unchanged.
Future<void> showDiamondsRanOutDialog(
  BuildContext context, {
  VoidCallback? onWatchAd,
  VoidCallback? onDismissed,
  bool? hasEnoughDiamonds,
  VoidCallback? onSpendDiamonds,
}) async {
  final choice = await showDialog<_Choice>(
    context: context,
    builder: (_) => _DiamondsRanOutDialog(hasEnoughDiamonds: hasEnoughDiamonds),
  );
  if (choice == _Choice.watchAd) {
    onWatchAd?.call();
    return;
  }
  if (choice == _Choice.spend) {
    onSpendDiamonds?.call();
    return;
  }
  onDismissed?.call();
  // One dialog at a time: this one is closed before the purchase opens.
  if (choice == _Choice.buy && context.mounted) {
    await showDiamondPurchaseDialog(context);
  }
}

enum _Choice { buy, spend, watchAd, close }

class _DiamondsRanOutDialog extends StatelessWidget {
  const _DiamondsRanOutDialog({this.hasEnoughDiamonds});

  /// Null: the original "Diamonds Ran Out" copy. Non-null: the
  /// `check-eligibility` scenario's copy, true/false picking "Spend" or
  /// "Buy" Diamonds.
  final bool? hasEnoughDiamonds;

  @override
  Widget build(BuildContext context) {
    final eligibility = hasEnoughDiamonds;
    final inEligibilityFlow = eligibility != null;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.86;
    return Dialog(
      key: const ValueKey('diamonds-ran-out-dialog'),
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.xxl,
        vertical: AppDimensions.lg,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 400, maxHeight: maxHeight),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppDimensions.radiusXl),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.pinkTint,
                AppColors.surface,
                AppColors.pinkTint,
              ],
              stops: [0, 0.55, 1],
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
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.lg,
                  AppDimensions.xxl,
                  AppDimensions.lg,
                  AppDimensions.xl,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const _Diamond(size: 76),
                    const SizedBox(height: AppDimensions.md),
                    Text(
                      inEligibilityFlow
                          ? AppStrings.eligibilityTitle
                          : AppStrings.diamondsRanOutTitle,
                      textAlign: TextAlign.center,
                      style: AppTypography.sectionTitle.copyWith(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: AppColors.title,
                      ),
                    ),
                    const SizedBox(height: AppDimensions.sm),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppDimensions.lg,
                      ),
                      child: Text(
                        inEligibilityFlow
                            ? AppStrings.eligibilitySubtitle
                            : AppStrings.diamondsRanOutSubtitle,
                        textAlign: TextAlign.center,
                        style: AppTypography.body.copyWith(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                          height: 1.4,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppDimensions.xl),
                    _BuyOption(
                      hasEnoughDiamonds: eligibility,
                      onTap: () => Navigator.of(
                        context,
                      ).pop(eligibility == true ? _Choice.spend : _Choice.buy),
                    ),
                    const SizedBox(height: AppDimensions.md),
                    _AdOption(
                      useEligibilityCopy: inEligibilityFlow,
                      onTap: () => Navigator.of(context).pop(_Choice.watchAd),
                    ),
                    const SizedBox(height: AppDimensions.xl),
                    _LaterLink(
                      onTap: () => Navigator.of(context).pop(_Choice.close),
                    ),
                  ],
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
                    key: const ValueKey('diamonds-ran-out-close'),
                    customBorder: const CircleBorder(),
                    onTap: () => Navigator.of(context).pop(_Choice.close),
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

/// Shared layout of the two option cards: round icon, title + hint, and a
/// trailing widget.
class _OptionContent extends StatelessWidget {
  const _OptionContent({
    required this.leading,
    required this.title,
    required this.hint,
    required this.trailing,
    required this.onDark,
  });

  final Widget leading;
  final String title;
  final String hint;
  final Widget trailing;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.md,
        vertical: AppDimensions.md + 2,
      ),
      child: Row(
        children: [
          leading,
          const SizedBox(width: AppDimensions.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyBold.copyWith(
                    fontSize: 16,
                    color: onDark ? Colors.white : AppColors.heading,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  hint,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.captionSmall.copyWith(
                    fontSize: 12,
                    color: onDark
                        ? Colors.white.withValues(alpha: 0.88)
                        : AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppDimensions.sm),
          trailing,
        ],
      ),
    );
  }
}

/// Purple card: closes this dialog and opens the Diamond Purchase Dialog.
class _BuyOption extends StatelessWidget {
  const _BuyOption({required this.onTap, this.hasEnoughDiamonds});

  final VoidCallback onTap;

  /// Null: "Buy Diamonds & Continue" (the original copy). True: "Spend
  /// Diamonds & Continue". False: "Buy Diamonds & Continue" again, same
  /// text as null (not enough diamonds for the `check-eligibility` flow).
  final bool? hasEnoughDiamonds;

  @override
  Widget build(BuildContext context) {
    final spend = hasEnoughDiamonds == true;
    final radius = BorderRadius.circular(AppDimensions.radiusMd);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [AppColors.purpleMid, AppColors.purpleBright],
        ),
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: AppColors.purpleMid.withValues(alpha: 0.35),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey(
            spend ? 'diamonds-ran-out-spend' : 'diamonds-ran-out-buy',
          ),
          borderRadius: radius,
          onTap: onTap,
          child: _OptionContent(
            onDark: true,
            title: spend
                ? AppStrings.eligibilitySpend
                : AppStrings.diamondsRanOutBuy,
            hint: spend
                ? AppStrings.eligibilitySpendHint
                : AppStrings.diamondsRanOutBuyHint,
            leading: Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.22),
                shape: BoxShape.circle,
              ),
              child: const _Diamond(size: 26),
            ),
            trailing: const Icon(
              Icons.arrow_forward_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
        ),
      ),
    );
  }
}

/// White card for the rewarded ad. No ad is shown yet: [onTap] continues
/// straight to the call.
class _AdOption extends StatelessWidget {
  const _AdOption({required this.onTap, this.useEligibilityCopy = false});

  final VoidCallback onTap;

  /// The `check-eligibility` flow's copy ("Watch Reward Ad") instead of
  /// the original "Watch Ad to Continue".
  final bool useEligibilityCopy;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppDimensions.radiusMd);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: radius,
        border: Border.all(color: AppColors.pinkLight.withValues(alpha: 0.6)),
        boxShadow: [
          BoxShadow(
            color: AppColors.purpleMid.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const ValueKey('diamonds-ran-out-ad'),
          borderRadius: radius,
          onTap: onTap,
          child: _OptionContent(
            onDark: false,
            title: useEligibilityCopy
                ? AppStrings.eligibilityAd
                : AppStrings.diamondsRanOutAd,
            hint: useEligibilityCopy
                ? AppStrings.eligibilityAdHint
                : AppStrings.diamondsRanOutAdHint,
            leading: Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: AppColors.sayHelloBg,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                size: 26,
                color: AppColors.purpleMid,
              ),
            ),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.sayHelloBg,
                borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
              ),
              child: Text(
                AppStrings.diamondsRanOutFree,
                style: AppTypography.captionSmall.copyWith(
                  color: AppColors.sayHelloText,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Talk Tomorrow" link that closes the dialog.
class _LaterLink extends StatelessWidget {
  const _LaterLink({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: const ValueKey('diamonds-ran-out-later'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppDimensions.lg,
          vertical: AppDimensions.xs,
        ),
        child: Column(
          children: [
            Text(
              AppStrings.diamondsRanOutLater,
              style: AppTypography.bodyBold.copyWith(
                fontSize: 15,
                color: AppColors.heading,
                decoration: TextDecoration.underline,
                decorationColor: AppColors.heading,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              AppStrings.diamondsRanOutLaterHint,
              textAlign: TextAlign.center,
              style: AppTypography.captionSmall.copyWith(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
