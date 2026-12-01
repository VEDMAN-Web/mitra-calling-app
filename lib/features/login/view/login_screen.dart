import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_images.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/mitra_logo.dart';
import '../../../core/widgets/outline_pill_button.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/models/country_code.dart';
import '../../../data/repositories/auth_repository.dart';
import '../bloc/login_bloc.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  static const Color _base = Color(0xFF5E1B8C);

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) => LoginBloc(repository: ctx.read<AuthRepository>()),
      child: BlocListener<LoginBloc, LoginState>(
        listenWhen: (p, c) => p.status != c.status,
        listener: (context, state) {
          if (state.status == LoginStatus.success) {
            // Full number in E.164, e.g. "+919876543210".
            Navigator.of(context)
                .pushNamed(AppRoutes.otp, arguments: state.phone);
          } else if (state.status == LoginStatus.failure &&
              state.error != null) {
            AppSnackbar.error(context, state.error!);
          }
        },
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: Scaffold(
            backgroundColor: _base,
            body: LayoutBuilder(
              builder: (context, c) => Stack(
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    height: c.maxHeight * 0.7,
                    child: const _Collage(base: _base),
                  ),
                  const SafeArea(child: _LoginContent()),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Four tilted partner photos fading into the purple background.
class _Collage extends StatelessWidget {
  const _Collage({required this.base});

  final Color base;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          OverflowBox(
            maxWidth: double.infinity,
            maxHeight: double.infinity,
            child: Builder(
              builder: (context) {
                final size = MediaQuery.sizeOf(context);
                final tileW = size.width * 0.47;
                final tileH = size.height * 0.34;
                Widget tile(String asset) => Container(
                  width: tileW,
                  height: tileH,
                  margin: const EdgeInsets.all(8),
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Image.asset(asset, fit: BoxFit.cover),
                );
                return Transform.rotate(
                  angle: -0.07,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          tile(AppImages.loginTile1),
                          tile(AppImages.loginTile2),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          tile(AppImages.loginTile3),
                          tile(AppImages.loginTile4),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          // Purple wash + fade into the form area.
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  AppColors.purpleBright.withValues(alpha: 0.12),
                  AppColors.purpleBright.withValues(alpha: 0.2),
                  base.withValues(alpha: 0.75),
                  base,
                ],
                stops: const [0, 0.55, 0.85, 1],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoginContent extends StatefulWidget {
  const _LoginContent();

  @override
  State<_LoginContent> createState() => _LoginContentState();
}

class _LoginContentState extends State<_LoginContent> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pickCountry(BuildContext context, CountryCode current) async {
    final bloc = context.read<LoginBloc>();
    final picked = await showModalBottomSheet<CountryCode>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppDimensions.radiusLg),
        ),
      ),
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: AppDimensions.md),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Text(
                AppStrings.selectCountry,
                style: AppTypography.sectionTitle,
              ),
            ),
            for (final country in CountryCode.all)
              ListTile(
                leading: Text(
                  country.flag,
                  style: const TextStyle(fontSize: 22),
                ),
                title: Text(country.name),
                trailing: Text(
                  country.dialCode,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.purpleBright,
                  ),
                ),
                selected: country == current,
                onTap: () => Navigator.of(context).pop(country),
              ),
          ],
        ),
      ),
    );
    if (picked == null || picked == current) return;
    // Re-fit what was typed to the new country's length and grouping.
    final digits = CountryCode.digitsOf(_controller.text);
    final kept = digits.length > picked.length
        ? digits.substring(0, picked.length)
        : digits;
    final text = picked.format(kept);
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    bloc
      ..add(LoginCountryChanged(picked))
      ..add(LoginMobileChanged(kept));
  }

  void _submit(BuildContext context) {
    FocusScope.of(context).unfocus();
    context.read<LoginBloc>().add(const LoginQuickSubmitted());
  }

  @override
  Widget build(BuildContext context) {
    final white85 = Colors.white.withValues(alpha: 0.85);
    return ContentWidth(
      child: FillScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          children: [
            const Spacer(flex: 23),
            const MitraLogo(fontSize: 46),
            const SizedBox(height: 10),
            const PartnerBadge(fontSize: 12),
            const Spacer(flex: 20),
            const SizedBox(height: 24),
            const Text(
              AppStrings.loginTitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: AppColors.white,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              AppStrings.loginSubtitle,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: white85),
            ),
            const SizedBox(height: 20),
            BlocBuilder<LoginBloc, LoginState>(
              buildWhen: (p, c) =>
                  p.country != c.country ||
                  p.validationMessage != c.validationMessage,
              builder: (context, state) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _MobileField(
                    controller: _controller,
                    country: state.country,
                    hasError: state.validationMessage != null,
                    onCountryTap: () => _pickCountry(context, state.country),
                    onChanged: (v) =>
                        context.read<LoginBloc>().add(LoginMobileChanged(v)),
                    onSubmitted: () => _submit(context),
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 180),
                    alignment: Alignment.topCenter,
                    child: state.validationMessage == null
                        ? const SizedBox(width: double.infinity)
                        : _ValidationMessage(state.validationMessage!),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 13),
            BlocBuilder<LoginBloc, LoginState>(
              buildWhen: (p, c) =>
                  p.status != c.status || p.isValid != c.isValid,
              builder: (context, state) => PrimaryButton(
                label: AppStrings.continueLabel,
                showArrow: true,
                isLoading: state.status == LoginStatus.submitting,
                onPressed: state.isValid ? () => _submit(context) : null,
              ),
            ),
            const SizedBox(height: 12),
            Text(AppStrings.or, style: TextStyle(fontSize: 12, color: white85)),
            const SizedBox(height: 12),
            OutlinePillButton(
              label: AppStrings.continueWithGoogle,
              onPressed: () =>
                  context.read<LoginBloc>().add(const LoginGoogleSubmitted()),
            ),
            const SizedBox(height: 22),
            Text(
              AppStrings.loginFooter,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10,
                color: Colors.white.withValues(alpha: 0.75),
              ),
            ),
            const SizedBox(height: AppDimensions.lg),
          ],
        ),
      ),
    );
  }
}

