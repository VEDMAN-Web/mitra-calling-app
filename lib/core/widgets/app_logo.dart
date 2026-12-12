import 'package:flutter/material.dart';

import '../constants/app_images.dart';

/// The Crush Call : Partner App logo (square artwork, kept 1:1) with softly
/// rounded corners so it sits cleanly on the app's gradients.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 160});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.22),
      child: Image.asset(
        AppImages.appLogo,
        width: size,
        height: size,
        fit: BoxFit.cover,
        semanticLabel: 'Crush Call Partner App',
      ),
    );
  }
}
