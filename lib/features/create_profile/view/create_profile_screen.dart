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
import '../../profile/view/profile_media_detail_screen.dart';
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
      child: MultiBlocListener(
        listeners: [
          BlocListener<CreateProfileBloc, CreateProfileState>(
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
          ),
          BlocListener<CreateProfileBloc, CreateProfileState>(
            listenWhen: (p, c) =>
                p.mediaNoticeId != c.mediaNoticeId && c.mediaNotice != null,
            listener: (context, state) {
              if (state.mediaNoticeIsError) {
                AppSnackbar.error(context, state.mediaNotice!);
              } else {
                AppSnackbar.show(context, state.mediaNotice!);
              }
            },
          ),
        ],
        child: BlocSelector<CreateProfileBloc, CreateProfileState, bool>(
          selector: (s) =>
              s.status == CreateProfileStatus.saving || s.isMediaBusy,
          builder: (context, isBusy) => PopScope(
            canPop: !isBusy,
            child: Scaffold(
              body: LightBackground(
                child: SafeArea(
                  child: Column(
                    children: [
                      PartnerAppBar(
                        title: isEditing
                            ? AppStrings.editProfile
                            : AppStrings.createProfile,
                        onBack: isBusy ? () {} : null,
                      ),
                      Expanded(
                        child: AbsorbPointer(
                          absorbing: isBusy,
                          child: BlocBuilder<CreateProfileBloc, CreateProfileState>(
                            buildWhen: (p, c) =>
                                (p.profile == null) != (c.profile == null) ||
                                (p.status == CreateProfileStatus.loadFailure) !=
                                    (c.status ==
                                        CreateProfileStatus.loadFailure),
                            builder: (context, state) {
                              if (state.profile != null) {
                                return _Form(
                                  initial: state.profile!,
                                  isEditing: isEditing,
                                );
                              }
                              if (state.status ==
                                  CreateProfileStatus.loadFailure) {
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
                      ),
                    ],
                  ),
                ),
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
  final _languagesKey = GlobalKey();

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

  Future<void> _pickEditPreviewVideo() async {
    final bloc = context.read<CreateProfileBloc>();
    try {
      final path = await context.read<MediaPicker>().pickVideo();
      if (path != null) bloc.add(CreateProfilePreviewVideoUploaded(path));
    } catch (_) {
      if (mounted) AppSnackbar.error(context, AppStrings.videoPickFailed);
    }
  }

  Future<void> _pickEditProfileVideo() async {
    final bloc = context.read<CreateProfileBloc>();
    try {
      final path = await context.read<MediaPicker>().pickVideo();
      if (path != null) bloc.add(CreateProfileSingleVideoUploaded(path));
    } catch (_) {
      if (mounted) AppSnackbar.error(context, AppStrings.videoPickFailed);
    }
  }

  Future<void> _confirmDeletePreviewVideo() async {
    final bloc = context.read<CreateProfileBloc>();
    final confirmed = await _showDeleteVideoDialog(
      context,
      title: AppStrings.deletePreviewVideoTitle,
      message: AppStrings.deletePreviewVideoMessage,
    );
    if (confirmed && mounted) {
      bloc.add(const CreateProfilePreviewVideoDeleted());
    }
  }

  Future<void> _confirmDeleteProfileVideo(int index) async {
    final bloc = context.read<CreateProfileBloc>();
    final confirmed = await _showDeleteVideoDialog(
      context,
      title: AppStrings.deleteVideoTitle,
      message: AppStrings.deleteVideoMessage(index + 1),
    );
    if (confirmed && mounted) {
      bloc.add(CreateProfileVideoDeleted(index));
    }
  }

  void _playVideo(String url) {
    if (!url.startsWith('http')) {
      AppSnackbar.show(context, AppStrings.previewVideoProcessing);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ReelFullScreenPlayer(url: url)),
    );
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
                buildWhen: (p, c) =>
                    p.avatarPath != c.avatarPath ||
                    p.profile?.avatarUrl != c.profile?.avatarUrl,
                builder: (context, state) => RingAvatar(
                  image: RingAvatar.imageFor(
                    url: state.profile?.avatarUrl ?? widget.initial.avatarUrl,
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
              helper: AppStrings.ageHint,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(2),
              ],
              onChanged: (v) => bloc.add(CreateProfileAgeChanged(v)),
            ),
            BlocBuilder<CreateProfileBloc, CreateProfileState>(
              buildWhen: (p, c) => p.ageError != c.ageError,
              builder: (context, state) => state.ageError == null
                  ? const SizedBox.shrink()
                  : _FieldError(state.ageError!),
            ),
            const SizedBox(height: 22),
            BlocBuilder<CreateProfileBloc, CreateProfileState>(
              buildWhen: (p, c) =>
                  p.profile?.languages != c.profile?.languages ||
                  p.languageError != c.languageError,
              builder: (context, state) {
                final hasError = state.languageError != null;
                return Column(
                  key: _languagesKey,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      AppStrings.languages,
                      style: AppTypography.fieldLabel,
                    ),
                    const SizedBox(height: AppDimensions.sm),
                    Wrap(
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
                                state.profile?.languages.contains(language) ??
                                false,
                            hasError: hasError,
                            onTap: () => bloc.add(
                              CreateProfileLanguageToggled(language),
                            ),
                          ),
                      ],
                    ),
                    if (hasError)
                      _FieldError(
                        state.languageError!,
                        color: AppColors.decline,
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 22),
            LabeledTextField(
              label: AppStrings.aboutYou,
              controller: _about,
              maxLines: 3,
              onChanged: (v) => bloc.add(CreateProfileAboutChanged(v)),
            ),
            // Preview video and the gallery are asked for
            // only once, when the profile is first created.
            if (!widget.isEditing) ...[
              const SizedBox(height: 22),
              // Reel/preview video hidden here; Add Reel lives on the Profile
              // screen.
              // _PreviewVideoSection(onTap: _pickPreviewVideo),
              // const SizedBox(height: 22),
              _GalleryPhotosSection(onAddPhotos: _pickGalleryPhotos),
            ] else ...[
              const SizedBox(height: 22),
              _EditPreviewVideoSection(
                onPick: _pickEditPreviewVideo,
                onDelete: _confirmDeletePreviewVideo,
                onPlay: _playVideo,
              ),
              const SizedBox(height: 22),
              _EditProfileVideosSection(
                onAdd: _pickEditProfileVideo,
                onDelete: _confirmDeleteProfileVideo,
                onPlay: _playVideo,
              ),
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
                        final langMissing = !state.isLanguagesValid;
                        final ageOk = state.isEditing
                            ? (state.ageText.trim().isEmpty || state.isAgeValid)
                            : state.isAgeValid;
                        if (langMissing && ageOk) {
                          final ctx = _languagesKey.currentContext;
                          if (ctx != null && ctx.mounted) {
                            Scrollable.ensureVisible(
                              ctx,
                              alignment: 0.25,
                              duration: const Duration(milliseconds: 250),
                              curve: Curves.easeOutCubic,
                            );
                          }
                        }
                      },
              ),
            ),
            const SizedBox(height: AppDimensions.xxl),
          ],
        ),
      ),
    );
  }
}

Future<bool> _showDeleteVideoDialog(
  BuildContext context, {
  required String title,
  required String message,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 28),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: const BoxDecoration(
                color: AppColors.giftTint,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.delete_outline_rounded,
                color: AppColors.decline,
                size: 26,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppColors.heading,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                height: 1.4,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(ctx).pop(false),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      side: const BorderSide(color: AppColors.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusPill,
                        ),
                      ),
                      foregroundColor: AppColors.textSecondary,
                    ),
                    child: const Text(
                      AppStrings.cancel,
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    key: const Key('confirm-delete-video'),
                    onPressed: () => Navigator.of(ctx).pop(true),
                    style: ElevatedButton.styleFrom(
                      elevation: 0,
                      backgroundColor: AppColors.decline,
                      foregroundColor: AppColors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusPill,
                        ),
                      ),
                    ),
                    child: const Text(
                      AppStrings.delete,
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  return result == true;
}

