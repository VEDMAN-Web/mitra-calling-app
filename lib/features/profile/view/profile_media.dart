import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';

/// One post or reel on the profile grid.
///
/// Placeholder content only: replaced by API data later (thumbnails will
/// become image URLs instead of gradients).
class ProfileMedia {
  const ProfileMedia({
    required this.id,
    required this.isReel,
    required this.caption,
    required this.likes,
    required this.comments,
    required this.views,
    required this.daysAgo,
    required this.gradient,
    required this.icon,
  });

  final String id;
  final bool isReel;
  final String caption;
  final int likes;
  final int comments;
  final int views;
  final int daysAgo;
  final Gradient gradient;
  final IconData icon;
}

const _gradients = <LinearGradient>[
  LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.purpleDeep, AppColors.purpleBright],
  ),
  LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.pink, AppColors.pinkDeep],
  ),
  LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [AppColors.purpleMid, AppColors.pinkSoft],
  ),
  LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.pinkSoft, AppColors.pinkLight],
  ),
  LinearGradient(
    begin: Alignment.bottomLeft,
    end: Alignment.topRight,
    colors: [AppColors.purpleBright, AppColors.pink],
  ),
  LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.purpleDeep, AppColors.pinkDeep],
  ),
];

const _icons = <IconData>[
  Icons.favorite_rounded,
  Icons.wb_sunny_rounded,
  Icons.music_note_rounded,
  Icons.local_cafe_rounded,
  Icons.auto_awesome_rounded,
  Icons.photo_camera_rounded,
];

const _captions = <String>[
  'Good vibes only ✨',
  'Chai and conversations ☕',
  'Sunday mood 🌸',
  'Say hi on a video call! 👋',
  'Little moments, big smiles 😊',
  'Music makes it better 🎶',
];

List<ProfileMedia> _build({required bool reels, required int count}) =>
    List.generate(
      count,
      (i) => ProfileMedia(
        id: '${reels ? 'reel' : 'post'}-$i',
        isReel: reels,
        caption: _captions[(i + (reels ? 3 : 0)) % _captions.length],
        likes: 120 + (i * 37) % 900,
        comments: 4 + (i * 7) % 60,
        views: 1200 + (i * 431) % 9000,
        daysAgo: i + 1,
        gradient: _gradients[(i + (reels ? 2 : 0)) % _gradients.length],
        icon: _icons[(i + (reels ? 1 : 0)) % _icons.length],
      ),
    );

/// Dummy data for the profile's Posts and Reels grids.
final List<ProfileMedia> dummyPosts = _build(reels: false, count: 18);
final List<ProfileMedia> dummyReels = _build(reels: true, count: 12);

String compactCount(int n) =>
    n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}K' : '$n';
