import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_images.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/mitra_logo.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/state_views.dart';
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
            Navigator.of(context)
                .pushNamed(AppRoutes.otp, arguments: state.email.trim());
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

  void _submit(BuildContext context) {
    FocusScope.of(context).unfocus();
    context.read<LoginBloc>().add(const LoginSubmitted());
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
              buildWhen: (p, c) => p.validationMessage != c.validationMessage,
              builder: (context, state) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _EmailField(
                    controller: _controller,
                    hasError: state.validationMessage != null,
                    onChanged: (v) =>
                        context.read<LoginBloc>().add(LoginEmailChanged(v)),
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
              key: const Key('email-error'),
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

class _EmailField extends StatelessWidget {
  const _EmailField({
    required this.controller,
    required this.hasError,
    required this.onChanged,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final bool hasError;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 16),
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
          const Icon(
            Icons.mail_outline_rounded,
            size: 18,
            color: AppColors.textSecondary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              key: const Key('email-field'),
              controller: controller,
              onChanged: onChanged,
              onSubmitted: (_) => onSubmitted(),
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.email],
              style: const TextStyle(
                fontSize: 13.5,
                color: AppColors.textPrimary,
              ),
              decoration: const InputDecoration(
                hintText: AppStrings.emailHint,
                hintStyle: TextStyle(fontSize: 13.5, color: AppColors.offline),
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
