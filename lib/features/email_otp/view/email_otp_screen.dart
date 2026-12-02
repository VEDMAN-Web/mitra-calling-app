import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/animated_gradient_button.dart';
import '../../../core/widgets/outline_pill_button.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../login/view/auth_panel_scaffold.dart';
import '../bloc/email_otp_bloc.dart';
import 'otp_code_field.dart';

/// What the OTP screen needs: the email the code was sent to.
class EmailOtpArgs {
  const EmailOtpArgs({required this.email, this.expiresInMinutes});

  final String email;
  final int? expiresInMinutes;
}

/// Login with email, step 2: the 6-digit code. Verify OTP logs in and opens
/// Home with every login screen removed (back cannot return to them).
class EmailOtpScreen extends StatelessWidget {
  const EmailOtpScreen({super.key, required this.args});

  final EmailOtpArgs args;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) => EmailOtpBloc(
        authRepository: ctx.read<AuthRepository>(),
        email: args.email,
      ),
      child: MultiBlocListener(
        listeners: [
          BlocListener<EmailOtpBloc, EmailOtpState>(
            listenWhen: (a, b) =>
                a.status != b.status && b.status == EmailOtpStatus.success,
            listener: (context, _) =>
                Navigator.of(context)
                    .pushNamedAndRemoveUntil(AppRoutes.home, (_) => false),
          ),
          // A resend finished: say how.
          BlocListener<EmailOtpBloc, EmailOtpState>(
            listenWhen: (a, b) => a.resendNotice != b.resendNotice,
            listener: (context, state) {
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    content: Text(state.resendError ?? AppStrings.otpResent),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
            },
          ),
        ],
        child: _EmailOtpView(args: args),
      ),
    );
  }
}

class _EmailOtpView extends StatelessWidget {
  const _EmailOtpView({required this.args});

  final EmailOtpArgs args;

  @override
  Widget build(BuildContext context) {
    return AuthPanelScaffold(
      title: AppStrings.otpTitle,
      subtitle: AppStrings.otpSubtitle(args.email),
      child: BlocBuilder<EmailOtpBloc, EmailOtpState>(
        buildWhen: (a, b) =>
            a.status != b.status ||
            a.errorMessage != b.errorMessage ||
            a.resetNotice != b.resetNotice ||
            a.canVerify != b.canVerify,
        builder: (context, state) {
          final bloc = context.read<EmailOtpBloc>();
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OtpCodeField(
                enabled: !state.isBusy,
                hasError: state.errorMessage != null,
                resetNotice: state.resetNotice,
                onChanged: (code) => bloc.add(OtpChanged(code)),
              ),
              if (state.errorMessage != null) ...[
                const SizedBox(height: AppDimensions.md),
                Text(
                  state.errorMessage!,
                  key: const ValueKey('otp-error'),
                  textAlign: TextAlign.center,
                  style: AppTypography.caption.copyWith(
                    color: AppColors.pinkLight,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              if (args.expiresInMinutes != null &&
                  state.errorMessage == null) ...[
                const SizedBox(height: AppDimensions.md),
                Text(
                  'The code works for ${args.expiresInMinutes} minutes',
                  textAlign: TextAlign.center,
                  style: AppTypography.captionSmall.copyWith(
                    color: Colors.white.withValues(alpha: 0.7),
                  ),
                ),
              ],
              const SizedBox(height: AppDimensions.xl),
              // Not pressable until all 6 digits are in.
              Opacity(
                opacity: state.canVerify || state.isVerifying ? 1 : 0.5,
                child: AnimatedGradientButton(
                  key: const ValueKey('verify-otp'),
                  label: AppStrings.verifyOtp,
                  height: OutlinePillButton.height,
                  borderRadius: 14,
                  labelStyle: AppTypography.button.copyWith(fontSize: 20),
                  isLoading: state.isVerifying,
                  onPressed: state.canVerify
                      ? () => bloc.add(const VerifyPressed())
                      : null,
                ),
              ),
              const SizedBox(height: AppDimensions.md),
              // Wraps instead of overflowing on a narrow screen.
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    AppStrings.otpDidntGet,
                    style: AppTypography.caption.copyWith(color: Colors.white),
                  ),
                  TextButton(
                    key: const ValueKey('resend-otp'),
                    onPressed: state.isBusy
                        ? null
                        : () => bloc.add(const ResendPressed()),
                    child: state.isResending
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            AppStrings.resendOtp,
                            style: AppTypography.caption.copyWith(
                              color: AppColors.pinkLight,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
