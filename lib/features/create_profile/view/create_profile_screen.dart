import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/app_router.dart';
import '../../../core/services/media_picker.dart';
import '../../../core/widgets/avatars.dart';
import '../../../core/widgets/dashed_border_box.dart';
import '../../../core/widgets/shimmer_loading.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/labeled_text_field.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/partner_app_bar.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/step_dots.dart';
import '../../../data/models/partner_profile.dart';
import '../../../data/repositories/partner_repository.dart';
import '../bloc/create_profile_bloc.dart';

class CreateProfileScreen extends StatelessWidget {
  const CreateProfileScreen({super.key, this.isEditing = false});

  /// Opened from My profile: no onboarding steps, and saving pops back.
  final bool isEditing;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) => CreateProfileBloc(
        repository: ctx.read<PartnerRepository>(),
        isEditing: isEditing,
      )..add(const CreateProfileStarted()),
      child: BlocListener<CreateProfileBloc, CreateProfileState>(
        listenWhen: (p, c) => p.status != c.status,
        listener: (context, state) {
          if (state.status == CreateProfileStatus.failure &&
              state.error != null) {
            AppSnackbar.error(context, state.error!);
          }
          if (state.status != CreateProfileStatus.saved) return;
          if (isEditing) {
            AppSnackbar.show(context, AppStrings.profileSaved);
            Navigator.of(context).pop();
          } else {
            Navigator.of(context).pushNamed(AppRoutes.identityVerification);
          }
        },
        child: Scaffold(
          body: LightBackground(
            child: SafeArea(
              child: Column(
                children: [
                  PartnerAppBar(
                    title: isEditing
                        ? AppStrings.editProfile
                        : AppStrings.createProfile,
                  ),
                  Expanded(
                    child: BlocBuilder<CreateProfileBloc, CreateProfileState>(
                      buildWhen: (p, c) =>
                          (p.profile == null) != (c.profile == null) ||
                          (p.status == CreateProfileStatus.loadFailure) !=
                              (c.status == CreateProfileStatus.loadFailure),
                      builder: (context, state) {
                        if (state.profile != null) {
                          return _Form(
                            initial: state.profile!,
                            isEditing: isEditing,
                          );
                        }
                        if (state.status == CreateProfileStatus.loadFailure) {
                          return ErrorRetryView(
                            message: state.error ?? AppStrings.loadFailed,
                            onRetry: () => context
                                .read<CreateProfileBloc>()
                                .add(const CreateProfileStarted()),
                          );
                        }
                        return const _FormSkeleton();
                      },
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

class _Form extends StatefulWidget {
  const _Form({required this.initial, required this.isEditing});

  final PartnerProfile initial;
  final bool isEditing;

  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  late final _name = TextEditingController(text: widget.initial.displayName);
  late final _age = TextEditingController(text: '${widget.initial.age ?? ''}');
  late final _about = TextEditingController(text: widget.initial.about);

  Future<void> _pickPhoto() async {
    final bloc = context.read<CreateProfileBloc>();
    try {
      final path = await context.read<MediaPicker>().pickImage();
      if (path != null) bloc.add(CreateProfileAvatarPicked(path));
    } catch (_) {
      if (mounted) AppSnackbar.error(context, AppStrings.photoPickFailed);
    }
  }

  Future<void> _pickPreviewVideo() async {
    final bloc = context.read<CreateProfileBloc>();
    try {
      final path = await context.read<MediaPicker>().pickVideo();
      if (path != null) bloc.add(CreateProfilePreviewVideoPicked(path));
    } catch (_) {
      if (mounted) AppSnackbar.error(context, AppStrings.videoPickFailed);
    }
  }

  Future<void> _pickVideoSlot(int slot) async {
    final bloc = context.read<CreateProfileBloc>();
    try {
      final path = await context.read<MediaPicker>().pickVideo();
      if (path != null) bloc.add(CreateProfileVideoPicked(slot, path));
    } catch (_) {
      if (mounted) AppSnackbar.error(context, AppStrings.videoPickFailed);
    }
  }

  /// [room] is how many more photos fit before the 5-photo limit.
  Future<void> _pickGalleryPhotos(int room) async {
    final bloc = context.read<CreateProfileBloc>();
    try {
      final paths = await context.read<MediaPicker>().pickMultiImage(
        limit: room,
      );
      if (paths.isNotEmpty) bloc.add(CreateProfileGalleryPicked(paths));
    } catch (_) {
      if (mounted) AppSnackbar.error(context, AppStrings.photoPickFailed);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _age.dispose();
    _about.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<CreateProfileBloc>();
    return ContentWidth(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: AppDimensions.pagePadding,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 16),
            if (!widget.isEditing) ...[
              const Center(child: StepDots(count: 4, active: 2)),
              const SizedBox(height: 16),
              const Text(
                AppStrings.createProfile,
                textAlign: TextAlign.center,
                style: AppTypography.headline,
              ),
              const SizedBox(height: 4),
            ],
            const Text(
              AppStrings.createProfileSubtitle,
              textAlign: TextAlign.center,
              style: AppTypography.subtitle,
            ),
            const SizedBox(height: 22),
            Center(
              child: BlocBuilder<CreateProfileBloc, CreateProfileState>(
                buildWhen: (p, c) => p.avatarPath != c.avatarPath,
                builder: (context, state) => RingAvatar(
                  image: RingAvatar.imageFor(
                    url: widget.initial.avatarUrl,
                    filePath: state.avatarPath,
                  ),
                  size: 116,
                  badge: PressableScale(
                    onTap: _pickPhoto,
                    child: Container(
                      width: 32,
                      height: 32,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.purpleBright,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.white, width: 2.5),
                      ),
                      child: const Text('📷', style: TextStyle(fontSize: 14)),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 26),
            LabeledTextField(
              label: AppStrings.displayName,
              controller: _name,
              onChanged: (v) => bloc.add(CreateProfileNameChanged(v)),
            ),
            const SizedBox(height: 22),
            LabeledTextField(
              label: AppStrings.age,
              controller: _age,
              fieldKey: const Key('age-field'),
              readOnly: widget.isEditing,
              helper: AppStrings.ageHint,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(2),
              ],
              onChanged: widget.isEditing
                  ? null
                  : (v) => bloc.add(CreateProfileAgeChanged(v)),
            ),
            BlocBuilder<CreateProfileBloc, CreateProfileState>(
              buildWhen: (p, c) => p.ageError != c.ageError,
              builder: (context, state) => state.ageError == null
                  ? const SizedBox.shrink()
                  : _FieldError(state.ageError!),
            ),
            const SizedBox(height: 22),
            const Text(AppStrings.languages, style: AppTypography.fieldLabel),
            const SizedBox(height: AppDimensions.sm),
            BlocBuilder<CreateProfileBloc, CreateProfileState>(
              buildWhen: (p, c) => p.profile?.languages != c.profile?.languages,
              builder: (context, state) => Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  for (final language in {
                    ...PartnerRepository.availableLanguages,
                    ...widget.initial.languages,
                  })
                    _LanguageChip(
                      label: language,
                      selected:
                          state.profile?.languages.contains(language) ?? false,
                      onTap: () =>
                          bloc.add(CreateProfileLanguageToggled(language)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            LabeledTextField(
              label: AppStrings.aboutYou,
              controller: _about,
              maxLines: 3,
              onChanged: (v) => bloc.add(CreateProfileAboutChanged(v)),
            ),
            // Preview video, profile videos and the gallery are asked for
            // only once, when the profile is first created.
            if (!widget.isEditing) ...[
              const SizedBox(height: 22),
              _PreviewVideoSection(onTap: _pickPreviewVideo),
              const SizedBox(height: 22),
              _ProfileVideosSection(onPickSlot: _pickVideoSlot),
              const SizedBox(height: 22),
              _GalleryPhotosSection(onAddPhotos: _pickGalleryPhotos),
            ],
            const SizedBox(height: 14),
            const Text(AppStrings.profileNote, style: AppTypography.caption),
            const SizedBox(height: 18),
            BlocBuilder<CreateProfileBloc, CreateProfileState>(
              builder: (context, state) => PrimaryButton(
                label: widget.isEditing
                    ? AppStrings.save
                    : AppStrings.continueLabel,
                showArrow: !widget.isEditing,
                isLoading: state.status == CreateProfileStatus.saving,
                // Always tappable (while not already saving): if something
                // required is still missing, tapping is what reveals every
                // field's error at once, instead of a button that is
                // disabled with no explanation.
                onPressed: state.status == CreateProfileStatus.saving
                    ? null
                    : () {
                        FocusScope.of(context).unfocus();
                        bloc.add(const CreateProfileSubmitted());
                      },
              ),
            ),
            BlocBuilder<CreateProfileBloc, CreateProfileState>(
              buildWhen: (p, c) =>
                  p.submitStepLabel != c.submitStepLabel ||
                  p.submitProgress != c.submitProgress,
              builder: (context, state) {
                if (state.submitStepLabel == null) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Column(
                    children: [
                      Text(
                        state.submitStepLabel!,
                        style: AppTypography.caption,
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusPill,
                        ),
                        child: LinearProgressIndicator(
                          value: state.submitProgress,
                          minHeight: 4,
                          backgroundColor: AppColors.dashedBorder,
                          valueColor: const AlwaysStoppedAnimation(
                            AppColors.purpleBright,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: AppDimensions.xxl),
          ],
        ),
      ),
    );
  }
}

class _FormSkeleton extends StatelessWidget {
  const _FormSkeleton();

  @override
  Widget build(BuildContext context) {
    Widget field() => const Padding(
      padding: EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ShimmerBox(width: 90, height: 12, radius: 6),
          SizedBox(height: 8),
          ShimmerBox(height: AppDimensions.fieldHeight),
        ],
      ),
    );
    return ContentWidth(
      child: AppShimmer(
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimensions.pagePadding,
            vertical: 40,
          ),
          children: [
            const Center(
              child: ShimmerBox(width: 116, height: 116, circle: true),
            ),
            const SizedBox(height: 26),
            field(),
            field(),
            field(),
          ],
        ),
      ),
    );
  }
}

/// Small red error line under a field, matching the login screen's style.
class _FieldError extends StatelessWidget {
  const _FieldError(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 7, left: 4),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 14,
            color: AppColors.pinkLight,
          ),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppColors.pinkLight,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Section label with an optional "x/y" counter on the right.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.label, this.count});

  final String label;
  final String? count;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(label, style: AppTypography.fieldLabel),
        if (count != null) ...[
          const Spacer(),
          Text(
            count!,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.purpleBright,
            ),
          ),
        ],
      ],
    );
  }
}

/// The single preview-video slot.
class _PreviewVideoSection extends StatelessWidget {
  const _PreviewVideoSection({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CreateProfileBloc, CreateProfileState>(
      buildWhen: (p, c) =>
          p.hasPreviewVideo != c.hasPreviewVideo ||
          p.showValidation != c.showValidation,
      builder: (context, state) {
        final showError = state.showValidation && !state.hasPreviewVideo;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _SectionHeader(label: AppStrings.previewVideo),
            const SizedBox(height: 4),
            Text(AppStrings.previewVideoHint, style: AppTypography.caption),
            const SizedBox(height: AppDimensions.sm),
            PressableScale(
              key: const Key('preview-video-tile'),
              onTap: onTap,
              scale: 0.98,
              child: DashedBorderBox(
                color: showError ? AppColors.decline : AppColors.dashedBorder,
                background: AppColors.requestCardBg,
                radius: AppDimensions.radiusMd,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 37,
                        height: 37,
                        decoration: const BoxDecoration(
                          color: AppColors.uploadIconBg,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          state.hasPreviewVideo
                              ? Icons.check_rounded
                              : Icons.videocam_rounded,
                          size: 20,
                          color: state.hasPreviewVideo
                              ? AppColors.success
                              : AppColors.purpleBright,
                        ),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Text(
                          state.hasPreviewVideo
                              ? AppStrings.previewVideoSelected
                              : AppStrings.tapToUpload,
                          style: AppTypography.rowTitle.copyWith(
                            fontSize: 14,
                            color: state.hasPreviewVideo
                                ? AppColors.success
                                : AppColors.purpleDeep,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (showError) _FieldError(AppStrings.previewVideoRequired),
          ],
        );
      },
    );
  }
}

/// The 3 required profile-video slots, side by side.
class _ProfileVideosSection extends StatelessWidget {
  const _ProfileVideosSection({required this.onPickSlot});

  final ValueChanged<int> onPickSlot;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CreateProfileBloc, CreateProfileState>(
      buildWhen: (p, c) =>
          p.videoPaths != c.videoPaths || p.showValidation != c.showValidation,
      builder: (context, state) {
        final showError = state.showValidation && !state.videosComplete;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SectionHeader(
              label: AppStrings.profileVideos,
              count:
                  '${state.videosPicked}/${CreateProfileState.requiredVideos}',
            ),
            const SizedBox(height: 4),
            Text(AppStrings.profileVideosHint, style: AppTypography.caption),
            const SizedBox(height: AppDimensions.sm),
            Row(
              children: [
                for (var i = 0; i < state.videoPaths.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(
                    child: _VideoSlot(
                      key: Key('video-slot-$i'),
                      filled: state.videoPaths[i] != null,
                      label: '${AppStrings.profileVideos} ${i + 1}',
                      error: showError,
                      onTap: () => onPickSlot(i),
                    ),
                  ),
                ],
              ],
            ),
            if (showError) _FieldError(AppStrings.profileVideosRequired),
          ],
        );
      },
    );
  }
}

class _VideoSlot extends StatelessWidget {
  const _VideoSlot({
    super.key,
    required this.filled,
    required this.label,
    required this.error,
    required this.onTap,
  });

  final bool filled;
  final String label;
  final bool error;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      scale: 0.97,
      child: DashedBorderBox(
        color: error && !filled ? AppColors.decline : AppColors.dashedBorder,
        background: AppColors.requestCardBg,
        radius: AppDimensions.radiusMd,
        child: SizedBox(
          height: 84,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                filled ? Icons.check_circle_rounded : Icons.add_rounded,
                size: 22,
                color: filled ? AppColors.success : AppColors.purpleBright,
              ),
              const SizedBox(height: 6),
              Text(
                filled ? label : AppStrings.tapToUpload,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: filled ? AppColors.success : AppColors.purpleDeep,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 3 to 5 gallery photos, with real thumbnail previews.
class _GalleryPhotosSection extends StatelessWidget {
  const _GalleryPhotosSection({required this.onAddPhotos});

  final ValueChanged<int> onAddPhotos;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CreateProfileBloc, CreateProfileState>(
      buildWhen: (p, c) =>
          p.galleryPaths != c.galleryPaths ||
          p.showValidation != c.showValidation,
      builder: (context, state) {
        final showError = state.showValidation && !state.galleryValid;
        final room =
            CreateProfileState.maxGalleryPhotos - state.galleryPaths.length;
        final bloc = context.read<CreateProfileBloc>();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SectionHeader(
              label: AppStrings.galleryPhotos,
              count:
                  '${state.galleryPaths.length}/'
                  '${CreateProfileState.maxGalleryPhotos}',
            ),
            const SizedBox(height: 4),
            Text(AppStrings.galleryPhotosHint, style: AppTypography.caption),
            const SizedBox(height: AppDimensions.sm),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (var i = 0; i < state.galleryPaths.length; i++)
                  _GalleryThumb(
                    path: state.galleryPaths[i],
                    onRemove: () =>
                        bloc.add(CreateProfileGalleryPhotoRemoved(i)),
                  ),
                if (room > 0)
                  PressableScale(
                    key: const Key('gallery-add-tile'),
                    onTap: () => onAddPhotos(room),
                    scale: 0.96,
                    child: DashedBorderBox(
                      color: showError
                          ? AppColors.decline
                          : AppColors.dashedBorder,
                      background: AppColors.requestCardBg,
                      radius: AppDimensions.radiusSm,
                      child: const SizedBox(
                        width: 76,
                        height: 76,
                        child: Icon(
                          Icons.add_photo_alternate_outlined,
                          size: 24,
                          color: AppColors.purpleBright,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (showError) _FieldError(AppStrings.galleryPhotosRequired),
          ],
        );
      },
    );
  }
}

class _GalleryThumb extends StatelessWidget {
  const _GalleryThumb({required this.path, required this.onRemove});

  final String path;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 76,
      height: 76,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
            child: Image.file(
              File(path),
              width: 76,
              height: 76,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Container(
                width: 76,
                height: 76,
                color: AppColors.requestCardBg,
                child: const Icon(
                  Icons.broken_image_outlined,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ),
          Positioned(
            top: -6,
            right: -6,
            child: PressableScale(
              onTap: onRemove,
              scale: 0.9,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: AppColors.decline,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.white, width: 1.5),
                ),
                child: const Icon(
                  Icons.close_rounded,
                  size: 13,
                  color: AppColors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LanguageChip extends StatelessWidget {
  const _LanguageChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: AppColors.chipBg,
          borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
          border: Border.all(
            color: selected
                ? AppColors.purpleBright.withValues(alpha: 0.35)
                : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.chipText,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              selected ? Icons.check_rounded : Icons.add_rounded,
              size: 14,
              color: AppColors.chipText,
            ),
          ],
        ),
      ),
    );
  }
}
