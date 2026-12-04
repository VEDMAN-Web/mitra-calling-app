import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:video_player/video_player.dart';

import '../../../core/config/startup_popups.dart';
import '../../../core/widgets/network_image_fallback.dart';
import '../../../core/widgets/shimmer.dart';
import '../../../data/models/profile_model.dart';
import '../../profile_details/view/profile_details_screen.dart';

/// How many cards at the top of each list show their preview video.
const int discoverVideoCount = 8;

/// Fires whenever anything inside Discover scrolls (grid or tab swipe), so
/// video cards can re-check whether they are on screen without rebuilding.
class DiscoverScrollTick extends InheritedWidget {
  const DiscoverScrollTick({
    super.key,
    required this.notifier,
    required super.child,
  });

  final ChangeNotifier notifier;

  static ChangeNotifier? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<DiscoverScrollTick>()?.notifier;

  @override
  bool updateShouldNotify(DiscoverScrollTick oldWidget) =>
      notifier != oldWidget.notifier;
}

/// The picture area of a Discover card: the preview video for the first
/// [discoverVideoCount] cards, the selfie photo for the rest.
class DiscoverCardMedia extends StatelessWidget {
  const DiscoverCardMedia({
    super.key,
    required this.profile,
    required this.index,
    this.hero = true,
  });

  final ProfileModel profile;
  final int index;

  /// Wrap the photo in the Hero shared with Profile Details. Off for repeat
  /// cards of the same person (Hero tags must be unique).
  final bool hero;

  @override
  Widget build(BuildContext context) {
    final poster = _Photo(profile: profile, hero: hero);
    final videoUrl = profile.videoUrl;
    if (index >= discoverVideoCount ||
        videoUrl == null ||
        !context.read<StartupPopups>().profileVideo) {
      return poster;
    }
    return _CardVideo(
      key: ValueKey('card-video-${profile.id}'),
      index: index,
      url: videoUrl,
      poster: poster,
    );
  }
}

/// Avatar photo with a shimmer while it loads. It is also the Hero image
/// shared with the Profile Details screen.
class _Photo extends StatelessWidget {
  const _Photo({required this.profile, required this.hero});

  final ProfileModel profile;
  final bool hero;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    // Cards are half the screen wide; decode at that size, not full size.
    final cacheWidth = (mq.size.width / 2 * mq.devicePixelRatio).round();
    final image = NetworkImageFallback(
      url: profile.avatarImageUrl,
      cacheWidth: cacheWidth,
      placeholder: const Shimmer(
        child: ShimmerBox(radius: 0, width: double.infinity),
      ),
    );
    return hero ? Hero(tag: profileHeroTag(profile.id), child: image) : image;
  }
}

/// Lets only a couple of videos start loading at the same time, so the first
/// screen of cards does not open 8 connections and decoders at once.
class _VideoStartQueue {
  static const int _maxActive = 2;
  static int _active = 0;
  static final Queue<Completer<void>> _waiting = Queue();

  static Future<void> acquire() {
    if (_active < _maxActive) {
      _active++;
      return Future.value();
    }
    final c = Completer<void>();
    _waiting.add(c);
    return c.future;
  }

  static void release() {
    if (_waiting.isNotEmpty) {
      _waiting.removeFirst().complete();
    } else if (_active > 0) {
      _active--;
    }
  }
}

/// One cached card video (a list position + its URL).
///
/// The player outlives the card widget: scrolling a card away only pauses
/// it, and scrolling back shows the same, already-loaded player again.
class DiscoverVideoEntry extends ChangeNotifier {
  DiscoverVideoEntry._(this.url);

  final String url;

  /// A stuck download must not hold a start slot forever.
  static const Duration _startTimeout = Duration(seconds: 25);

  /// A failed start is retried a couple of times (Drive or the network can
  /// be briefly slow).
  static const int _maxRetries = 2;
  static const Duration _retryDelay = Duration(seconds: 3);

  VideoPlayerController? _controller;
  bool _starting = false;
  bool _ready = false;
  bool _failed = false;
  bool _disposed = false;
  int _retries = 0;
  Timer? _retryTimer;
  VoidCallback? _releaseSlot;

  VideoPlayerController? get controller => _ready ? _controller : null;
  bool get isStarting => _starting;
  bool get isDisposed => _disposed;

