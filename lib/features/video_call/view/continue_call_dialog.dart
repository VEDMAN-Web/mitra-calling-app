import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_images.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../data/repositories/diamond_repository.dart';
import '../../../data/repositories/discover_repository.dart';
import 'call_limit_dialog.dart';

/// Outcome of the 59-second in-call Continue Call prompt.
enum ContinueCallOutcome { continued, ended }

/// Displays the in-call "Continue Call" dialog when a normal video call reaches
/// 59 seconds, keeping the active Agora/video connection open while waiting for
/// the user's decision.
///
/// - **Continue Call**: checks diamond eligibility via
///   [DiscoverRepository.checkCallEligibility] (and falls back to
///   [DiamondRepository.getBalance] if no discover repository is available).
///   If eligible, returns [ContinueCallOutcome.continued]. If insufficient,
///   opens [showDiamondPurchaseDialog] (or [openPurchaseDialog]) and re-checks.
/// - **End Call** or **timeout**: returns [ContinueCallOutcome.ended].
Future<ContinueCallOutcome> showContinueCallDialog(
  BuildContext context, {
  required String partnerId,
  Duration timeout = const Duration(seconds: 15),
  ValueListenable<bool>? cancelSignal,
  DiscoverRepository? discoverRepository,
  DiamondRepository? diamondRepository,
  VoidCallback? onContinueCheckingStarted,
  ValueChanged<int>? onDiamondBalanceUpdated,
  Future<int?> Function(BuildContext context)? openPurchaseDialog,
}) async {
  final outcome = await showDialog<ContinueCallOutcome>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ContinueCallDialog(
      partnerId: partnerId,
      timeout: timeout,
      cancelSignal: cancelSignal,
      discoverRepository: discoverRepository,
      diamondRepository: diamondRepository,
      onContinueCheckingStarted: onContinueCheckingStarted,
      onDiamondBalanceUpdated: onDiamondBalanceUpdated,
      openPurchaseDialog: openPurchaseDialog,
    ),
  );
  return outcome ?? ContinueCallOutcome.ended;
}

class _ContinueCallDialog extends StatefulWidget {
  const _ContinueCallDialog({
    required this.partnerId,
    required this.timeout,
    this.cancelSignal,
    this.discoverRepository,
    this.diamondRepository,
    this.onContinueCheckingStarted,
    this.onDiamondBalanceUpdated,
    this.openPurchaseDialog,
  });

  final String partnerId;
  final Duration timeout;
  final ValueListenable<bool>? cancelSignal;
  final DiscoverRepository? discoverRepository;
  final DiamondRepository? diamondRepository;
  final VoidCallback? onContinueCheckingStarted;
  final ValueChanged<int>? onDiamondBalanceUpdated;
  final Future<int?> Function(BuildContext context)? openPurchaseDialog;

  @override
  State<_ContinueCallDialog> createState() => _ContinueCallDialogState();
}

class _ContinueCallDialogState extends State<_ContinueCallDialog> {
  Timer? _timeoutTimer;
  Timer? _countdownTimer;
  late int _remainingSeconds;
  bool _checking = false;
  bool _completed = false;
  String? _statusMessage;
  ModalRoute<dynamic>? _selfRoute;

  @override
  void initState() {
    super.initState();
    _remainingSeconds = widget.timeout.inSeconds > 0
        ? widget.timeout.inSeconds
        : 1;
    widget.cancelSignal?.addListener(_onExternalCancel);
    _startTimers();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _selfRoute ??= ModalRoute.of(context);
  }

