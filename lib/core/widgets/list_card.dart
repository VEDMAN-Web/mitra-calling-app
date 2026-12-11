import 'package:flutter/material.dart';

import '../analytics/analytics_service.dart';
import '../constants/app_colors.dart';
import '../constants/app_dimensions.dart';
import '../constants/app_typography.dart';

/// White rounded card that stacks [children] with hairline dividers between
/// them (benefits, verification steps, profile menu, settlement info).
class ListCard extends StatelessWidget {
  const ListCard({
    super.key,
    required this.children,
    this.dividerIndent = 0,
    this.padding = EdgeInsets.zero,
  });

  final List<Widget> children;
  final double dividerIndent;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                color: AppColors.divider,
                indent: dividerIndent,
                endIndent: dividerIndent,
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Leading tile + title/subtitle + optional trailing, for [ListCard].
class ListCardRow extends StatelessWidget {
  const ListCardRow({
    super.key,
    required this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(
      horizontal: 13,
      vertical: AppDimensions.md + 1,
    ),
    this.crossAxisAlignment = CrossAxisAlignment.center,
    this.titleStyle,
    this.analyticsName,
  });

  /// Fixed name logged as a `button_click`; leave null for rows whose title
  /// is user data (names, messages).
  final String? analyticsName;
  final Widget leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final CrossAxisAlignment crossAxisAlignment;
  final TextStyle? titleStyle;

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: crossAxisAlignment,
        children: [
          leading,
          const SizedBox(width: AppDimensions.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: titleStyle ?? AppTypography.rowTitle),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: AppTypography.caption),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: AppDimensions.sm),
            trailing!,
          ],
        ],
      ),
    );
    if (onTap == null) return row;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          final name = analyticsName;
          if (name != null) AnalyticsService.instance.logButtonClick(name);
          onTap!();
        },
        child: row,
      ),
    );
  }
}

/// Small chevron used as a [ListCardRow] trailing.
class RowChevron extends StatelessWidget {
  const RowChevron({super.key});

  @override
  Widget build(BuildContext context) => const Icon(
    Icons.chevron_right_rounded,
    size: 20,
    color: AppColors.textSecondary,
  );
}
