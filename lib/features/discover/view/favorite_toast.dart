import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/models/favorite_toast.dart';

/// Shows the right toast for a favorite / unfavorite / failed action.
/// [bottomInset] is the height of whatever bar sits at the bottom of the
/// screen, so the toast floats just above it.
void showFavoriteToast(
  BuildContext context,
  FavoriteToast toast, {
  double bottomInset = AppDimensions.bottomNavHeight,
}) {
  switch (toast.type) {
    case FavoriteToastType.added:
      AppToast.show(
        context,
        message: AppStrings.favoriteAdded(toast.profileName),
        icon: Icons.favorite_rounded,
        bottomInset: bottomInset,
      );
    case FavoriteToastType.removed:
      AppToast.show(
        context,
        message: AppStrings.favoriteRemoved(toast.profileName),
        icon: Icons.heart_broken_rounded,
        iconColor: AppColors.purpleBright,
        bottomInset: bottomInset,
      );
    case FavoriteToastType.failed:
      AppToast.show(
        context,
        message: toast.message ?? 'Something went wrong. Please try again.',
        icon: Icons.sentiment_dissatisfied_rounded,
        iconColor: AppColors.textSecondary,
        iconBackground: AppColors.divider,
        bottomInset: bottomInset,
      );
  }
}
