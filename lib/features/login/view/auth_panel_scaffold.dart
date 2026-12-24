import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/glass.dart';
import 'login_art.dart';

/// The Login screen's look for the email login steps: the same artwork above
/// a light panel holding [child]. The panel scrolls when the keyboard or a
/// small screen leaves little room.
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
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: SoftBackdrop(
          sideLight: const Color(0xFFD3BEFF),
          child: SafeArea(
            child: Stack(
              children: [
                Column(
                  children: [
                    // The artwork takes the space the panel leaves (and
                    // shrinks, or goes, on a short screen).
                    const Expanded(
                      child: Padding(
                        // Below the back button.
                        padding: EdgeInsets.fromLTRB(16, 52, 16, 12),
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: LoginArt(),
                          ),
                        ),
                      ),
                    ),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: size.height * 0.82,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                        child: DecoratedBox(
                          decoration: Glass.card(
                            radius: AppDimensions.radiusXl,
                          ),
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(AppDimensions.xl),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  title,
                                  textAlign: TextAlign.center,
                                  style: AppTypography.screenTitle.copyWith(
                                    fontSize: 23,
                                  ),
                                ),
                                const SizedBox(height: AppDimensions.sm),
                                Text(
                                  subtitle,
                                  textAlign: TextAlign.center,
                                  style: AppTypography.caption.copyWith(
                                    fontSize: 13.5,
                                    height: 1.4,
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
                Padding(
                  padding: const EdgeInsets.all(AppDimensions.sm),
                  child: IconButton(
                    key: const ValueKey('auth-back'),
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(
                      Icons.arrow_back_rounded,
                      color: AppColors.heading,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
