import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';

/// Autoplaying, muted, looping profile video that fills its parent (cover).
///
/// It draws only the video and its controls; the poster image under it is
/// supplied by the caller, so loading and error states fall back to that
/// photo. Tap the video to play / pause; the speaker button toggles sound.
///
/// While [active] is false (e.g. another carousel slide is showing) the
/// video is paused but its player is kept, so coming back resumes it
/// without loading again.
class ProfileVideo extends StatefulWidget {
  const ProfileVideo({super.key, required this.url, this.active = true});

  final String url;
  final bool active;

  @override
  State<ProfileVideo> createState() => _ProfileVideoState();
}

enum _VideoStatus { loading, ready, failed }

class _ProfileVideoState extends State<ProfileVideo>
    with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  _VideoStatus _status = _VideoStatus.loading;
  bool _muted = true;
  bool _pausedByApp = false;

  /// Playing when the slide was left; resumed when it becomes active again.
  bool _resumeOnActive = true;

  /// This screen is on top (not covered by a call or chat screen).
  bool _routeCurrent = true;

  /// The slide is shown and nothing covers the screen.
  bool get _active => widget.active && _routeCurrent;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  Future<void> _load() async {
    setState(() => _status = _VideoStatus.loading);
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(widget.url),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _controller = controller;
    try {
      await controller.initialize();
      // The screen was closed (or retried) while the video was preparing.
      if (!mounted || _controller != controller) {
        await controller.dispose();
        return;
      }
      await controller.setVolume(0);
      await controller.setLooping(true);
      if (!mounted || _controller != controller) return;
      if (_active) await controller.play();
      controller.addListener(_onTick);
      setState(() => _status = _VideoStatus.ready);
    } catch (_) {
      if (_controller == controller) {
        _controller = null;
        await controller.dispose();
        if (mounted) setState(() => _status = _VideoStatus.failed);
      } else {
        await controller.dispose();
      }
    }
  }

  /// A playback error that shows up after start (e.g. network lost).
  void _onTick() {
    final c = _controller;
    if (c != null && c.value.hasError && _status == _VideoStatus.ready) {
      if (mounted) setState(() => _status = _VideoStatus.failed);
    }
  }

  @override
  void didUpdateWidget(ProfileVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    _setActive(wasActive: oldWidget.active && _routeCurrent, isActive: _active);
  }

  /// A call or chat screen opened over Profile Details: pause (so its sound
  /// never plays over the call); resume when the screen is back on top.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.of(context)?.isCurrent ?? true;
    if (current == _routeCurrent) return;
    final wasActive = _active;
    _routeCurrent = current;
    _setActive(wasActive: wasActive, isActive: _active);
  }

  void _setActive({required bool wasActive, required bool isActive}) {
    if (wasActive == isActive) return;
    final c = _controller;
    if (c == null || _status != _VideoStatus.ready) return;
    if (!isActive) {
      _resumeOnActive = c.value.isPlaying;
      c.pause();
    } else if (_resumeOnActive) {
      c.play();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = _controller;
    if (c == null || _status != _VideoStatus.ready || !_active) return;
    if (state == AppLifecycleState.paused) {
      _pausedByApp = c.value.isPlaying;
      c.pause();
    } else if (state == AppLifecycleState.resumed && _pausedByApp) {
      _pausedByApp = false;
      c.play();
    }
  }

  void _togglePlay() {
    final c = _controller;
    if (c == null || _status != _VideoStatus.ready) return;
    c.value.isPlaying ? c.pause() : c.play();
  }

  void _toggleMute() {
    final c = _controller;
    if (c == null) return;
    setState(() => _muted = !_muted);
    c.setVolume(_muted ? 0 : 1);
  }

  void _retry() {
    final old = _controller;
    _controller = null;
    old?.removeListener(_onTick);
    old?.dispose();
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final c = _controller;
    _controller = null;
    c?.removeListener(_onTick);
    c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return switch (_status) {
      _VideoStatus.loading => const Center(
        child: SizedBox(
          key: ValueKey('video-loading'),
          width: 30,
          height: 30,
          child: CircularProgressIndicator(
            strokeWidth: 2.6,
            color: Colors.white,
          ),
        ),
      ),
      _VideoStatus.failed => Center(
        child: GestureDetector(
          key: const ValueKey('video-error'),
          onTap: _retry,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppDimensions.lg,
              vertical: AppDimensions.sm,
            ),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.videocam_off_rounded,
                  color: Colors.white,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Text(
                  '${AppStrings.videoUnavailable} · ${AppStrings.tapToRetry}',
                  style: AppTypography.bodyBold.copyWith(
                    color: Colors.white,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      _VideoStatus.ready => _buildPlayer(_controller!),
    };
  }

  Widget _buildPlayer(VideoPlayerController c) {
    final size = c.value.size;
    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          key: const ValueKey('video-surface'),
          behavior: HitTestBehavior.opaque,
          onTap: _togglePlay,
          // Cover: fills the area, cropping the edges like the photo did.
          child: ClipRect(
            child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: size.width,
                height: size.height,
                child: VideoPlayer(c),
              ),
            ),
          ),
        ),
        // Big play icon only while paused.
        ValueListenableBuilder<VideoPlayerValue>(
          valueListenable: c,
          builder: (context, value, _) => IgnorePointer(
            child: AnimatedOpacity(
              opacity: value.isPlaying ? 0 : 1,
              duration: const Duration(milliseconds: 200),
              child: Center(
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.4),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 40,
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: AppDimensions.md,
          // Above the rounded content sheet that overlaps the bottom.
          bottom: 28 + AppDimensions.lg,
          child: GestureDetector(
            key: const ValueKey('video-mute'),
            onTap: _toggleMute,
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.4),
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppColors.white.withValues(alpha: 0.5),
                ),
              ),
              child: Icon(
                _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
