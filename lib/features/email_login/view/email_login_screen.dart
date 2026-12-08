import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/animated_gradient_button.dart';
import '../../../core/widgets/outline_pill_button.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../email_otp/view/email_otp_screen.dart';
import '../../login/view/agreement_dialog.dart';
import '../../login/view/auth_panel_scaffold.dart';
import '../bloc/email_login_bloc.dart';

/// Login with email, step 1: the address, then "Send OTP". The OTP screen
/// opens only after the API says the code was sent.
class EmailLoginScreen extends StatelessWidget {
  const EmailLoginScreen({super.key, this.agreed = false});

  /// The terms were already ticked on Login.
  final bool agreed;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) => EmailLoginBloc(
        authRepository: ctx.read<AuthRepository>(),
        agreed: agreed,
      ),
      child: BlocListener<EmailLoginBloc, EmailLoginState>(
        listenWhen: (a, b) => a.status != b.status,
        listener: (context, state) async {
          final bloc = context.read<EmailLoginBloc>();
          switch (state.status) {
            case EmailLoginStatus.needsAgreement:
              final ok = await showAgreementDialog(context);
              if (!context.mounted) return;
              bloc.add(
                ok ? const EmailTermsAccepted() : const EmailTermsDeclined(),
              );
            case EmailLoginStatus.sent:
              final email = state.email.trim();
              // Back on this screen, Send OTP works again.
              bloc.add(const EmailOtpSentHandled());
              Navigator.of(context).pushNamed(
                AppRoutes.emailOtp,
                arguments: EmailOtpArgs(
                  email: email,
                  expiresInMinutes: state.expiresInMinutes,
                ),
              );
            case EmailLoginStatus.failure:
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    content: Text(
                      state.errorMessage ?? AppStrings.somethingWentWrong,
                    ),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
            case EmailLoginStatus.initial:
            case EmailLoginStatus.sending:
              break;
          }
        },
        child: const _EmailLoginView(),
      ),
    );
  }
}

class _EmailLoginView extends StatelessWidget {
  const _EmailLoginView();

  @override
  Widget build(BuildContext context) {
    return AuthPanelScaffold(
      title: AppStrings.emailLoginTitle,
      subtitle: AppStrings.emailLoginSubtitle,
      child: BlocBuilder<EmailLoginBloc, EmailLoginState>(
        buildWhen: (a, b) =>
            a.validationError != b.validationError ||
            a.isSending != b.isSending,
        builder: (context, state) {
          final bloc = context.read<EmailLoginBloc>();
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const ValueKey('email-field'),
                enabled: !state.isSending,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.send,
                autofillHints: const [AutofillHints.email],
                autocorrect: false,
                enableSuggestions: false,
                inputFormatters: [
                  FilteringTextInputFormatter.deny(RegExp(r'\s')),
                ],
                style: AppTypography.body.copyWith(color: Colors.white),
                cursorColor: AppColors.pinkLight,
                onChanged: (v) => bloc.add(EmailChanged(v)),
                onSubmitted: (_) => bloc.add(const SendOtpPressed()),
                decoration: InputDecoration(
                  hintText: AppStrings.emailHint,
                  hintStyle: AppTypography.body.copyWith(
                    color: Colors.white.withValues(alpha: 0.5),
                  ),
                  labelText: AppStrings.emailLabel,
                  labelStyle: AppTypography.caption.copyWith(
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                  prefixIcon: Icon(
                    Icons.mail_outline_rounded,
                    color: Colors.white.withValues(alpha: 0.8),
                  ),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.12),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppDimensions.lg,
                    vertical: AppDimensions.lg,
                  ),
                  enabledBorder: _border(Colors.white.withValues(alpha: 0.6)),
                  focusedBorder: _border(AppColors.pinkLight, width: 1.8),
                  disabledBorder: _border(Colors.white.withValues(alpha: 0.3)),
                  errorBorder: _border(AppColors.pinkLight),
                  focusedErrorBorder: _border(AppColors.pinkLight, width: 1.8),
                  errorText: state.validationError,
                  errorStyle: AppTypography.caption.copyWith(
                    color: AppColors.pinkLight,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: AppDimensions.xl),
              AnimatedGradientButton(
                key: const ValueKey('send-otp'),
                label: AppStrings.sendOtp,
                height: OutlinePillButton.height,
                borderRadius: 14,
                labelStyle: AppTypography.button.copyWith(fontSize: 20),
                isLoading: state.isSending,
                onPressed: () => bloc.add(const SendOtpPressed()),
              ),
            ],
          );
        },
      ),
    );
  }

  static OutlineInputBorder _border(Color color, {double width = 1}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: width),
      );
}
