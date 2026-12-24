import 'package:flutter/material.dart';

import '../config/force_update_service.dart';
import '../constants/app_colors.dart';
import '../constants/app_dimensions.dart';
import '../constants/app_typography.dart';
import 'primary_button.dart';

/// Mandatory full-screen blocking barrier shown when [requirement] is active.
///
/// Wraps [child] so touches cannot reach the app underneath and the Android
/// Back button / system back gesture cannot dismiss it (`PopScope(canPop: false)`).
class ForceUpdateBarrier extends StatelessWidget {
  const ForceUpdateBarrier({
    super.key,
    required this.requirement,
    required this.child,
    this.onUpdatePressed,
  });

  final ForceUpdateRequirement? requirement;
  final Widget child;
  final Future<void> Function(ForceUpdateRequirement req)? onUpdatePressed;

  @override
  Widget build(BuildContext context) {
    final req = requirement;
    if (req == null) return child;

    return Stack(
      children: [
        IgnorePointer(ignoring: true, child: child),
        Positioned.fill(
          child: PopScope(
            canPop: false,
            child: ColoredBox(
              key: const Key('force-update-barrier'),
              color: Colors.black.withValues(alpha: 0.65),
              child: SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(AppDimensions.pagePadding),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 380),
                      child: Material(
                        color: AppColors.white,
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusLg,
                        ),
                        elevation: 16,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 64,
                                height: 64,
                                decoration: const BoxDecoration(
                                  gradient: AppColors.buttonGradient,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.system_update_rounded,
                                  color: AppColors.white,
                                  size: 32,
                                ),
                              ),
                              const SizedBox(height: 18),
                              Text(
                                req.title,
                                textAlign: TextAlign.center,
                                style: AppTypography.appBarTitle,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                req.message,
                                textAlign: TextAlign.center,
                                style: AppTypography.body.copyWith(
                                  color: AppColors.textSecondary,
                                  height: 1.45,
                                ),
                              ),
                              const SizedBox(height: 16),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.iconTint,
                                  borderRadius: BorderRadius.circular(
                                    AppDimensions.radiusSm,
                                  ),
                                ),
                                child: Text(
                                  'Current: v${req.installedVersion}  •  Latest: v${req.latestVersion}',
                                  style: AppTypography.caption.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.purpleDeep,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 22),
                              PrimaryButton(
                                key: const Key('force-update-button'),
                                label: 'Update',
                                showArrow: true,
                                onPressed: () {
                                  if (onUpdatePressed != null) {
                                    onUpdatePressed!(req);
                                  } else {
                                    ForceUpdateService.openStore(
                                      req.playStoreUrl,
                                    );
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
