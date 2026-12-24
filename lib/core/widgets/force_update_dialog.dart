import 'package:flutter/material.dart';

import '../config/force_update_service.dart';
import '../constants/app_colors.dart';
import '../constants/app_dimensions.dart';
import '../constants/app_typography.dart';

/// Shows a theme-matched Force / Optional Update dialog.
///
/// When [decision.isForced] is `true`, the dialog cannot be dismissed by
/// tapping outside or pressing the system Back button.
/// Returns `true` if the user tapped **Later** on an optional update.
Future<bool> showForceUpdateDialog(
  BuildContext context, {
  required ForceUpdateDecision decision,
  required Future<bool> Function() onUpdatePressed,
  VoidCallback? onLaterPressed,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: !decision.isForced,
    barrierColor: AppColors.purpleDeep.withValues(alpha: 0.62),
    builder: (_) => _ForceUpdateDialog(
      decision: decision,
      onUpdatePressed: onUpdatePressed,
      onLaterPressed: onLaterPressed,
    ),
  );
  return result == true;
}

class _ForceUpdateDialog extends StatefulWidget {
  const _ForceUpdateDialog({
    required this.decision,
    required this.onUpdatePressed,
    this.onLaterPressed,
  });

  final ForceUpdateDecision decision;
  final Future<bool> Function() onUpdatePressed;
  final VoidCallback? onLaterPressed;

  @override
  State<_ForceUpdateDialog> createState() => _ForceUpdateDialogState();
}

class _ForceUpdateDialogState extends State<_ForceUpdateDialog> {
  bool _opening = false;
  bool _openFailed = false;

  Future<void> _handleUpdate() async {
    if (_opening) return;
    setState(() {
      _opening = true;
      _openFailed = false;
    });
    final ok = await widget.onUpdatePressed();
    if (!mounted) return;
    setState(() {
      _opening = false;
      _openFailed = !ok;
    });
  }

  @override
  Widget build(BuildContext context) {
    final decision = widget.decision;
    final config = decision.config;
    final isForced = decision.isForced;

    return PopScope(
      canPop: !isForced,
      child: Dialog(
        key: const ValueKey('force-update-dialog'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(
          horizontal: AppDimensions.xxl,
          vertical: AppDimensions.lg,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppDimensions.radiusXl),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppColors.pinkTint,
                  AppColors.surface,
                  Color(0xFFF9ECFE),
                ],
                stops: [0.0, 0.52, 1.0],
              ),
              border: Border.all(
                color: AppColors.surface,
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.purpleDeep.withValues(alpha: 0.34),
                  blurRadius: 34,
                  offset: const Offset(0, 16),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppDimensions.radiusXl - 2),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Top gradient accent header with glowing icon badge.
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(24, 28, 24, 22),
                    decoration: const BoxDecoration(
                      gradient: AppColors.splashGradient,
                    ),
                    child: Column(
                      children: [
                        Container(
                          width: 76,
                          height: 76,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.surface.withValues(alpha: 0.16),
                            border: Border.all(
                              color: AppColors.surface.withValues(alpha: 0.45),
                              width: 2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.pink.withValues(alpha: 0.4),
                                blurRadius: 24,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: Center(
                            child: Container(
                              width: 56,
                              height: 56,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: AppColors.buttonGradient,
                              ),
                              child: const Icon(
                                Icons.rocket_launch_rounded,
                                size: 30,
                                color: AppColors.white,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Container(
                          key: const ValueKey('force-update-version-pill'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surface.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: AppColors.surface.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'v${decision.currentVersion}',
                                style: AppTypography.caption.copyWith(
                                  color: AppColors.white.withValues(alpha: 0.85),
                                  fontWeight: FontWeight.w600,
                                  fontSize: 11.5,
                                ),
                              ),
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 6),
                                child: Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 13,
                                  color: AppColors.goldLight,
                                ),
                              ),
                              Text(
                                'v${decision.targetVersion}',
                                style: AppTypography.caption.copyWith(
                                  color: AppColors.goldLight,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Body copy + CTA buttons.
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 22, 24, 22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          config.title,
                          textAlign: TextAlign.center,
                          style: AppTypography.sectionTitle.copyWith(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            color: AppColors.title,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          config.message,
                          textAlign: TextAlign.center,
                          style: AppTypography.body.copyWith(
                            fontSize: 14,
                            height: 1.48,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        if (_openFailed) ...[
                          const SizedBox(height: 10),
                          Text(
                            'Unable to open store. Please update manually.',
                            textAlign: TextAlign.center,
                            style: AppTypography.caption.copyWith(
                              color: AppColors.pinkDeep,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                        const SizedBox(height: 22),
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: AppColors.buttonGradient,
                              borderRadius: BorderRadius.circular(25),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.pinkDeep.withValues(
                                    alpha: 0.35,
                                  ),
                                  blurRadius: 14,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: ElevatedButton(
                              key: const ValueKey('force-update-button'),
                              onPressed: _opening ? null : _handleUpdate,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.transparent,
                                shadowColor: Colors.transparent,
                                disabledBackgroundColor: Colors.transparent,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(25),
                                ),
                              ),
                              child: _opening
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: AppColors.white,
                                      ),
                                    )
                                  : Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        const Icon(
                                          Icons.system_update_rounded,
                                          size: 20,
                                          color: AppColors.white,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          config.buttonText,
                                          style: AppTypography.button.copyWith(
                                            color: AppColors.white,
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ),
                        if (!isForced) ...[
                          const SizedBox(height: 10),
                          TextButton(
                            key: const ValueKey('force-update-later-button'),
                            onPressed: _opening
                                ? null
                                : () {
                                    widget.onLaterPressed?.call();
                                    Navigator.of(context).pop(true);
                                  },
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.purpleMid,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 8,
                              ),
                            ),
                            child: Text(
                              config.laterButtonText,
                              style: AppTypography.bodyBold.copyWith(
                                color: AppColors.textSecondary,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                        ],
                      ],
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
