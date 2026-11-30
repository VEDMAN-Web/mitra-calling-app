import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/media/image_picker_service.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/back_header.dart';
import '../../../core/widgets/fade_slide_in.dart';
import '../../../core/widgets/network_image_fallback.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../data/models/guest_user_model.dart';
import '../../../data/repositories/profile_repository.dart';
import '../bloc/edit_profile_bloc.dart';

class EditProfileScreen extends StatelessWidget {
  const EditProfileScreen({super.key, required this.user});

  final GuestUserModel user;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) => EditProfileBloc(
        repository: ctx.read<ProfileRepository>(),
        imagePicker: ctx.read<ImagePickerService>(),
      ),
      child: _EditProfileView(user: user),
    );
  }
}

class _EditProfileView extends StatefulWidget {
  const _EditProfileView({required this.user});

  final GuestUserModel user;

  @override
  State<_EditProfileView> createState() => _EditProfileViewState();
}

class _EditProfileViewState extends State<_EditProfileView> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(
    text: widget.user.name,
  );
  late final TextEditingController _age = TextEditingController(
    text: widget.user.age?.toString() ?? '',
  );

  @override
  void dispose() {
    _name.dispose();
    _age.dispose();
    super.dispose();
  }

  String? _validateName(String? v) {
    final value = v?.trim() ?? '';
    if (value.isEmpty) return AppStrings.nameRequired;
    if (value.length > 40) return AppStrings.nameTooLong;
    return null;
  }

  String? _validateAge(String? v) {
    final value = v?.trim() ?? '';
    if (value.isEmpty) return null; // age is optional
    final age = int.tryParse(value);
    if (age == null || age < 18 || age > 99) return AppStrings.ageInvalid;
    return null;
  }

  void _save(BuildContext context) {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    context.read<EditProfileBloc>().add(
      EditProfileSubmitted(
        name: _name.text.trim(),
        age: int.tryParse(_age.text.trim()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<EditProfileBloc, EditProfileState>(
      listener: (context, state) {
        if (state.status == EditProfileStatus.success) {
          Navigator.of(context).pop(state.updatedUser);
        } else if (state.errorMessage != null) {
          AppToast.show(
            context,
            message: state.errorMessage!,
            icon: Icons.error_outline_rounded,
            bottomInset: MediaQuery.of(context).viewInsets.bottom + 24,
          );
        }
      },
      listenWhen: (a, b) =>
          a.status != b.status ||
          (b.errorMessage != null && a.errorId != b.errorId),
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: Column(
          children: [
            const BackHeader(
              title: AppStrings.editProfileTitle,
              backKey: ValueKey('edit-back'),
            ),
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.pagePadding,
                  AppDimensions.xl,
                  AppDimensions.pagePadding,
                  AppDimensions.xxl,
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      FadeSlideIn(child: _PhotoPicker(user: widget.user)),
                      const SizedBox(height: AppDimensions.xxl),
                      FadeSlideIn(
                        delay: const Duration(milliseconds: 100),
                        child: _FormCard(
                          name: _name,
                          age: _age,
                          validateName: _validateName,
                          validateAge: _validateAge,
                        ),
                      ),
                      const SizedBox(height: AppDimensions.xxl),
                      FadeSlideIn(
                        delay: const Duration(milliseconds: 180),
                        child: BlocBuilder<EditProfileBloc, EditProfileState>(
                          buildWhen: (a, b) => a.isSaving != b.isSaving,
                          builder: (context, state) => PrimaryButton(
                            key: const ValueKey('save-profile'),
                            label: AppStrings.saveChanges,
                            isLoading: state.isSaving,
                            onPressed: state.isSaving
                                ? null
                                : () => _save(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PhotoPicker extends StatelessWidget {
  const _PhotoPicker({required this.user});

  final GuestUserModel user;

  static const double _size = 124;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        BlocBuilder<EditProfileBloc, EditProfileState>(
          buildWhen: (a, b) => a.pickedImagePath != b.pickedImagePath,
          builder: (context, state) {
            final picked = state.pickedImagePath;
            return GestureDetector(
              key: const ValueKey('pick-photo'),
              onTap: () => context.read<EditProfileBloc>().add(
                const EditProfilePhotoPressed(),
              ),
              child: SizedBox(
                width: _size + 8,
                height: _size + 8,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: _size,
                      height: _size,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFFF1B6EE), Color(0xFFB9A5F0)],
                        ),
                        borderRadius: BorderRadius.circular(40),
                        border: Border.all(color: Colors.white, width: 4),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.purpleMid.withValues(alpha: 0.2),
                            blurRadius: 16,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: picked != null
                          ? Image.file(
                              File(picked),
                              key: const ValueKey('picked-photo'),
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const _Emoji(),
                            )
                          : user.displayImageUrl != null
                          ? NetworkImageFallback(url: user.displayImageUrl)
                          : const _Emoji(),
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          gradient: AppColors.buttonGradient,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                        ),
                        child: const Icon(
                          Icons.photo_camera_rounded,
                          size: 18,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: AppDimensions.md),
        const Text(AppStrings.changePhoto, style: AppTypography.caption),
      ],
    );
  }
}

class _Emoji extends StatelessWidget {
  const _Emoji();

  @override
  Widget build(BuildContext context) =>
      const Center(child: Text('🙂', style: TextStyle(fontSize: 56)));
}

class _FormCard extends StatelessWidget {
  const _FormCard({
    required this.name,
    required this.age,
    required this.validateName,
    required this.validateAge,
  });

  final TextEditingController name;
  final TextEditingController age;
  final FormFieldValidator<String> validateName;
  final FormFieldValidator<String> validateAge;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppDimensions.lg),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.purpleMid.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          TextFormField(
            key: const ValueKey('field-name'),
            controller: name,
            validator: validateName,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.words,
            maxLength: 40,
            decoration: _decoration(
              AppStrings.nameLabel,
              Icons.person_outline_rounded,
            ),
          ),
          const SizedBox(height: AppDimensions.sm),
          TextFormField(
            key: const ValueKey('field-age'),
            controller: age,
            validator: validateAge,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(2),
            ],
            decoration: _decoration(AppStrings.ageLabel, Icons.cake_outlined),
          ),
        ],
      ),
    );
  }

  InputDecoration _decoration(String label, IconData icon) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
      borderSide: BorderSide(color: c, width: w),
    );
    return InputDecoration(
      labelText: label,
      counterText: '',
      prefixIcon: Icon(icon, size: 20, color: AppColors.purpleBright),
      filled: true,
      fillColor: AppColors.background,
      enabledBorder: border(AppColors.border),
      focusedBorder: border(AppColors.purpleBright, 1.5),
      errorBorder: border(AppColors.pinkDeep),
      focusedErrorBorder: border(AppColors.pinkDeep, 1.5),
    );
  }
}
