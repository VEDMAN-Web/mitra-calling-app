import 'package:flutter/material.dart';

import '../constants/app_colors.dart';

/// Circular photo with a soft lavender ring and an optional badge
/// (camera button on Create profile).
class RingAvatar extends StatelessWidget {
  const RingAvatar({
    super.key,
    required this.asset,
    this.size = 104,
    this.ringWidth = 5,
    this.ringColor = const Color(0xFFE7C3EE),
    this.badge,
  });

  final String asset;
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
              child: Image.asset(
                asset,
                fit: BoxFit.cover,
                alignment: const Alignment(0, -0.4),
              ),
            ),
          ),
          if (badge != null) Positioned(right: -2, bottom: 6, child: badge!),
        ],
      ),
    );
  }
}

/// Initial-letter avatar used for users (who have no photo in the partner
/// app): circle in lists, rounded square on call screens.
class LetterAvatar extends StatelessWidget {
  const LetterAvatar({
    super.key,
    required this.name,
    this.size = 40,
    this.background = AppColors.iconTint,
    this.foreground = AppColors.avatarText,
    this.fontSize,
  });

  final String name;
  final double size;
  final Color background;
  final Color foreground;
  final double? fontSize;

  @override
  Widget build(BuildContext context) {
    return Container(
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
  }
}
