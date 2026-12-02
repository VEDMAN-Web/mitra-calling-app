import 'package:flutter/material.dart';

import '../constants/app_colors.dart';

/// `Image.network` with a loading placeholder, fade-in, and a themed
/// fallback when the URL is missing or fails to load.
class NetworkImageFallback extends StatelessWidget {
  const NetworkImageFallback({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.cacheWidth,
    this.fallback,
  });

  final String? url;
  final BoxFit fit;

  /// Shown while loading (defaults to a small spinner).
  final Widget? placeholder;

  /// Decode width in physical pixels; keeps big photos light in grids.
  final int? cacheWidth;

  /// Shown when [url] is missing, or fails to load (defaults to the
  /// person-silhouette avatar fallback; pass a different one where a photo
  /// is not a profile picture, e.g. a chat image message).
  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    final url = this.url;
    if (url == null || url.isEmpty) return fallback ?? const _Fallback();

    return Image.network(
      url,
      fit: fit,
      cacheWidth: cacheWidth,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (wasSynchronouslyLoaded) return child;
        return AnimatedOpacity(
          opacity: frame == null ? 0 : 1,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
          child: child,
        );
      },
      loadingBuilder: (context, child, progress) =>
          progress == null ? child : (placeholder ?? const _Placeholder()),
      errorBuilder: (context, error, stackTrace) =>
          fallback ?? const _Fallback(),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: AppColors.pinkTint,
      child: Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AppColors.purpleBright,
          ),
        ),
      ),
    );
  }
}

class _Fallback extends StatelessWidget {
  const _Fallback();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.pinkTint,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final side = constraints.biggest.shortestSide;
          return Center(
            child: Icon(
              Icons.person_rounded,
              size: side.isFinite ? side * 0.5 : 48,
              color: AppColors.purpleBright.withValues(alpha: 0.35),
            ),
          );
        },
      ),
    );
  }
}