class _ValidationMessage extends StatelessWidget {
  const _ValidationMessage(this.message);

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
              key: const Key('mobile-error'),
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

class _MobileField extends StatelessWidget {
  const _MobileField({
    required this.controller,
    required this.country,
    required this.hasError,
    required this.onCountryTap,
    required this.onChanged,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final CountryCode country;
  final bool hasError;
  final VoidCallback onCountryTap;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      height: 46,
      padding: const EdgeInsets.only(right: 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
        border: Border.all(
          color: hasError ? AppColors.pinkDeep : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          PressableScale(
            key: const Key('country-picker'),
            onTap: onCountryTap,
            child: Padding(
              padding: const EdgeInsets.only(left: 14, right: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(country.flag, style: const TextStyle(fontSize: 14)),
                  const SizedBox(width: 6),
                  Text(
                    country.dialCode,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const Icon(
                    Icons.arrow_drop_down_rounded,
                    size: 20,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
          Container(width: 1, height: 22, color: AppColors.divider),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              key: const Key('mobile-field'),
              controller: controller,
              onChanged: onChanged,
              onSubmitted: (_) => onSubmitted(),
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.telephoneNumberNational],
              inputFormatters: [PhoneNumberFormatter(country)],
              style: const TextStyle(
                fontSize: 13,
                letterSpacing: 0.4,
                color: AppColors.textPrimary,
              ),
              decoration: const InputDecoration(
                hintText: AppStrings.mobileHint,
                hintStyle: TextStyle(fontSize: 13, color: AppColors.offline),
                border: InputBorder.none,
                isDense: true,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Keeps digits only (dropping a pasted country code), caps the length for
/// the country and groups the digits for readability: "98765 43210".
class PhoneNumberFormatter extends TextInputFormatter {
  PhoneNumberFormatter(this.country);

  final CountryCode country;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = newValue.text;
    var digits = CountryCode.digitsOf(raw);
    final dial = CountryCode.digitsOf(country.dialCode);
    // A pasted "+91 98765 43210" keeps only the national part.
    if (raw.trimLeft().startsWith('+') && digits.startsWith(dial)) {
      digits = digits.substring(dial.length);
    }
    if (digits.length > country.length) {
      digits = digits.substring(0, country.length);
    }
    // Keep the cursor after the same number of digits.
    final cursor = newValue.selection.baseOffset.clamp(0, raw.length);
    final atEnd = cursor == raw.length;
    final before = atEnd
        ? digits.length
        : CountryCode.digitsOf(raw.substring(0, cursor)).length
              .clamp(0, digits.length);
    final text = country.format(digits);
    var offset = 0;
    var seen = 0;
    while (offset < text.length && seen < before) {
      if (text[offset] != ' ') seen++;
      offset++;
    }
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: offset),
    );
  }
}
