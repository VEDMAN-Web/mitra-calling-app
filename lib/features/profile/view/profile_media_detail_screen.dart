import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/partner_app_bar.dart';
import '../../../data/models/partner_profile.dart';

/// A tapped post (the image) or reel (basic video playback). No captions,
/// counts or other details are shown.
class ProfileMediaDetailScreen extends StatelessWidget {
  const ProfileMediaDetailScreen({
    super.key,
    required this.media,
    required this.isReel,
    required this.name,
    this.avatarUrl,
  });

  final PartnerMedia media;
  final bool isReel;
  final String name;
  final String? avatarUrl;

  @override
  Widget build(BuildContext context) {
    if (isReel) return ReelFullScreenPlayer(url: media.url);
    return PostFullScreenViewer(url: media.url);
  }

  // Previous in-page post layout, kept for reference.
  // ignore: unused_element
  Widget _inPageLayout(BuildContext context) {
    return Scaffold(
      body: LightBackground(
        child: SafeArea(
          child: ContentWidth(
            child: Column(
              children: [
                PartnerAppBar(
                  title: isReel ? AppStrings.reel : AppStrings.post,
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppDimensions.pagePadding,
                      AppDimensions.sm,
                      AppDimensions.pagePadding,
                      AppDimensions.xxl,
                    ),
                    child: Center(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(
                          AppDimensions.radiusLg,
                        ),
                        child: Image.network(
                          media.url,
                          fit: BoxFit.contain,
                          loadingBuilder: (_, child, progress) =>
                              progress == null
                              ? child
                              : const SizedBox(
                                  height: 200,
                                  child: Center(
                                    child: CircularProgressIndicator(),
                                  ),
                                ),
                          errorBuilder: (_, _, _) => const _MediaError(),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MediaError extends StatelessWidget {
  const _MediaError();

  @override
  Widget build(BuildContext context) => const SizedBox(
    height: 200,
    child: Center(
      child: Icon(
        Icons.broken_image_outlined,
        size: 40,
        color: AppColors.textSecondary,
      ),
    ),
  );
}

/// Full-screen reel player. Plays as soon as it opens; tap to pause or
/// resume; the close button (or system back) returns to the profile.
class ReelFullScreenPlayer extends StatefulWidget {
  const ReelFullScreenPlayer({super.key, required this.url});

  final String url;

  @override
  State<ReelFullScreenPlayer> createState() => _ReelFullScreenPlayerState();
}

class _ReelFullScreenPlayerState extends State<ReelFullScreenPlayer> {
  VideoPlayerController? _controller;
  bool _failed = false;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final uri = Uri.tryParse(widget.url.trim());
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
      _failed = true;
      return;
    }
    final controller = VideoPlayerController.networkUrl(uri);
    _controller = controller;
    controller.addListener(_onChange);
    try {
      await controller.initialize();
      if (_disposed) return;
      await controller.setLooping(true);
      await controller.play();
    } catch (_) {
      if (!_disposed) setState(() => _failed = true);
      return;
    }
    if (!_disposed) setState(() {});
  }

  void _onChange() {
    if (_disposed) return;
    final c = _controller;
    if (c != null && c.value.hasError && !_failed) {
      _failed = true;
    }
    setState(() {});
  }

  void _toggle() {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    c.value.isPlaying ? c.pause() : c.play();
  }

  @override
  void dispose() {
    _disposed = true;
    _controller
      ?..removeListener(_onChange)
      ..dispose();
    _controller = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    final ready = c != null && c.value.isInitialized && !_failed;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_failed)
            const Center(
              child: Icon(
                Icons.error_outline_rounded,
                size: 48,
                color: Colors.white70,
              ),
            )
          else if (!ready)
            const Center(child: CircularProgressIndicator(color: Colors.white))
          else
            GestureDetector(
              key: const Key('reel-player'),
              behavior: HitTestBehavior.opaque,
              onTap: _toggle,
              child: Center(
                child: AspectRatio(
                  aspectRatio: c.value.aspectRatio == 0
                      ? 9 / 16
                      : c.value.aspectRatio,
                  child: VideoPlayer(c),
                ),
              ),
            ),
          if (ready && !c.value.isPlaying && !c.value.isBuffering)
            IgnorePointer(
              child: Center(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.black.withValues(alpha: 0.4),
                  ),
                  child: const Icon(
                    Icons.play_arrow_rounded,
                    size: 52,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          if (ready && c.value.isBuffering)
            const IgnorePointer(
              child: Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
            ),
          SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: IconButton(
                  key: const Key('reel-close'),
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black.withValues(alpha: 0.35),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Full-screen, pinch-to-zoom image preview for a tapped post.
class PostFullScreenViewer extends StatelessWidget {
  const PostFullScreenViewer({super.key, required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          InteractiveViewer(
            key: const Key('post-viewer'),
            minScale: 1,
            maxScale: 4,
            child: Center(
              child: Image.network(
                url,
                fit: BoxFit.contain,
                loadingBuilder: (_, child, progress) => progress == null
                    ? child
                    : const Center(
                        child: CircularProgressIndicator(color: Colors.white),
                      ),
                errorBuilder: (_, _, _) => const Center(
                  child: Icon(
                    Icons.broken_image_outlined,
                    size: 48,
                    color: Colors.white70,
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: IconButton(
                  key: const Key('post-close'),
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black.withValues(alpha: 0.35),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
