import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_images.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/mitra_logo.dart';

/// The Login screen's look for the email login steps: the full-screen photo
/// with the dark purple overlay, the CRUSH CALLS logo above, and a deep-purple
/// panel with rounded top corners holding [child]. The panel scrolls when
/// the keyboard or a small screen leaves little room.
class AuthPanelScaffold extends StatelessWidget {
  const AuthPanelScaffold({
    super.key,
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return Scaffold(
      backgroundColor: AppColors.purpleMid,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            AppImages.loginBackground,
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            cacheWidth: (size.width * MediaQuery.devicePixelRatioOf(context))
                .round(),
          ),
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
          SafeArea(
            bottom: false,
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.all(AppDimensions.sm),
                child: IconButton(
                  key: const ValueKey('auth-back'),
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
          Column(
            children: [
              // The logo takes the space the panel leaves (and shrinks, or
              // goes, on a short screen).
              const Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: MitraLogo(
                      fontSize: 46,
                      name: AppStrings.loginAppName,
                    ),
                  ),
                ),
              ),
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: size.height * 0.82),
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
                      top: BorderSide(
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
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
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                        AppDimensions.xxl + 4,
                        AppDimensions.xxl + 4,
                        AppDimensions.xxl + 4,
                        AppDimensions.xl,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            title,
                            textAlign: TextAlign.center,
                            style: AppTypography.sectionTitle.copyWith(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: AppDimensions.sm),
                          Text(
                            subtitle,
                            textAlign: TextAlign.center,
                            style: AppTypography.caption.copyWith(
                              color: Colors.white.withValues(alpha: 0.85),
                            ),
                          ),
                          const SizedBox(height: AppDimensions.xl),
                          child,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
