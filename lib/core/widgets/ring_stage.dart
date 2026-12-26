import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../constants/app_colors.dart';
import 'looping_motion.dart';
import 'network_image_fallback.dart';

/// Full-screen background of a ringing call.
///
/// Shows the partner's photo, softened, under a dark tint. When the partner
/// has an uploaded preview clip ([videoUrl]) it fades in over the photo once
/// it is ready, muted (the ringtone is playing) and looping. No clip, a slow
/// network or a broken file: the photo simply stays.
class RingBackdrop extends StatefulWidget {
  const RingBackdrop({
    super.key,
    required this.photoUrl,
    this.videoUrl,
    this.onVideoPlaying,
  });

  final String? photoUrl;
  final String? videoUrl;

  /// Called when the clip starts to show (true) or drops out (false).
  final ValueChanged<bool>? onVideoPlaying;

  @override
  State<RingBackdrop> createState() => _RingBackdropState();
}

class _RingBackdropState extends State<RingBackdrop> {
  VideoPlayerController? _controller;
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(RingBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoUrl == widget.videoUrl) return;
    _release();
    if (_playing) {
      _playing = false;
      // Not during build.
      scheduleMicrotask(() => widget.onVideoPlaying?.call(false));
    }
    unawaited(_load());
  }

  Future<void> _load() async {
    final url = widget.videoUrl;
    if (url == null || url.isEmpty) return;
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(url),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _controller = controller;
    try {
      await controller.initialize();
      await controller.setVolume(0);
      await controller.setLooping(true);
      // Answered or closed while the clip was preparing.
      if (!mounted || _controller != controller) return;
      await controller.play();
      if (!mounted || _controller != controller) return;
      controller.addListener(_onTick);
      _setPlaying(true);
    } catch (e) {
      debugPrint('Ringing clip failed, showing the photo: $e');
      if (_controller == controller) _release();
    }
  }

  /// The clip broke after it started: back to the photo.
  void _onTick() {
    if (_controller?.value.hasError ?? false) _setPlaying(false);
  }

  void _setPlaying(bool value) {
    if (!mounted || _playing == value) return;
    setState(() => _playing = value);
    widget.onVideoPlaying?.call(value);
  }

  void _release() {
    final c = _controller;
    _controller = null;
    c?.removeListener(_onTick);
    unawaited(c?.dispose());
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final video = _controller;
    final photoUrl = widget.photoUrl;
    final hasPhoto = photoUrl != null && photoUrl.isNotEmpty;
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(gradient: AppColors.nightGradient),
        ),
        if (hasPhoto)
          NetworkImageFallback(
            url: photoUrl,
            fit: BoxFit.cover,
            placeholder: const SizedBox.expand(),
            fallback: const SizedBox.expand(),
          ),
        // Subtle top and bottom theme scrim keeps white text and controls
        // readable while leaving the full-screen photo clear in the middle.
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: hasPhoto
                  ? const [
                      Color(0x991C0838),
                      Color(0x001C0838),
                      Color(0x001C0838),
                      Color(0xE61C0838),
                    ]
                  : const [
                      Color(0xB34A1A7A),
                      Color(0x8A5A1F86),
                      Color(0xE61C0838),
                    ],
              stops: hasPhoto ? const [0, 0.24, 0.52, 1] : const [0, 0.48, 1],
            ),
          ),
        ),
        AnimatedOpacity(
          opacity: _playing ? 1 : 0,
          duration: const Duration(milliseconds: 450),
          child: !_playing || video == null
              ? const SizedBox.expand()
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    FittedBox(
                      fit: BoxFit.cover,
                      clipBehavior: Clip.hardEdge,
                      child: SizedBox(
                        width: video.value.size.width,
                        height: video.value.size.height,
                        child: VideoPlayer(video),
                      ),
                    ),
                    // Fades keep the white text readable on any clip.
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x991C0838),
                            Color(0x001C0838),
                            Color(0x001C0838),
                            Color(0xE61C0838),
                          ],
                          stops: [0, 0.22, 0.5, 1],
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// A photo turned into a soft blur of its colors. It is decoded tiny and
/// stretched, which looks like a heavy blur but costs nothing per frame.
class SoftPhoto extends StatelessWidget {
  const SoftPhoto({super.key, required this.url});

  final String? url;

  @override
  Widget build(BuildContext context) => NetworkImageFallback(
    url: url,
    cacheWidth: 18,
    placeholder: const SizedBox.expand(),
    fallback: const SizedBox.expand(),
  );
}

/// The caller's round photo with rings growing out of it.
class RingAvatar extends StatelessWidget {
  const RingAvatar({super.key, required this.url, this.size = 164});

  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Padding(
      // Room for the rings.
      padding: EdgeInsets.all(size * 0.2),
      child: PulseHalo(
        color: AppColors.pink,
        spread: 0.55,
        period: const Duration(milliseconds: 2000),
        child: Container(
          width: size,
          height: size,
          padding: const EdgeInsets.all(5),
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFF63AD), AppColors.goldLight],
            ),
            boxShadow: [
              BoxShadow(
                color: Color(0x80F0268A),
                blurRadius: 44,
                offset: Offset(0, 16),
              ),
            ],
          ),
          child: Container(
            padding: const EdgeInsets.all(3.5),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.navy,
            ),
            child: ClipOval(child: NetworkImageFallback(url: url)),
          ),
        ),
      ),
    );
  }
}

/// Big round Accept / Decline button with its label.
class RingButton extends StatelessWidget {
  const RingButton({
    super.key,
    required this.label,
    required this.icon,
    required this.colors,
    required this.onTap,
    this.pulse = false,
    this.alwaysPulse = false,
  });

  static const List<Color> accept = [Color(0xFF34D27B), Color(0xFF138A43)];
  static const List<Color> decline = [Color(0xFFFF5A6E), Color(0xFFE11D48)];

  final String label;
  final IconData icon;
  final List<Color> colors;
  final VoidCallback onTap;

  /// Draws the eye with a soft ring (Accept).
  final bool pulse;

  /// See [PulseHalo.always].
  final bool alwaysPulse;

  @override
  Widget build(BuildContext context) {
    final button = DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
        boxShadow: [
          BoxShadow(
            color: colors.last.withValues(alpha: 0.5),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox.square(
            dimension: 72,
            child: Icon(icon, size: 33, color: Colors.white),
          ),
        ),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        pulse
            ? PulseHalo(color: colors.first, always: alwaysPulse, child: button)
            : button,
        const SizedBox(height: 9),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}
