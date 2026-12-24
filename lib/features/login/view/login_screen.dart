import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/config/force_update_service.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_images.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/animated_gradient_button.dart';
import '../../../core/widgets/fade_slide_in.dart';
import '../../../core/widgets/mitra_logo.dart';
import '../../../core/widgets/outline_pill_button.dart';
import '../../../data/repositories/auth_repository.dart';
import '../bloc/login_bloc.dart';
import 'agreement_dialog.dart';

/// Corner radius of the Quick Login and More login options buttons.
const double _buttonRadius = 14;

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) => LoginBloc(authRepository: ctx.read<AuthRepository>()),
      child: BlocListener<LoginBloc, LoginState>(
        listenWhen: (previous, current) => previous.status != current.status,
        listener: (context, state) async {
          final bloc = context.read<LoginBloc>();
          if (state.status == LoginStatus.needsAgreement) {
            final agreed = await showAgreementDialog(context);
            if (!context.mounted) return;
            bloc.add(agreed ? const TermsAccepted() : const TermsDeclined());
          } else if (state.status == LoginStatus.success) {
            Navigator.of(context).pushReplacementNamed(AppRoutes.home);
          } else if (state.status == LoginStatus.failure) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(state.errorMessage ?? AppStrings.loginFailed),
                  behavior: SnackBarBehavior.floating,
                ),
              );
          } else if (state.status == LoginStatus.moreOptions) {
            // Login with email (OTP). The terms checkbox carries over; the
            // button works again straight away.
            bloc.add(const MoreOptionsHandled());
            Navigator.of(context)
                .pushNamed(AppRoutes.emailLogin, arguments: state.agreed);
          }
        },
        child: const _ForceUpdateLoginCheck(child: _LoginView()),
      ),
    );
  }
}

class _ForceUpdateLoginCheck extends StatefulWidget {
  const _ForceUpdateLoginCheck({required this.child});

  final Widget child;

  @override
  State<_ForceUpdateLoginCheck> createState() => _ForceUpdateLoginCheckState();
}

class _ForceUpdateLoginCheckState extends State<_ForceUpdateLoginCheck> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ForceUpdateService.instance.checkAndShow(context);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _LoginView extends StatelessWidget {
  const _LoginView();

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<LoginBloc>();
    final size = MediaQuery.sizeOf(context);

    return Scaffold(
      backgroundColor: AppColors.purpleMid,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Full-screen photo background, covering the whole screen.
          Image.asset(
            AppImages.loginBackground,
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            // Decode at screen size instead of the full image size.
            cacheWidth: (size.width * MediaQuery.devicePixelRatioOf(context))
                .round(),
          ),
          // Dark purple overlay: depth, and keeps the logo and the bottom
          // panel clearly readable on top of the photos.
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  AppColors.purpleDeep.withValues(alpha: 0.35),
                  AppColors.purpleDeep.withValues(alpha: 0.66),
                  AppColors.purpleDeep.withValues(alpha: 0.92),
                ],
                stops: const [0, 0.5, 1],
              ),
            ),
          ),
          // Centered on the whole screen (both axes), not inside the column.
          const Positioned.fill(
            child: Center(
              child: FadeSlideIn(
                child: MitraLogo(fontSize: 46, name: AppStrings.loginAppName),
              ),
            ),
          ),
          // Bottom panel: Quick Login, More login options and the terms
          // checkbox, on a deep-purple surface with rounded top corners.
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF4A1A82), AppColors.purpleDeep],
                ),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(AppDimensions.radiusXl),
                ),
                border: Border(
                  top: BorderSide(color: Colors.white.withValues(alpha: 0.18)),
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.purpleDeep.withValues(alpha: 0.45),
                    blurRadius: 24,
                    offset: const Offset(0, -6),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppDimensions.xxl + 4,
                    AppDimensions.xxl + 4,
                    AppDimensions.xxl + 4,
                    AppDimensions.lg,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FadeSlideIn(
                        delay: const Duration(milliseconds: 240),
                        child: BlocBuilder<LoginBloc, LoginState>(
                          buildWhen: (a, b) => a.isLoading != b.isLoading,
                          builder: (context, state) => AnimatedGradientButton(
                            label: AppStrings.quickLogin,
                            height: OutlinePillButton.height,
                            borderRadius: _buttonRadius,
                            labelStyle: AppTypography.button.copyWith(
                              fontSize: 20,
                            ),
                            isLoading: state.isLoading,
                            onPressed: () =>
                                bloc.add(const QuickLoginPressed()),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppDimensions.md),
                      FadeSlideIn(
                        delay: const Duration(milliseconds: 320),
                        child: OutlinePillButton(
                          label: AppStrings.moreLoginOptions,
                          borderRadius: _buttonRadius,
                          onPressed: () => bloc.add(const MoreOptionsPressed()),
                        ),
                      ),
                      const SizedBox(height: AppDimensions.lg + 4),
                      const FadeSlideIn(
                        delay: Duration(milliseconds: 380),
                        child: _TermsCheckbox(),
                      ),
                      const SizedBox(height: AppDimensions.md),
                      Text(
                        AppStrings.consentNote,
                        style: AppTypography.captionSmall.copyWith(
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                      const SizedBox(height: AppDimensions.md),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TermsCheckbox extends StatelessWidget {
  const _TermsCheckbox();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<LoginBloc, LoginState>(
      buildWhen: (a, b) => a.agreed != b.agreed,
      builder: (context, state) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => context.read<LoginBloc>().add(TermsToggled(!state.agreed)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: Checkbox(
                value: state.agreed,
                onChanged: (v) =>
                    context.read<LoginBloc>().add(TermsToggled(v ?? false)),
                activeColor: AppColors.pinkDeep,
                checkColor: Colors.white,
                side: BorderSide(
                  color: Colors.white.withValues(alpha: 0.9),
                  width: 1.5,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ),
            const SizedBox(width: AppDimensions.sm),
            Flexible(
              child: Text(
                AppStrings.termsCheckbox,
                style: AppTypography.caption.copyWith(color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