  /// Loads the player once. Later calls do nothing while it is loading,
  /// loaded, or waiting for a retry.
  Future<void> start() async {
    if (_disposed || _starting || _controller != null || _failed) return;
    _starting = true;
    notifyListeners();
    await _VideoStartQueue.acquire();
    var released = false;
    void releaseSlot() {
      if (!released) {
        released = true;
        _VideoStartQueue.release();
      }
    }

    // Disposing a controller while it is still starting leaves its
    // initialize() pending forever (video_player cancels its events), so
    // dispose() must be able to free the slot itself.
    _releaseSlot = releaseSlot;
    if (_disposed) {
      releaseSlot();
      return;
    }
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(url),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _controller = controller;
    try {
      await controller.initialize().timeout(_startTimeout);
      releaseSlot();
      if (_disposed) return;
      await controller.setVolume(0);
      await controller.setLooping(true);
      if (_disposed) return;
      controller.addListener(_keepPlaying);
      _ready = true;
      _retries = 0;
    } catch (e) {
      releaseSlot();
      debugPrint('Discover card video failed ($url): $e');
      if (_disposed) return;
      _controller = null;
      unawaited(controller.dispose());
      _failed = true;
      if (_retries < _maxRetries) {
        _retries++;
        _retryTimer = Timer(_retryDelay, () {
          _failed = false;
          if (!_disposed) notifyListeners();
        });
      }
    } finally {
      _starting = false;
      _releaseSlot = null;
    }
    if (!_disposed) notifyListeners();
  }

  /// Whether the card wants this video running (it is on screen).
  bool _wantsPlay = false;
  bool _restarting = false;

  void play() {
    _wantsPlay = true;
    final c = controller;
    if (c != null && !c.value.isPlaying) c.play();
  }

  void pause() {
    _wantsPlay = false;
    final c = controller;
    if (c != null && c.value.isPlaying) c.pause();
  }

  /// Watchdog: while the video should be running it must never sit stopped.
  /// If it reached the end without looping, or the player stopped by itself
  /// (e.g. after a stall), start it again from the beginning / where it was.
  void _keepPlaying() {
    final c = _controller;
    if (c == null || !_ready || !_wantsPlay || _restarting || _disposed) {
      return;
    }
    final v = c.value;
    if (v.hasError) {
      // Broken mid-stream (e.g. network lost): the only case, apart from
      // pull-to-refresh, where the video is loaded again.
      _recover(c);
      return;
    }
    if (!v.isInitialized || v.isPlaying || v.isBuffering) return;
    _restarting = true;
    final atEnd =
        v.duration > Duration.zero &&
        v.position >= v.duration - const Duration(milliseconds: 300);
    Future<void>(() async {
      try {
        if (atEnd) await c.seekTo(Duration.zero);
        if (!_disposed && _wantsPlay) await c.play();
      } catch (_) {
        // Next value change tries again.
      } finally {
        _restarting = false;
      }
    });
  }

  void _recover(VideoPlayerController c) {
    if (_controller != c) return;
    c.removeListener(_keepPlaying);
    _controller = null;
    _ready = false;
    _failed = false;
    unawaited(c.dispose());
    // The card sees the change and calls start() again while visible.
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _retryTimer?.cancel();
    _releaseSlot?.call();
    _releaseSlot = null;
    final c = _controller;
    _controller = null;
    _ready = false;
    c?.removeListener(_keepPlaying);
    c?.dispose();
    super.dispose();
  }
}

/// The card videos of one Discover list, by position.
///
/// Lives as long as the Discover screen, so scrolling and switching tabs
/// never reload a video. [clear] (after pull-to-refresh) drops them all.
class DiscoverVideoCache extends ChangeNotifier {
  final Map<int, DiscoverVideoEntry> _entries = {};

  /// The video for [index]; a new one if that position now holds a
  /// different video.
  DiscoverVideoEntry entryFor(int index, String url) {
    final existing = _entries[index];
    if (existing != null && existing.url == url && !existing.isDisposed) {
      return existing;
    }
    final entry = DiscoverVideoEntry._(url);
    _entries[index] = entry;
    if (existing != null) _disposeLater([existing]);
    return entry;
  }

  /// Forget every video; cards load them again from scratch.
  void clear() {
    if (_entries.isEmpty) return;
    final old = _entries.values.toList();
    _entries.clear();
    notifyListeners();
    _disposeLater(old);
  }

  /// Cards still showing an old player switch to the new entry during the
  /// next frame; dispose the old players only after that.
  void _disposeLater(List<DiscoverVideoEntry> old) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final e in old) {
        e.dispose();
      }
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  void dispose() {
    for (final e in _entries.values) {
      e.dispose();
    }
    _entries.clear();
    super.dispose();
  }
}

/// Gives the cards of one tab their [DiscoverVideoCache].
class DiscoverVideoScope extends InheritedWidget {
  const DiscoverVideoScope({
    super.key,
    required this.cache,
    required super.child,
  });

  final DiscoverVideoCache cache;

  static DiscoverVideoCache? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<DiscoverVideoScope>()?.cache;

  @override
  bool updateShouldNotify(DiscoverVideoScope oldWidget) =>
      cache != oldWidget.cache;
}