  void _startTimers() {
    _timeoutTimer?.cancel();
    _countdownTimer?.cancel();
    _remainingSeconds = widget.timeout.inSeconds > 0
        ? widget.timeout.inSeconds
        : 1;
    _timeoutTimer = Timer(widget.timeout, () {
      if (!mounted || _checking || _completed) return;
      _finish(ContinueCallOutcome.ended);
    });
    if (widget.timeout >= const Duration(seconds: 1)) {
      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _checking || _completed) return;
        if (_remainingSeconds > 0) {
          setState(() => _remainingSeconds--);
        }
      });
    }
  }

  void _stopTimers() {
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
    _countdownTimer?.cancel();
    _countdownTimer = null;
  }

  void _onExternalCancel() {
    if (widget.cancelSignal?.value != true) return;
    if (!mounted || _completed) return;
    _completed = true;
    _stopTimers();
    final route = _selfRoute;
    final nav = Navigator.of(context);
    if (route != null) {
      nav.popUntil((r) => r == route || r.isFirst);
      if (mounted && route.isCurrent) {
        nav.pop(ContinueCallOutcome.ended);
      }
    } else {
      nav.maybePop(ContinueCallOutcome.ended);
    }
  }

  void _finish(ContinueCallOutcome outcome) {
    if (_completed || !mounted) return;
    _completed = true;
    _stopTimers();
    Navigator.of(context).pop(outcome);
  }

  T? _tryRead<T>() {
    try {
      return context.read<T>();
    } catch (_) {
      return null;
    }
  }

  Future<bool> _checkEligibility(
    DiscoverRepository? discover,
    DiamondRepository? diamonds,
  ) async {
    if (discover != null) {
      final result = await discover.checkCallEligibility(widget.partnerId);
      return result.hasEnoughDiamonds;
    }
    if (diamonds != null) {
      final response = await diamonds.getBalance();
      widget.onDiamondBalanceUpdated?.call(response.diamondBalance);
      return response.diamondBalance > 0;
    }
    return false;
  }

  Future<void> _onContinuePressed() async {
    if (_checking || _completed) return;
    _stopTimers();
    widget.onContinueCheckingStarted?.call();
    setState(() {
      _checking = true;
      _statusMessage = null;
    });

    final discover = widget.discoverRepository ?? _tryRead<DiscoverRepository>();
    final diamonds = widget.diamondRepository ?? _tryRead<DiamondRepository>();

    try {
      var eligible = await _checkEligibility(discover, diamonds);
      if (!mounted || _completed) return;
      if (eligible) {
        _finish(ContinueCallOutcome.continued);
        return;
      }

      // Insufficient diamonds: open existing Purchase Diamonds dialog while
      // keeping the active call intact underneath.
      final openPurchase = widget.openPurchaseDialog ?? showDiamondPurchaseDialog;
      final purchasedBalance = await openPurchase(context);
      if (!mounted || _completed) return;

      if (purchasedBalance == null) {
        _finish(ContinueCallOutcome.ended);
        return;
      }

      widget.onDiamondBalanceUpdated?.call(purchasedBalance);
      eligible = discover != null
          ? await _checkEligibility(discover, diamonds)
          : purchasedBalance > 0;
      if (!mounted || _completed) return;

      if (eligible) {
        _finish(ContinueCallOutcome.continued);
        return;
      }

      setState(() {
        _checking = false;
        _statusMessage = AppStrings.continueCallInsufficient;
      });
      _startTimers();
    } catch (_) {
      if (!mounted || _completed) return;
      _finish(ContinueCallOutcome.ended);
    }
  }

  @override
  void dispose() {
    widget.cancelSignal?.removeListener(_onExternalCancel);
    _stopTimers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.86;
    return PopScope(
      canPop: false,
      child: Dialog(
        key: const ValueKey('continue-call-dialog'),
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
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: AppColors.sayHelloBg,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.surface, width: 2),
                    ),
                    padding: const EdgeInsets.all(14),
                    child: Image.asset(
                      AppImages.diamondIcon,
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    AppStrings.continueCallTitle,
                    textAlign: TextAlign.center,
                    style: AppTypography.sectionTitle.copyWith(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: AppColors.title,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    AppStrings.continueCallSubtitle,
                    textAlign: TextAlign.center,
                    style: AppTypography.caption.copyWith(
                      fontSize: 13.5,
                      color: AppColors.textSecondary,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    key: const ValueKey('continue-call-countdown'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.sayHelloBg,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _checking
                          ? AppStrings.continueCallChecking
                          : AppStrings.continueCallTimeoutHint(
                              _remainingSeconds,
                            ),
                      style: AppTypography.caption.copyWith(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.purpleMid,
                      ),
                    ),
                  ),
                  if (_statusMessage != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _statusMessage!,
                      textAlign: TextAlign.center,
                      style: AppTypography.caption.copyWith(
                        fontSize: 12.5,
                        color: AppColors.pinkDeep,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [AppColors.purpleBright, AppColors.purpleMid],
                        ),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: ElevatedButton(
                        key: const ValueKey('continue-call-confirm-button'),
                        onPressed: _checking ? null : _onContinuePressed,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          disabledBackgroundColor: Colors.transparent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                        ),
                        child: _checking
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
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
                    height: 44,
                    child: OutlinedButton.icon(
                      key: const ValueKey('continue-call-end-button'),
                      onPressed: _checking
                          ? null
                          : () => _finish(ContinueCallOutcome.ended),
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
          ),
        ),
      ),
    );
  }
}
