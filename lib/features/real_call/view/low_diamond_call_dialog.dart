import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_images.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../video_call/view/call_limit_dialog.dart';

/// Outcome of the in-call low-diamond warning popup (`<= 20` diamonds left).
enum LowDiamondDialogOutcome { continued, dismissed, ended }

/// Displays a UI-theme-matched popup during an active real 2-way video call
/// when remaining diamonds drop to `<= 20`.
///
/// - **Close (`×`)**: closes the dialog, keeps the current minute running, and
///   returns [LowDiamondDialogOutcome.dismissed] so the caller can emit
///   `call:decline_continue`.
/// - **Continue Call**: closes the dialog and keeps the call running.
/// - **Recharge Diamonds**: opens [showDiamondPurchaseDialog] (or
///   [openPurchaseDialog]) over the active call; if diamonds are purchased,
///   notifies [onDiamondBalanceUpdated] and keeps the call running.
/// - **End Call**: ends the call immediately.
Future<LowDiamondDialogOutcome> showLowDiamondCallDialog(
  BuildContext context, {
  required int diamondBalance,
  int requiredDiamonds = 20,
  ValueListenable<bool>? cancelSignal,
  ValueChanged<int>? onDiamondBalanceUpdated,
  Future<int?> Function(BuildContext context)? openPurchaseDialog,
}) async {
  final outcome = await showDialog<LowDiamondDialogOutcome>(
    context: context,
    barrierDismissible: false,
    barrierColor: AppColors.purpleDeep.withValues(alpha: 0.45),
    builder: (_) => _LowDiamondCallDialog(
      diamondBalance: diamondBalance,
      requiredDiamonds: requiredDiamonds,
      cancelSignal: cancelSignal,
      onDiamondBalanceUpdated: onDiamondBalanceUpdated,
      openPurchaseDialog: openPurchaseDialog,
    ),
  );
  return outcome ?? LowDiamondDialogOutcome.continued;
}

class _LowDiamondCallDialog extends StatefulWidget {
  const _LowDiamondCallDialog({
    required this.diamondBalance,
    required this.requiredDiamonds,
    this.cancelSignal,
    this.onDiamondBalanceUpdated,
    this.openPurchaseDialog,
  });

  final int diamondBalance;
  final int requiredDiamonds;
  final ValueListenable<bool>? cancelSignal;
  final ValueChanged<int>? onDiamondBalanceUpdated;
  final Future<int?> Function(BuildContext context)? openPurchaseDialog;

  @override
  State<_LowDiamondCallDialog> createState() => _LowDiamondCallDialogState();
}

class _LowDiamondCallDialogState extends State<_LowDiamondCallDialog> {
  bool _completed = false;
  bool _recharging = false;
  ModalRoute<dynamic>? _selfRoute;

  @override
  void initState() {
    super.initState();
    widget.cancelSignal?.addListener(_onExternalCancel);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _selfRoute ??= ModalRoute.of(context);
  }

  void _onExternalCancel() {
    if (widget.cancelSignal?.value != true) return;
    if (!mounted || _completed) return;
    _completed = true;
    final route = _selfRoute;
    final nav = Navigator.of(context);
    if (route != null) {
      nav.popUntil((r) => r == route || r.isFirst);
      if (mounted && route.isCurrent) {
        nav.pop(LowDiamondDialogOutcome.ended);
      }
    } else {
      nav.maybePop(LowDiamondDialogOutcome.ended);
    }
  }

  void _finish(LowDiamondDialogOutcome outcome) {
    if (_completed || !mounted) return;
    _completed = true;
    Navigator.of(context).pop(outcome);
  }

  Future<void> _onRechargePressed() async {
    if (_recharging || _completed || !mounted) return;
    setState(() => _recharging = true);
    try {
      final openPurchase = widget.openPurchaseDialog ?? showDiamondPurchaseDialog;
      final newBalance = await openPurchase(context);
      if (!mounted || _completed) return;
      if (newBalance != null) {
        widget.onDiamondBalanceUpdated?.call(newBalance);
        if (newBalance > widget.requiredDiamonds) {
          _finish(LowDiamondDialogOutcome.continued);
          return;
        }
      }
    } finally {
      if (mounted && !_completed) {
        setState(() => _recharging = false);
      }
    }
  }

  @override
  void dispose() {
    widget.cancelSignal?.removeListener(_onExternalCancel);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.86;
    return PopScope(
      canPop: false,
      child: Dialog(
        key: const ValueKey('low-diamond-call-dialog'),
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
                  padding: const EdgeInsets.fromLTRB(20, 26, 20, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          color: AppColors.sayHelloBg,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.surface,
                            width: 2,
                          ),
                        ),
                        padding: const EdgeInsets.all(14),
                        child: Image.asset(
                          AppImages.diamondIcon,
                          fit: BoxFit.contain,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        AppStrings.lowDiamondsTitle,
                        textAlign: TextAlign.center,
                        style: AppTypography.sectionTitle.copyWith(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: AppColors.title,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        AppStrings.lowDiamondsSubtitle(widget.diamondBalance),
                        textAlign: TextAlign.center,
                        style: AppTypography.caption.copyWith(
                          fontSize: 13.5,
                          color: AppColors.textSecondary,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        key: const ValueKey('low-diamond-balance-pill'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.sayHelloBg,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Image.asset(
                              AppImages.diamondIcon,
                              width: 14,
                              height: 14,
                              fit: BoxFit.contain,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              AppStrings.lowDiamondsBadge(
                                widget.diamondBalance,
                              ),
                              style: AppTypography.caption.copyWith(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.purpleMid,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [
                                AppColors.purpleBright,
                                AppColors.purpleMid,
                              ],
                            ),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: ElevatedButton(
                            key: const ValueKey('low-diamond-continue-button'),
                            onPressed: _recharging
                                ? null
                                : () => _finish(
                                    LowDiamondDialogOutcome.continued,
                                  ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                              disabledBackgroundColor: Colors.transparent,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                            ),
                            child: Text(
                              AppStrings.continueCallAction,
                              style: AppTypography.button.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: OutlinedButton.icon(
                          key: const ValueKey('low-diamond-recharge-button'),
                          onPressed: _recharging ? null : _onRechargePressed,
                          icon: _recharging
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.purpleMid,
                                  ),
                                )
                              : Image.asset(
                                  AppImages.diamondIcon,
                                  width: 18,
                                  height: 18,
                                  fit: BoxFit.contain,
                                ),
                          label: Text(
                            AppStrings.lowDiamondsRechargeAction,
                            style: AppTypography.button.copyWith(
                              color: AppColors.purpleMid,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: AppColors.sayHelloBg,
                            side: BorderSide(
                              color: AppColors.purpleMid.withValues(alpha: 0.35),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: OutlinedButton.icon(
                          key: const ValueKey('low-diamond-end-button'),
                          onPressed: _recharging
                              ? null
                              : () => _finish(LowDiamondDialogOutcome.ended),
                          icon: const Icon(
                            Icons.call_end_rounded,
                            size: 18,
                            color: AppColors.pinkDeep,
                          ),
                          label: Text(
                            AppStrings.endCallAction,
                            style: AppTypography.button.copyWith(
                              color: AppColors.pinkDeep,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(
                              color: AppColors.pinkDeep.withValues(alpha: 0.35),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                        ),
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
                      key: const ValueKey('low-diamond-close-button'),
                      customBorder: const CircleBorder(),
                      onTap: _recharging
                          ? null
                          : () => _finish(LowDiamondDialogOutcome.dismissed),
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
