import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import 'network_image_fallback.dart';

class AvatarImage extends StatelessWidget {
  const AvatarImage({
    super.key,
    required this.asset,
    this.size = 56,
    this.radius = 18,
  });

  /// An asset path, or an `http(s)` image URL.
  final String asset;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.pinkTint,
        borderRadius: BorderRadius.circular(radius),
      ),
      clipBehavior: Clip.antiAlias,
      child: asset.isEmpty || asset.startsWith('http')
          ? NetworkImageFallback(url: asset)
          : Image.asset(asset, fit: BoxFit.cover),
    );
  }
}
