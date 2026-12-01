import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/app_router.dart';
import '../../../core/services/media_picker.dart';
import '../../../core/widgets/dashed_border_box.dart';
import '../../../core/widgets/image_source_sheet.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/partner_app_bar.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/step_dots.dart';
import '../../../data/models/id_document_type.dart';
import '../bloc/upload_id_bloc.dart';

class UploadIdScreen extends StatelessWidget {
  const UploadIdScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => UploadIdBloc(),
      child: BlocConsumer<UploadIdBloc, UploadIdState>(
        listenWhen: (p, c) => p.status != c.status,
        listener: (context, state) {
          if (state.status == UploadIdStatus.submitted) {
            Navigator.of(context).pushNamed(
              AppRoutes.selfieVerification,
              arguments: SelfieArgs(
                idType: state.selected,
                idImagePath: state.documentPath!,
              ),
            );
          }
        },
        builder: (context, state) {
          final bloc = context.read<UploadIdBloc>();
          return Scaffold(
            body: LightBackground(
              child: SafeArea(
                child: Column(
                  children: [
                    const PartnerAppBar(title: AppStrings.uploadIdProof),
                    Expanded(
                      child: ContentWidth(
                        child: FillScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const SizedBox(height: 16),
                              const Center(
                                child: StepDots(count: 4, active: 3),
                              ),
                              const SizedBox(height: 18),
                              const Text(
                                AppStrings.chooseYourId,
                                style: AppTypography.headline,
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                AppStrings.chooseYourIdSubtitle,
                                style: AppTypography.subtitle,
                              ),
                              const SizedBox(height: 22),
                              for (final type in IdDocumentType.values) ...[
                                _IdOption(
                                  type: type,
                                  selected: state.selected == type,
                                  onTap: () =>
                                      bloc.add(UploadIdTypeSelected(type)),
                                ),
                                const SizedBox(height: 11),
                              ],
                              const SizedBox(height: 9),
                              _UploadBox(
                                hasDocument: state.hasDocument,
                                onTap: () => _pickDocument(context),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                AppStrings.uploadIdNote,
                                style: AppTypography.caption,
                              ),
                              const SizedBox(height: 24),
                              const Spacer(),
                              PrimaryButton(
                                label: AppStrings.continueLabel,
                                showArrow: true,
                                onPressed: state.hasDocument
                                    ? () => bloc.add(const UploadIdSubmitted())
                                    : null,
                              ),
                              const SizedBox(height: AppDimensions.xxl),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _pickDocument(BuildContext context) async {
    final bloc = context.read<UploadIdBloc>();
    final picker = context.read<MediaPicker>();
    final fromCamera = await showImageSourceSheet(context);
    if (fromCamera == null) return;
    try {
      final path = await picker.pickImage(fromCamera: fromCamera);
      if (path != null) bloc.add(UploadIdDocumentPicked(path));
    } catch (_) {
      if (context.mounted) {
        AppSnackbar.error(
          context,
          fromCamera ? AppStrings.cameraFailed : AppStrings.photoPickFailed,
        );
      }
    }
  }
}

class _IdOption extends StatelessWidget {
  const _IdOption({
    required this.type,
    required this.selected,
    required this.onTap,
  });

  final IdDocumentType type;
  final bool selected;
  final VoidCallback onTap;

  static const Color _accent = AppColors.selectedBorder;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      scale: 0.98,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 59,
        padding: const EdgeInsets.symmetric(horizontal: 17),
        decoration: BoxDecoration(
          color: selected ? AppColors.requestCardBg : AppColors.surface,
          borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
          border: Border.all(
            color: selected ? _accent : AppColors.border,
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(type.icon, size: 20, color: AppColors.purpleBright),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                type.label,
                style: AppTypography.rowTitle.copyWith(fontSize: 15),
              ),
            ),
            Container(
              width: 18,
              height: 18,
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.purpleBright, width: 1.8),
              ),
              child: selected
                  ? const DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.purpleBright,
                        shape: BoxShape.circle,
                      ),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _UploadBox extends StatelessWidget {
  const _UploadBox({required this.hasDocument, required this.onTap});

  final bool hasDocument;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      scale: 0.98,
      child: DashedBorderBox(
        color: AppColors.dashedBorder,
        background: AppColors.requestCardBg,
        radius: AppDimensions.radiusMd,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
          child: Column(
            children: [
              Container(
                width: 37,
                height: 37,
                decoration: const BoxDecoration(
                  color: AppColors.uploadIconBg,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.arrow_upward_rounded,
                  size: 22,
                  color: AppColors.purpleBright,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                AppStrings.uploadDocumentPhoto,
                textAlign: TextAlign.center,
                style: AppTypography.rowTitle.copyWith(
                  fontSize: 15.5,
                  color: AppColors.purpleDeep,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                AppStrings.uploadDocumentHint,
                style: TextStyle(fontSize: 10, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 8),
              hasDocument
                  ? const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.check_rounded,
                          size: 13,
                          color: AppColors.success,
                        ),
                        SizedBox(width: 3),
                        Text(
                          AppStrings.idDocumentSelected,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: AppColors.success,
                          ),
                        ),
                      ],
                    )
                  : const Text(
                      AppStrings.tapToUpload,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.purpleBright,
                      ),
                    ),
            ],
          ),
        ),
      ),
    );
  }
}
