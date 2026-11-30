import 'package:flutter/material.dart';

import '../constants/app_dimensions.dart';
import '../constants/app_typography.dart';

/// Title + subtitle block used by Chats, Wallet and Profile.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({super.key, required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.pagePadding,
        AppDimensions.lg,
        AppDimensions.pagePadding,
        AppDimensions.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppTypography.screenTitle),
          const SizedBox(height: 2),
          Text(subtitle, style: AppTypography.screenSubtitle),
        ],
      ),
    );
  }
}
