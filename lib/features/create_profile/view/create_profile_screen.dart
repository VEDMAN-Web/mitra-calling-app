import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/app_router.dart';
import '../../../core/services/media_picker.dart';
import '../../../core/widgets/avatars.dart';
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
      create: (ctx) =>
          CreateProfileBloc(repository: ctx.read<PartnerRepository>())
            ..add(const CreateProfileStarted()),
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
              readOnly: true,
              helper: AppStrings.ageHint,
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
                onPressed: state.canSubmit
                    ? () {
                        FocusScope.of(context).unfocus();
                        bloc.add(const CreateProfileSubmitted());
                      }
                    : null,
              ),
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
