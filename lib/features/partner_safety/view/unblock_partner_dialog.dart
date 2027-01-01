import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/soft_button.dart';
import '../../../data/repositories/safety_repository.dart';
import '../../home/home_actions.dart';

/// "Unblock `<name>`?" confirmation dialog matching the Block dialog style.
/// Returns `true` when the partner was successfully unblocked.
Future<bool> showUnblockPartnerDialog(
  BuildContext context, {
  required String partnerId,
  required String partnerName,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => _UnblockPartnerDialog(
      partnerId: partnerId,
      partnerName: partnerName,
    ),
  );
  return result == true;
}

class _UnblockPartnerDialog extends StatefulWidget {
  const _UnblockPartnerDialog({
    required this.partnerId,
    required this.partnerName,
  });

  final String partnerId;
  final String partnerName;

  @override
  State<_UnblockPartnerDialog> createState() => _UnblockPartnerDialogState();
}

class _UnblockPartnerDialogState extends State<_UnblockPartnerDialog> {
  bool _busy = false;
  String? _error;

  Future<void> _confirm() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final safety = context.read<SafetyRepository>();
    HomeActions? homeActions;
    try {
      homeActions = context.read<HomeActions>();
    } catch (_) {}
    try {
      await safety.unblockPartner(widget.partnerId);
      homeActions?.partnerUnblocked(widget.partnerId);
      if (!mounted) return;
      AppToast.show(
        context,
        message: AppStrings.unblockPartnerSuccess(widget.partnerName),
        icon: Icons.check_circle_rounded,
        iconColor: AppColors.onlineText,
        iconBackground: const Color(0xFFE3F7EB),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is ApiException
            ? e.message
            : AppStrings.unblockPartnerFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy,
      child: Dialog(
        key: const ValueKey('unblock-partner-dialog'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(
          horizontal: AppDimensions.xxl,
          vertical: AppDimensions.lg,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Container(
            padding: const EdgeInsets.fromLTRB(
              AppDimensions.lg,
              AppDimensions.xxl,
              AppDimensions.lg,
              AppDimensions.lg,
            ),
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
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.purpleMid.withValues(alpha: 0.18),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.lock_open_rounded,
                      size: 30,
                      color: AppColors.onlineText,
                    ),
                  ),
                  const SizedBox(height: AppDimensions.md),
                  Text(
                    AppStrings.unblockPartnerTitle(widget.partnerName),
                    textAlign: TextAlign.center,
                    style: AppTypography.sectionTitle.copyWith(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: AppColors.title,
                    ),
                  ),
                  const SizedBox(height: AppDimensions.sm),
                  Text(
                    AppStrings.unblockPartnerMessage,
                    textAlign: TextAlign.center,
                    style: AppTypography.body.copyWith(
                      color: AppColors.textPrimary,
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                  if (_error != null && _error!.isNotEmpty) ...[
                    const SizedBox(height: AppDimensions.md),
                    Text(
                      _error!,
                      key: const ValueKey('unblock-partner-error'),
                      textAlign: TextAlign.center,
                      style: AppTypography.caption.copyWith(
                        color: AppColors.pinkDeep,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppDimensions.xl),
                  Row(
                    children: [
                      Expanded(
                        child: SoftButton(
                          key: const ValueKey('unblock-partner-cancel'),
                          label: AppStrings.blockPartnerCancel,
                          onPressed: _busy
                              ? null
                              : () => Navigator.of(context).pop(false),
                        ),
                      ),
                      const SizedBox(width: AppDimensions.md),
                      Expanded(
                        child: PrimaryButton(
                          key: const ValueKey('unblock-partner-confirm'),
                          label: AppStrings.unblockAction,
                          isLoading: _busy,
                          onPressed: _busy ? null : _confirm,
                        ),
                      ),
                    ],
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
