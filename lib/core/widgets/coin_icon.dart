import 'package:flutter/material.dart';

import '../constants/app_images.dart';

/// The app's currency icon (a diamond), shown at [size] x [size].
class CoinIcon extends StatelessWidget {
  const CoinIcon({super.key, this.size = 18});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      AppImages.diamondIcon,
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
  }
}
