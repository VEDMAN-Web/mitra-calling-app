import 'dart:io';

import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../network/api_config.dart';

/// Circular photo with a soft lavender ring and an optional badge
/// (camera button on Create profile).
class RingAvatar extends StatelessWidget {
  const RingAvatar({
    super.key,
    this.image,
    this.size = 104,
    this.ringWidth = 5,
    this.ringColor = const Color(0xFFE7C3EE),
    this.badge,
  });

  /// A picked file wins over the saved URL; null shows a placeholder.
  static ImageProvider? imageFor({String? url, String? filePath}) {
    if (filePath != null && filePath.isNotEmpty) {
      return FileImage(File(filePath));
    }
    final resolved = resolveUrl(url);
    if (resolved != null) return NetworkImage(resolved);
    return null;
  }

  /// Resolves absolute `http(s)` or API-relative `/uploads/...` URLs.
  static String? resolveUrl(String? url) {
    if (url == null) return null;
    final trimmed = url.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    if (trimmed.startsWith('/')) {
      final base = Uri.parse(ApiConfig.baseUrl);
      return base.resolve(trimmed).toString();
    }
    return null;
  }

  final ImageProvider? image;
  final double size;
  final double ringWidth;
  final Color ringColor;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            padding: EdgeInsets.all(ringWidth),
            decoration: BoxDecoration(color: ringColor, shape: BoxShape.circle),
            child: ClipOval(
              child: image == null
                  ? _placeholder()
                  : Image(
                      image: image!,
                      fit: BoxFit.cover,
                      alignment: const Alignment(0, -0.4),
                      errorBuilder: (_, _, _) => _placeholder(),
                    ),
            ),
          ),
          if (badge != null) Positioned(right: -2, bottom: 6, child: badge!),
        ],
      ),
    );
  }

  Widget _placeholder() => ColoredBox(
    color: AppColors.iconTint,
    child: Icon(
      Icons.person_rounded,
      size: size * 0.5,
      color: AppColors.avatarTint,
    ),
  );
}

/// Circular user avatar that shows [imageUrl] when available and falls back
/// to the user's initial letter.
class LetterAvatar extends StatelessWidget {
  const LetterAvatar({
    super.key,
    required this.name,
    this.imageUrl,
    this.size = 40,
    this.background = AppColors.iconTint,
    this.foreground = AppColors.avatarText,
    this.fontSize,
  });

  final String name;
  final String? imageUrl;
  final double size;
  final Color background;
  final Color foreground;
  final double? fontSize;

  @override
  Widget build(BuildContext context) {
    final photo = RingAvatar.imageFor(url: imageUrl);
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: background, shape: BoxShape.circle),
      child: Text(
        name.isEmpty ? '?' : name.characters.first.toUpperCase(),
        style: TextStyle(
          fontSize: fontSize ?? size * 0.42,
          fontWeight: FontWeight.w800,
          color: foreground,
        ),
      ),
    );
    if (photo == null) return fallback;
    return SizedBox(
      width: size,
      height: size,
      child: ClipOval(
        child: Image(
          image: photo,
          width: size,
          height: size,
          fit: BoxFit.cover,
          alignment: const Alignment(0, -0.3),
          errorBuilder: (_, _, _) => fallback,
        ),
      ),
    );
  }
}
