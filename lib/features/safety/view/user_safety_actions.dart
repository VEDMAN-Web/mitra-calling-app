import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/models/blocked_user.dart';
import '../../../data/repositories/partner_repository.dart';
import '../bloc/user_safety_bloc.dart';

/// Asks to confirm, then blocks [userId]. Returns true once the user is
/// blocked (the caller usually leaves the chat).
Future<bool> blockUserFlow(
  BuildContext context, {
  required String userId,
  required String name,
}) async {
  final repo = context.read<PartnerRepository>();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(AppStrings.blockTitle(name)),
      content: const Text(AppStrings.blockMessage),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text(AppStrings.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text(
            AppStrings.block,
            style: TextStyle(color: AppColors.decline),
          ),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;

  final bloc = UserSafetyBloc(repository: repo)..add(UserBlocked(userId));
  try {
    final result = await bloc.stream.firstWhere((s) => !s.isSubmitting);
    if (!context.mounted) return false;
    if (result.status == UserSafetyStatus.blocked) {
      AppSnackbar.show(context, AppStrings.userBlocked);
      return true;
    }
    AppSnackbar.error(context, result.error ?? AppStrings.somethingWentWrong);
    return false;
  } finally {
    await bloc.close();
  }
}

/// Bottom sheet to report [userId]: pick a reason, add an optional note.
Future<void> showReportUserSheet(
  BuildContext context, {
  required String userId,
  required String name,
}) {
  final repo = context.read<PartnerRepository>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => BlocProvider(
      create: (_) => UserSafetyBloc(repository: repo),
      child: _ReportSheet(userId: userId, name: name),
    ),
  );
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({required this.userId, required this.name});

  final String userId;
  final String name;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  static const _maxNote = 500;
  final _note = TextEditingController();
  ReportReason? _reason;
  bool _showError = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _submit() {
    final reason = _reason;
    if (reason == null) {
      setState(() => _showError = true);
      return;
    }
    FocusScope.of(context).unfocus();
    context.read<UserSafetyBloc>().add(
      UserReported(
        userId: widget.userId,
        reason: reason,
        note: _note.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<UserSafetyBloc, UserSafetyState>(
      listenWhen: (p, c) => p.status != c.status,
      listener: (context, state) {
        if (state.status == UserSafetyStatus.reported) {
          Navigator.of(context).pop();
          AppSnackbar.show(context, AppStrings.reportSent);
        } else if (state.status == UserSafetyStatus.failure) {
          AppSnackbar.error(
            context,
            state.error ?? AppStrings.somethingWentWrong,
          );
        }
      },
      builder: (context, state) {
        final busy = state.isSubmitting;
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppDimensions.pagePadding,
              20,
              AppDimensions.pagePadding,
              AppDimensions.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppStrings.reportTitle(widget.name),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.heading,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  AppStrings.reportSubtitle,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                RadioGroup<ReportReason>(
                  groupValue: _reason,
                  onChanged: (v) {
                    if (busy) return;
                    setState(() {
                      _reason = v;
                      _showError = false;
                    });
                  },
                  child: Column(
                    children: [
                      for (final reason in ReportReason.values)
                        RadioListTile<ReportReason>(
                          key: Key('report-${reason.apiValue}'),
                          value: reason,
                          title: Text(
                            reason.label,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.heading,
                            ),
                          ),
                          activeColor: AppColors.purpleMid,
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                    ],
                  ),
                ),
                if (_showError)
                  const Padding(
                    padding: EdgeInsets.only(top: 2, bottom: 6),
                    child: Text(
                      AppStrings.reportReasonRequired,
                      style: TextStyle(fontSize: 12, color: AppColors.decline),
                    ),
                  ),
                const SizedBox(height: 6),
                TextField(
                  key: const Key('report-note'),
                  controller: _note,
                  enabled: !busy,
                  maxLines: 3,
                  maxLength: _maxNote,
                  decoration: InputDecoration(
                    hintText: AppStrings.reportNoteHint,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(
                        AppDimensions.radiusMd,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                PrimaryButton(
                  label: AppStrings.submitReport,
                  isLoading: busy,
                  onPressed: busy ? null : _submit,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
