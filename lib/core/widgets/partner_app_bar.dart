import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../constants/app_dimensions.dart';
import '../constants/app_typography.dart';
import 'pressable_scale.dart';

/// Transparent bar with an optional back chevron, a centered title and an
/// optional trailing action. Sits inside the page's SafeArea.
class PartnerAppBar extends StatelessWidget {
  const PartnerAppBar({
    super.key,
    required this.title,
    this.showBack = true,
    this.onBack,
    this.trailing,
    this.foreground = AppColors.heading,
  });

  final String title;
  final bool showBack;

  /// Defaults to popping the current route.
  final VoidCallback? onBack;
  final Widget? trailing;

  /// Title / chevron color (white on purple pages).
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: AppDimensions.appBarHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
        child: Row(
          children: [
            SizedBox(
              width: 44,
              child: showBack
                  ? PressableScale(
                      analyticsName: 'back',
                      onTap: onBack ?? () => Navigator.of(context).maybePop(),
                      child: SizedBox(
                        height: 44,
                        child: Icon(
                          Icons.arrow_back_ios_new_rounded,
                          size: 22,
                          color: foreground,
                        ),
                      ),
                    )
                  : null,
            ),
            Expanded(
              child: Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.appBarTitle.copyWith(color: foreground),
              ),
            ),
            SizedBox(width: 44, child: trailing),
          ],
        ),
      ),
    );
  }
}