/// Edit Profile section for the single preview video (`POST` / `DELETE
/// /partners/me/preview-video`).
class _EditPreviewVideoSection extends StatelessWidget {
  const _EditPreviewVideoSection({
    required this.onPick,
    required this.onDelete,
    required this.onPlay,
  });

  final VoidCallback onPick;
  final VoidCallback onDelete;
  final ValueChanged<String> onPlay;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CreateProfileBloc, CreateProfileState>(
      buildWhen: (p, c) =>
          p.previewVideoUrl != c.previewVideoUrl ||
          p.previewVideoStatus != c.previewVideoStatus ||
          p.isUploadingPreviewVideo != c.isUploadingPreviewVideo ||
          p.previewVideoUploadProgress != c.previewVideoUploadProgress ||
          p.isDeletingPreviewVideo != c.isDeletingPreviewVideo,
      builder: (context, state) {
        final hasVideo = state.hasPreviewVideoUrl;
        final busy =
            state.isUploadingPreviewVideo || state.isDeletingPreviewVideo;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SectionHeader(
              label: AppStrings.previewVideo,
              count: hasVideo ? '1/1' : '0/1',
            ),
            const SizedBox(height: 4),
            Text(AppStrings.previewVideoCardHint, style: AppTypography.caption),
            const SizedBox(height: AppDimensions.sm),
            if (!hasVideo && !state.isUploadingPreviewVideo)
              PressableScale(
                key: const Key('edit-preview-video-add'),
                onTap: busy ? null : onPick,
                scale: 0.98,
                child: DashedBorderBox(
                  color: AppColors.dashedBorder,
                  background: AppColors.requestCardBg,
                  radius: AppDimensions.radiusMd,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 15,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: const BoxDecoration(
                            gradient: AppColors.purpleButtonGradient,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.videocam_rounded,
                            size: 20,
                            color: AppColors.white,
                          ),
                        ),
                        const SizedBox(width: 13),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppStrings.addPreviewVideo,
                                style: AppTypography.rowTitle.copyWith(
                                  fontSize: 14,
                                  color: AppColors.purpleDeep,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                AppStrings.tapToUploadVideo,
                                style: AppTypography.caption,
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.add_rounded,
                          color: AppColors.purpleBright,
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              Container(
                key: const Key('edit-preview-video-card'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                  border: Border.all(color: AppColors.border),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.purpleBright.withValues(alpha: 0.08),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        PressableScale(
                          onTap: (!hasVideo || busy)
                              ? null
                              : () => onPlay(state.previewVideoUrl!),
                          scale: 0.96,
                          child: Container(
                            width: 60,
                            height: 60,
                            decoration: BoxDecoration(
                              gradient: AppColors.remoteTileGradient,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Center(
                              child: busy
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: AppColors.white,
                                      ),
                                    )
                                  : Container(
                                      width: 30,
                                      height: 30,
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(
                                          alpha: 0.35,
                                        ),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.play_arrow_rounded,
                                        color: AppColors.white,
                                        size: 20,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppStrings.previewVideo,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.heading,
                                ),
                              ),
                              const SizedBox(height: 4),
                              _VideoStatusBadge(
                                status: state.isUploadingPreviewVideo
                                    ? 'UPLOADING'
                                    : state.previewVideoStatus,
                              ),
                              if (!busy && hasVideo) ...[
                                const SizedBox(height: 4),
                                const Text(
                                  AppStrings.tapToPreviewVideo,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (!busy) ...[
                          PressableScale(
                            key: const Key('edit-preview-video-replace'),
                            onTap: onPick,
                            scale: 0.92,
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: const BoxDecoration(
                                color: AppColors.iconTint,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.swap_horiz_rounded,
                                size: 18,
                                color: AppColors.purpleMid,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          PressableScale(
                            key: const Key('edit-preview-video-delete'),
                            onTap: onDelete,
                            scale: 0.92,
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: const BoxDecoration(
                                color: AppColors.giftTint,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                                color: AppColors.decline,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (state.isUploadingPreviewVideo) ...[
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: state.previewVideoUploadProgress,
                          minHeight: 5,
                          backgroundColor: AppColors.iconTint,
                          color: AppColors.purpleBright,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _VideoStatusBadge extends StatelessWidget {
  const _VideoStatusBadge({this.status});

  final String? status;

  @override
  Widget build(BuildContext context) {
    final normalized = status?.toUpperCase() ?? 'READY';
    final (label, bg, fg) = switch (normalized) {
      'FAILED' => (
        AppStrings.previewVideoFailedBadge,
        AppColors.giftTint,
        AppColors.decline,
      ),
      'PROCESSING' => (
        AppStrings.previewVideoProcessing,
        AppColors.iconTint,
        AppColors.purpleMid,
      ),
      'UPLOADING' => (
        AppStrings.uploadingVideo,
        AppColors.iconTint,
        AppColors.purpleMid,
      ),
      _ => (
        AppStrings.previewVideoReady,
        AppColors.successTint,
        AppColors.success,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}

/// Edit Profile section for profile videos (`GET` / `POST` / `DELETE
/// /partners/me/videos/{index}` with 0-based indices).
class _EditProfileVideosSection extends StatelessWidget {
  const _EditProfileVideosSection({
    required this.onAdd,
    required this.onDelete,
    required this.onPlay,
  });

  final VoidCallback onAdd;
  final ValueChanged<int> onDelete;
  final ValueChanged<String> onPlay;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CreateProfileBloc, CreateProfileState>(
      buildWhen: (p, c) =>
          p.profileVideos != c.profileVideos ||
          p.isLoadingVideos != c.isLoadingVideos ||
          p.videosLoadError != c.videosLoadError ||
          p.isUploadingVideo != c.isUploadingVideo ||
          p.videoUploadProgress != c.videoUploadProgress ||
          p.deletingVideoIndex != c.deletingVideoIndex,
      builder: (context, state) {
        final videos = state.profileVideos;
        final bloc = context.read<CreateProfileBloc>();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SectionHeader(
              label: AppStrings.profileVideos,
              count: '${videos.length}',
            ),
            const SizedBox(height: 4),
            Text(AppStrings.editProfileVideosHint, style: AppTypography.caption),
            const SizedBox(height: AppDimensions.sm),
            if (state.isLoadingVideos && videos.isEmpty)
              AppShimmer(
                child: Row(
                  children: [
                    for (var i = 0; i < 3; i++) ...[
                      const ShimmerBox(width: 92, height: 112, radius: 14),
                      if (i != 2) const SizedBox(width: 10),
                    ],
                  ],
                ),
              )
            else if (state.videosLoadError != null && videos.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      size: 18,
                      color: AppColors.decline,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        state.videosLoadError ?? AppStrings.videosLoadFailed,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          bloc.add(const CreateProfileVideosReloadRequested()),
                      child: const Text(
                        AppStrings.retry,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.purpleMid,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              Wrap(
                spacing: 10,
                runSpacing: 12,
                children: [
                  for (var i = 0; i < videos.length; i++)
                    _ProfileVideoTile(
                      index: i,
                      media: videos[i],
                      isDeleting: state.deletingVideoIndex == i,
                      disabled:
                          state.deletingVideoIndex != null ||
                          state.isUploadingVideo,
                      onPlay: () => onPlay(videos[i].url),
                      onDelete: () => onDelete(i),
                    ),
                  PressableScale(
                    key: const Key('edit-profile-video-add'),
                    onTap:
                        (state.isUploadingVideo ||
                            state.deletingVideoIndex != null)
                        ? null
                        : onAdd,
                    scale: 0.96,
                    child: DashedBorderBox(
                      color: AppColors.dashedBorder,
                      background: AppColors.requestCardBg,
                      radius: 14,
                      child: SizedBox(
                        width: 92,
                        height: 112,
                        child: state.isUploadingVideo
                            ? Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: CircularProgressIndicator(
                                      value: state.videoUploadProgress,
                                      strokeWidth: 2.4,
                                      color: AppColors.purpleBright,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    state.videoUploadProgress != null
                                        ? '${(state.videoUploadProgress! * 100).round()}%'
                                        : '…',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.purpleMid,
                                    ),
                                  ),
                                ],
                              )
                            : const Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.video_call_outlined,
                                    size: 28,
                                    color: AppColors.purpleBright,
                                  ),
                                  SizedBox(height: 6),
                                  Text(
                                    AppStrings.addVideo,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.purpleMid,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        );
      },
    );
  }
}

class _ProfileVideoTile extends StatelessWidget {
  const _ProfileVideoTile({
    required this.index,
    required this.media,
    required this.isDeleting,
    required this.disabled,
    required this.onPlay,
    required this.onDelete,
  });

  final int index;
  final PartnerMedia media;
  final bool isDeleting;
  final bool disabled;
  final VoidCallback onPlay;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final thumb = media.thumbnailUrl;
    return SizedBox(
      width: 92,
      height: 112,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          PressableScale(
            key: ValueKey('profile-video-tile-$index'),
            onTap: disabled ? null : onPlay,
            scale: 0.96,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Container(
                width: 92,
                height: 112,
                decoration: const BoxDecoration(
                  gradient: AppColors.remoteTileGradient,
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (thumb != null && thumb.isNotEmpty)
                      Image.network(
                        thumb,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.25),
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.35),
                          ],
                        ),
                      ),
                    ),
                    Center(
                      child: isDeleting
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: AppColors.white,
                              ),
                            )
                          : Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.38),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AppColors.white.withValues(alpha: 0.8),
                                  width: 1.2,
                                ),
                              ),
                              child: const Icon(
                                Icons.play_arrow_rounded,
                                size: 22,
                                color: AppColors.white,
                              ),
                            ),
                    ),
                    Positioned(
                      left: 6,
                      bottom: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '#${index + 1}',
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: AppColors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (!isDeleting)
            Positioned(
              top: -6,
              right: -6,
              child: PressableScale(
                key: ValueKey('delete-profile-video-$index'),
                onTap: disabled ? null : onDelete,
                scale: 0.9,
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: AppColors.decline,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.white, width: 1.6),
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    size: 14,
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
  const _FieldError(this.message, {this.color = AppColors.pinkLight});

  final String message;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 7, left: 4),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, size: 14, color: color),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: color,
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
                              : AppStrings.tapToUploadVideo,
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
    this.hasError = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool hasError;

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
                : hasError
                ? AppColors.decline.withValues(alpha: 0.7)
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