/// Muted, looping card video backed by the tab's [DiscoverVideoCache].
///
/// - Starts loading only once the card is actually on screen.
/// - Loops continuously while any part of it is on screen (and the Discover
///   tab is showing and the app is in the foreground); pauses only when it is
///   completely off screen or hidden, to spare the phone's video decoders.
/// - Scrolling away pauses; the player is kept and resumes, without
///   reloading, when the card comes back.
/// - The [poster] photo stays underneath: it shows while the video loads and
///   if the video fails.
class _CardVideo extends StatefulWidget {
  const _CardVideo({
    super.key,
    required this.index,
    required this.url,
    required this.poster,
  });

  final int index;
  final String url;
  final Widget poster;

  @override
  State<_CardVideo> createState() => _CardVideoState();
}

class _CardVideoState extends State<_CardVideo> with WidgetsBindingObserver {
  DiscoverVideoCache? _cache;

  /// Only when no tab cache exists (used alone, e.g. in tests).
  DiscoverVideoCache? _ownCache;
  DiscoverVideoEntry? _entry;
  bool _appActive = true;

  ValueListenable<TickerModeData>? _tickerMode;
  ChangeNotifier? _scrollTick;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ticker = TickerMode.getValuesNotifier(context);
    if (ticker != _tickerMode) {
      _tickerMode?.removeListener(_scheduleCheck);
      _tickerMode = ticker..addListener(_scheduleCheck);
    }
    final tick = DiscoverScrollTick.maybeOf(context);
    if (tick != _scrollTick) {
      _scrollTick?.removeListener(_scheduleCheck);
      _scrollTick = tick?..addListener(_scheduleCheck);
    }
    final cache =
        DiscoverVideoScope.maybeOf(context) ??
        (_ownCache ??= DiscoverVideoCache());
    if (cache != _cache) {
      _cache?.removeListener(_onCacheChanged);
      _cache = cache..addListener(_onCacheChanged);
    }
    _attach();
  }

  @override
  void didUpdateWidget(_CardVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    _attach();
  }

  /// Pull-to-refresh cleared the cache: pick up the new entry.
  void _onCacheChanged() {
    if (!mounted) return;
    setState(_attach);
  }

  /// Connects to the cached video of this position (shared across scrolls).
  void _attach() {
    final entry = _cache!.entryFor(widget.index, widget.url);
    if (entry != _entry) {
      _entry?.removeListener(_onEntryChanged);
      _entry = entry..addListener(_onEntryChanged);
    }
    _scheduleCheck();
  }

  void _onEntryChanged() {
    if (!mounted) return;
    setState(() {});
    _scheduleCheck();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appActive = state == AppLifecycleState.resumed;
    _check();
  }

  bool _checkScheduled = false;

  /// Positions are final only after layout, so check after the frame.
  void _scheduleCheck() {
    if (_checkScheduled) return;
    _checkScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkScheduled = false;
      _check();
    });
  }

  /// Share of the card that is inside the screen (0..1).
  double _visibleFraction() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return 0;
    final size = box.size;
    if (size.isEmpty) return 0;
    final rect = MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & size,
    );
    final screen = Offset.zero & MediaQuery.sizeOf(context);
    final overlap = rect.intersect(screen);
    if (overlap.width <= 0 || overlap.height <= 0) return 0;
    return (overlap.width * overlap.height) / (rect.width * rect.height);
  }

  void _check() {
    final entry = _entry;
    if (!mounted || entry == null || entry.isDisposed) return;
    final active = (_tickerMode?.value.enabled ?? true) && _appActive;
    final fraction = active ? _visibleFraction() : 0.0;
    if (fraction > 0) entry.start();
    fraction > 0 ? entry.play() : entry.pause();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tickerMode?.removeListener(_scheduleCheck);
    _scrollTick?.removeListener(_scheduleCheck);
    _cache?.removeListener(_onCacheChanged);
    final entry = _entry;
    _entry = null;
    if (entry != null && !entry.isDisposed) {
      entry.removeListener(_onEntryChanged);
      // Card scrolled out of the grid: keep the player, just pause it.
      entry.pause();
    }
    _ownCache?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entry = _entry;
    final controller = entry == null || entry.isDisposed
        ? null
        : entry.controller;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.poster,
        if (controller != null)
          IgnorePointer(
            child: ClipRect(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: controller.value.size.width,
                  height: controller.value.size.height,
                  child: VideoPlayer(controller),
                ),
              ),
            ),
          ),
        // Small loader in the free corner while the video gets ready.
        if (controller == null && (entry?.isStarting ?? false))
          const Positioned(
            bottom: 12,
            right: 12,
            child: SizedBox(
              key: ValueKey('card-video-loading'),
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            ),
          ),
      ],
    );
  }
}
