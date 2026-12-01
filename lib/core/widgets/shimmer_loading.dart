import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

import '../constants/app_colors.dart';
import '../constants/app_dimensions.dart';

/// Lavender shimmer wrapper used by every skeleton in the app.
class AppShimmer extends StatelessWidget {
  const AppShimmer({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Shimmer.fromColors(
    baseColor: AppColors.iconTint,
    highlightColor: AppColors.surface,
    child: child,
  );
}

/// A solid placeholder block (must sit inside [AppShimmer]).
class ShimmerBox extends StatelessWidget {
  const ShimmerBox({
    super.key,
    this.width = double.infinity,
    required this.height,
    this.radius = AppDimensions.radiusSm,
    this.circle = false,
  });

  final double width;
  final double height;
  final double radius;
  final bool circle;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: AppColors.surface,
      shape: circle ? BoxShape.circle : BoxShape.rectangle,
      borderRadius: circle ? null : BorderRadius.circular(radius),
    ),
  );
}

/// Skeleton rows for lists: avatar/icon, two text lines and a trailing value.
class ShimmerList extends StatelessWidget {
  const ShimmerList({
    super.key,
    this.count = 6,
    this.leadingCircle = true,
    this.padding = const EdgeInsets.symmetric(
      horizontal: AppDimensions.pagePadding,
      vertical: 14,
    ),
    this.shrinkWrap = false,
  });

  final int count;
  final bool leadingCircle;
  final EdgeInsets padding;

  /// Use inside another scroll view.
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) {
    final rows = [
      for (var i = 0; i < count; i++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              ShimmerBox(
                width: 42,
                height: 42,
                circle: leadingCircle,
                radius: 12,
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ShimmerBox(width: 120, height: 13, radius: 6),
                    SizedBox(height: 8),
                    ShimmerBox(height: 11, radius: 6),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              const ShimmerBox(width: 36, height: 12, radius: 6),
            ],
          ),
        ),
    ];
    return AppShimmer(
      child: shrinkWrap
          ? Padding(
              padding: padding,
              child: Column(children: rows),
            )
          : ListView(
              padding: padding,
              physics: const NeverScrollableScrollPhysics(),
              children: rows,
            ),
    );
  }
}

/// Generic page skeleton: a hero card, a row of tiles and list rows.
class ShimmerPage extends StatelessWidget {
  const ShimmerPage({
    super.key,
    this.heroHeight = 150,
    this.tiles = 3,
    this.rows = 4,
    this.scrollable = true,
  });

  final double heroHeight;
  final int tiles;
  final int rows;

  /// False when the skeleton is placed inside another scroll view.
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ShimmerBox(height: heroHeight, radius: AppDimensions.radiusLg),
        if (tiles > 0) ...[
          const SizedBox(height: 17),
          Row(
            children: [
              for (var i = 0; i < tiles; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                const Expanded(
                  child: ShimmerBox(height: 84, radius: AppDimensions.radiusMd),
                ),
              ],
            ],
          ),
        ],
        const SizedBox(height: 24),
        for (var i = 0; i < rows; i++) ...[
          const ShimmerBox(height: 56, radius: AppDimensions.radiusMd),
          const SizedBox(height: 10),
        ],
      ],
    );
    const padding = EdgeInsets.fromLTRB(
      AppDimensions.pagePadding,
      16,
      AppDimensions.pagePadding,
      AppDimensions.xxl,
    );
    return AppShimmer(
      child: scrollable
          ? ListView(
              padding: padding,
              physics: const NeverScrollableScrollPhysics(),
              children: [content],
            )
          : Padding(padding: padding, child: content),
    );
  }
}
