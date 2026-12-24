import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/soft_button.dart';
import '../../../data/models/report_reason.dart';
import '../../../data/repositories/safety_repository.dart';
import '../bloc/report_partner_bloc.dart';

/// "Report `<name>`?" dialog: a fixed-reason dropdown (never free text),
/// plus a mandatory custom-reason field shown only for "Other", in the
/// app's dialog style. Submitting calls the report-partner API; a 409
/// (already an open report against this partner) shows a dedicated
/// "already reported" message instead of a generic error, per the Report
/// API's own guidance. Reporting never blocks the partner.
Future<void> showReportPartnerDialog(
  BuildContext context, {
  required String partnerId,
  required String partnerName,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => BlocProvider(
      create: (ctx) => ReportPartnerBloc(
        partnerId: partnerId,
        repository: ctx.read<SafetyRepository>(),
      ),
      child: _ReportPartnerDialog(partnerName: partnerName),
    ),
  );
}

class _ReportPartnerDialog extends StatefulWidget {
  const _ReportPartnerDialog({required this.partnerName});

  final String partnerName;

  @override
  State<_ReportPartnerDialog> createState() => _ReportPartnerDialogState();
}

class _ReportPartnerDialogState extends State<_ReportPartnerDialog> {
  final _noteController = TextEditingController();

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.86;
    return BlocListener<ReportPartnerBloc, ReportPartnerState>(
      listenWhen: (a, b) => a.reason != b.reason,
      listener: (context, state) {
        // The custom-reason field is only shown for "Other"; clear its
        // stale text so it doesn't silently reappear if the user switches
        // back to "Other" later.
        if (!state.isOtherReason) _noteController.clear();
      },
      child: BlocConsumer<ReportPartnerBloc, ReportPartnerState>(
        listenWhen: (a, b) => a.status != b.status,
        listener: (context, state) {
          if (state.status != ReportPartnerStatus.success) return;
          AppToast.show(
            context,
            message: AppStrings.reportPartnerSuccess,
            icon: Icons.flag_rounded,
          );
          Navigator.of(context).pop();
        },
        builder: (context, state) {
          final busy = state.isLoading;
          return PopScope(
            // No closing (back / outside tap) while submitting.
            canPop: !busy,
            child: Dialog(
              key: const ValueKey('report-partner-dialog'),
              backgroundColor: Colors.transparent,
              elevation: 0,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: AppDimensions.xxl,
                vertical: AppDimensions.lg,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 400,
                  maxHeight: maxHeight,
                ),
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
                  child: state.status == ReportPartnerStatus.alreadyReported
                      ? _AlreadyReportedContent(
                          message: state.errorMessage,
                          onClose: () => Navigator.of(context).pop(),
                        )
                      : _ReportForm(
                          partnerName: widget.partnerName,
                          state: state,
                          busy: busy,
                          noteController: _noteController,
                        ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ReportForm extends StatelessWidget {
  const _ReportForm({
    required this.partnerName,
    required this.state,
    required this.busy,
    required this.noteController,
  });

  final String partnerName;
  final ReportPartnerState state;
  final bool busy;
  final TextEditingController noteController;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.lg,
        AppDimensions.xxl,
        AppDimensions.lg,
        AppDimensions.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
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
                Icons.flag_rounded,
                size: 30,
                color: AppColors.pinkDeep,
              ),
            ),
          ),
          const SizedBox(height: AppDimensions.md),
          Center(
            child: Text(
              AppStrings.reportPartnerTitle(partnerName),
              textAlign: TextAlign.center,
              style: AppTypography.sectionTitle.copyWith(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppColors.title,
              ),
            ),
          ),
          const SizedBox(height: AppDimensions.sm),
          Text(
            AppStrings.reportPartnerSubtitle,
            textAlign: TextAlign.center,
            style: AppTypography.body.copyWith(
              color: AppColors.textPrimary,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          const SizedBox(height: AppDimensions.lg),
          Text(
            AppStrings.reportReasonLabel,
            style: AppTypography.bodyBold.copyWith(
              fontSize: 13,
              color: AppColors.heading,
            ),
          ),
          const SizedBox(height: AppDimensions.sm),
          DropdownButtonFormField<ReportReason>(
            key: const ValueKey('report-partner-reason-dropdown'),
            initialValue: state.reason,
            isExpanded: true,
            icon: const Icon(
              Icons.keyboard_arrow_down_rounded,
              color: AppColors.textSecondary,
            ),
            dropdownColor: AppColors.surface,
            borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
            style: AppTypography.bodyBold.copyWith(
              fontSize: 14,
              color: AppColors.heading,
            ),
            hint: Text(
              AppStrings.reportReasonHint,
              style: AppTypography.body.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            decoration: InputDecoration(
              filled: true,
              fillColor: AppColors.background,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppDimensions.md,
                vertical: AppDimensions.sm + 2,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
                borderSide: const BorderSide(
                  color: AppColors.purpleBright,
                  width: 1.5,
                ),
              ),
            ),
            items: [
              for (final reason in ReportReason.values)
                DropdownMenuItem(
                  key: ValueKey('report-reason-${reason.apiValue}'),
                  value: reason,
                  child: Text(reason.label),
                ),
            ],
            onChanged: busy
                ? null
                : (reason) {
                    if (reason == null) return;
                    context.read<ReportPartnerBloc>().add(
                      ReportReasonSelected(reason),
                    );
                  },
          ),
          if (state.isOtherReason) ...[
            const SizedBox(height: AppDimensions.lg),
            Text(
              AppStrings.reportOtherReasonLabel,
              style: AppTypography.bodyBold.copyWith(
                fontSize: 13,
                color: AppColors.heading,
              ),
            ),
            const SizedBox(height: AppDimensions.sm),
            TextField(
              key: const ValueKey('report-partner-note'),
              controller: noteController,
              enabled: !busy,
              maxLength: 500,
              maxLines: 3,
              onChanged: (value) => context.read<ReportPartnerBloc>().add(
                ReportNoteChanged(value),
              ),
              decoration: InputDecoration(
                hintText: AppStrings.reportOtherReasonHint,
                filled: true,
                fillColor: AppColors.background,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
                  borderSide: const BorderSide(
                    color: AppColors.purpleBright,
                    width: 1.5,
                  ),
                ),
              ),
            ),
          ],
          if (state.status == ReportPartnerStatus.failure &&
              (state.errorMessage ?? '').isNotEmpty) ...[
            const SizedBox(height: AppDimensions.md),
            Text(
              state.errorMessage!,
              key: const ValueKey('report-partner-error'),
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
                  key: const ValueKey('report-partner-cancel'),
                  label: AppStrings.reportPartnerCancel,
                  onPressed: busy ? null : () => Navigator.of(context).pop(),
                ),
              ),
              const SizedBox(width: AppDimensions.md),
              Expanded(
                child: PrimaryButton(
                  key: const ValueKey('report-partner-submit'),
                  label: AppStrings.reportPartnerSubmit,
                  isLoading: busy,
                  onPressed: !busy && state.canSubmit
                      ? () => context.read<ReportPartnerBloc>().add(
                          const ReportSubmitted(),
                        )
                      : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AlreadyReportedContent extends StatelessWidget {
  const _AlreadyReportedContent({required this.message, required this.onClose});

  final String? message;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.lg,
        AppDimensions.xxl,
        AppDimensions.lg,
        AppDimensions.lg,
      ),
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
              Icons.info_rounded,
              size: 30,
              color: AppColors.purpleBright,
            ),
          ),
          const SizedBox(height: AppDimensions.md),
          Text(
            AppStrings.reportPartnerAlreadyTitle,
            textAlign: TextAlign.center,
            style: AppTypography.sectionTitle.copyWith(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.title,
            ),
          ),
          const SizedBox(height: AppDimensions.sm),
          Text(
            (message == null || message!.isEmpty)
                ? AppStrings.reportPartnerAlreadyMessage
                : message!,
            key: const ValueKey('report-partner-already-message'),
            textAlign: TextAlign.center,
            style: AppTypography.body.copyWith(
              color: AppColors.textPrimary,
              fontSize: 14,
              height: 1.4,
            ),
          ),
          const SizedBox(height: AppDimensions.xl),
          PrimaryButton(
            key: const ValueKey('report-partner-already-close'),
            label: AppStrings.reportPartnerClose,
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}
