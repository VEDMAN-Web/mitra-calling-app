import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/config/force_update_service.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/animated_gradient_button.dart';
import '../../../core/widgets/fade_slide_in.dart';
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/mitra_logo.dart';
import '../../../core/widgets/outline_pill_button.dart';
import '../../../data/repositories/auth_repository.dart';
import '../bloc/login_bloc.dart';
import '../../home/view/exit_app_dialog.dart';
import 'agreement_dialog.dart';
import 'login_art.dart';

/// Corner radius of the Quick Login and More login options buttons.
const double _buttonRadius = 19;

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
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) showExitAppDialog(context);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: Scaffold(
        body: SoftBackdrop(
          sideLight: const Color(0xFFD3BEFF),
          child: SafeArea(
            child: Column(
              children: [
                // The logo and artwork take the space the panel leaves (and
                // shrink on a short screen).
                const Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(height: AppDimensions.lg),
                        FadeSlideIn(
                          child: MitraLogo(
                            fontSize: 30,
                            color: AppColors.heading,
                          ),
                        ),
                        SizedBox(height: AppDimensions.xxl),
                        LoginArt(),
                        SizedBox(height: AppDimensions.lg),
                      ],
                    ),
                  ),
                ),
                // Bottom panel: Quick Login, More login options and the terms
                // checkbox.
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(
                      AppDimensions.xl,
                      AppDimensions.xxl,
                      AppDimensions.xl,
                      AppDimensions.lg,
                    ),
                    decoration: Glass.card(radius: AppDimensions.radiusXl),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 160),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              AppStrings.loginHeadline,
                              textAlign: TextAlign.center,
                              style: AppTypography.screenTitle.copyWith(
                                height: 1.22,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppDimensions.lg),
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 240),
                          child: BlocBuilder<LoginBloc, LoginState>(
                            buildWhen: (a, b) => a.isLoading != b.isLoading,
                            builder: (context, state) => AnimatedGradientButton(
                              label: AppStrings.quickLogin,
                              height: OutlinePillButton.height,
                              borderRadius: _buttonRadius,
                              labelStyle: AppTypography.button.copyWith(
                                fontSize: 18,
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
                            onPressed: () =>
                                bloc.add(const MoreOptionsPressed()),
                          ),
                        ),
                        const SizedBox(height: AppDimensions.lg),
                        const FadeSlideIn(
                          delay: Duration(milliseconds: 380),
                          child: _TermsCheckbox(),
                        ),
                        const SizedBox(height: AppDimensions.md),
                        Text(
                          AppStrings.consentNote,
                          style: AppTypography.captionSmall,
                        ),
                      ],
                    ),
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
                side: const BorderSide(
                  color: AppColors.textSecondary,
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
                style: AppTypography.caption.copyWith(
                  fontSize: 13,
                  color: AppColors.heading,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
