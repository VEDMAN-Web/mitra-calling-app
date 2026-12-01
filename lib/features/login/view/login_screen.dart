import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_images.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/mitra_logo.dart';
import '../../../core/widgets/outline_pill_button.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../data/repositories/partner_repository.dart';
import '../bloc/login_bloc.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  static const Color _base = Color(0xFF5E1B8C);

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) => LoginBloc(repository: ctx.read<PartnerRepository>()),
      child: BlocListener<LoginBloc, LoginState>(
        listenWhen: (p, c) => p.status != c.status,
        listener: (context, state) {
          if (state.status == LoginStatus.success) {
            Navigator.of(context).pushReplacementNamed(AppRoutes.becomePartner);
          } else if (state.status == LoginStatus.failure &&
              state.error != null) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(content: Text(state.error!)));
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
            _MobileField(
              controller: _controller,
              onChanged: (v) =>
                  context.read<LoginBloc>().add(LoginMobileChanged(v)),
              onSubmitted: () =>
                  context.read<LoginBloc>().add(const LoginQuickSubmitted()),
            ),
            const SizedBox(height: 13),
            BlocBuilder<LoginBloc, LoginState>(
              buildWhen: (p, c) => p.status != c.status,
              builder: (context, state) => PrimaryButton(
                label: AppStrings.quickLogin,
                isLoading: state.status == LoginStatus.submitting,
                leading: const Text('⚡', style: TextStyle(fontSize: 18)),
                onPressed: () {
                  FocusScope.of(context).unfocus();
                  context.read<LoginBloc>().add(const LoginQuickSubmitted());
                },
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

class _MobileField extends StatelessWidget {
  const _MobileField({
    required this.controller,
    required this.onChanged,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
      ),
      child: Row(
        children: [
          const Text(AppStrings.countryFlag, style: TextStyle(fontSize: 14)),
          const SizedBox(width: 6),
          const Text(
            AppStrings.countryCode,
            style: TextStyle(fontSize: 13, color: AppColors.textPrimary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              onSubmitted: (_) => onSubmitted(),
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(10),
              ],
              style: const TextStyle(
                fontSize: 13,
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
