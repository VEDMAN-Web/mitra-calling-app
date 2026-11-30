import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/config/startup_popups.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/network_image_fallback.dart';
import '../../../core/widgets/shimmer.dart';
import '../../../data/models/profile_media.dart';
import 'profile_video.dart';

/// Swipeable header media for Profile Details: the preview video first,
/// then the partner's photos.
///
/// - Pages are built lazily by [PageView.builder], so a photo only starts
///   loading when its slide is reached (it shows a shimmer until then).
/// - The video slide is kept alive while swiping, so its player is created
///   once; it pauses when another slide shows and resumes on return. The
///   player is disposed with the screen.
/// - With no media at all, [poster] is shown on its own.
class ProfileMediaCarousel extends StatefulWidget {
  const ProfileMediaCarousel({
    super.key,
    required this.media,
    required this.poster,
    this.indicatorBottom = 0,
  });

  final List<ProfileMedia> media;

  /// Profile photo shown under the video while it loads / if it fails, and
  /// as the only slide when there is no media.
  final Widget poster;

  /// Distance of the page dots from the bottom edge.
  final double indicatorBottom;

  @override
  State<ProfileMediaCarousel> createState() => _ProfileMediaCarouselState();
}

class _ProfileMediaCarouselState extends State<ProfileMediaCarousel> {
  final PageController _controller = PageController();
  final ValueNotifier<int> _page = ValueNotifier(0);

  @override
  void dispose() {
    _controller.dispose();
    _page.dispose();
    super.dispose();
  }

  void _onPageChanged(int index) => _page.value = index;

  @override
  Widget build(BuildContext context) {
    final media = widget.media;
    if (media.isEmpty) return widget.poster;

    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          key: const ValueKey('profile-media-carousel'),
          controller: _controller,
          itemCount: media.length,
          onPageChanged: _onPageChanged,
          itemBuilder: (context, index) {
            final item = media[index];
            return item.isVideo
                ? _VideoSlide(
                    key: ValueKey('media-video-$index'),
                    url: item.url,
                    index: index,
                    page: _page,
                    poster: widget.poster,
                  )
                : _ImageSlide(
                    key: ValueKey('media-image-$index'),
                    url: item.url,
                  );
          },
        ),
        // Soft shade at the bottom (under the dots) so they stay visible.
        const IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x00000000),
                  Color(0x00000000),
                  Color(0x8C000000),
                ],
                stops: [0, 0.72, 1],
              ),
            ),
          ),
        ),
        if (media.length > 1)
          Positioned(
            left: 0,
            right: 0,
            bottom: widget.indicatorBottom,
            child: IgnorePointer(
              child: ValueListenableBuilder<int>(
                valueListenable: _page,
                builder: (context, page, _) =>
                    _PageDots(count: media.length, active: page),
              ),
            ),
          ),
      ],
    );
  }
}

/// The preview video over the poster photo. Kept alive off screen so the
/// player is not recreated on every swipe.
class _VideoSlide extends StatefulWidget {
  const _VideoSlide({
    super.key,
    required this.url,
    required this.index,
    required this.page,
    required this.poster,
  });

  final String url;
  final int index;
  final ValueNotifier<int> page;
  final Widget poster;

  @override
  State<_VideoSlide> createState() => _VideoSlideState();
}

class _VideoSlideState extends State<_VideoSlide>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.poster,
        if (context.read<StartupPopups>().profileVideo)
          ValueListenableBuilder<int>(
            valueListenable: widget.page,
            builder: (context, page, _) =>
                ProfileVideo(url: widget.url, active: page == widget.index),
          ),
      ],
    );
  }
}

class _ImageSlide extends StatelessWidget {
  const _ImageSlide({super.key, required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return NetworkImageFallback(
      url: url,
      cacheWidth: (mq.size.width * mq.devicePixelRatio).round(),
      placeholder: const Shimmer(
        child: ShimmerBox(radius: 0, width: double.infinity),
      ),
    );
  }
}

class _PageDots extends StatelessWidget {
  const _PageDots({required this.count, required this.active});

  final int count;
  final int active;

  @override
  Widget build(BuildContext context) {
    return Row(
      key: const ValueKey('profile-media-dots'),
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              color: i == active ? AppColors.pinkDeep : Colors.white,
              shape: BoxShape.circle,
            ),
          ),
      ],
    );
  }
}
