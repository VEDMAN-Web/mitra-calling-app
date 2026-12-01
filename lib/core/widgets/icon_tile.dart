import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../constants/app_dimensions.dart';

/// Rounded tinted square holding an emoji or an icon (list leading icons).
class IconTile extends StatelessWidget {
  const IconTile({
    super.key,
    this.emoji,
    this.icon,
    this.size = AppDimensions.iconTileSize,
    this.background = AppColors.iconTint,
    this.iconColor = AppColors.purpleBright,
    this.radius = 10,
  }) : assert(emoji != null || icon != null);

  final String? emoji;
  final IconData? icon;
  final double size;
  final Color background;
  final Color iconColor;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: emoji != null
          ? Text(emoji!, style: TextStyle(fontSize: size * 0.5, height: 1))
          : Icon(icon, size: size * 0.52, color: iconColor),
    );
  }
}
