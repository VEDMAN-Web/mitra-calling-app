import 'dart:async';
import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:video_player/video_player.dart';

import '../../../core/config/startup_popups.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/media/microphone_service.dart';
import '../../../core/permissions/permission_service.dart';
import '../../../core/widgets/network_image_fallback.dart';
import '../../../data/models/partner_videos_response.dart';
import '../../../data/models/profile_model.dart';
import '../../../data/repositories/discover_repository.dart';
import '../../../data/repositories/permission_repository.dart';
import '../../incoming_call/bloc/incoming_call_bloc.dart';
import '../bloc/video_call_bloc.dart';

/// Full-screen video call after Accept: the partner's video fills the
/// screen, the user's front camera shows in a small floating window, and the
/// call ends by itself after [IncomingCallBloc.videoCallDuration] (the
/// IncomingCallBloc closes this screen). It cannot be ended by hand.
class VideoCallScreen extends StatelessWidget {
  const VideoCallScreen({
    super.key,
    required this.profile,
    this.videoIndex = 0,
    this.duration = const Duration(seconds: 30),
    this.microphone,
    this.onEnd,
    this.onDurationShown,
    this.videos,
  });

  final ProfileModel profile;

  /// [profile]'s videos when already fetched for this call; null: the
  /// screen fetches them.
  final PartnerVideosResponse? videos;

  /// Which partner video this call plays, and how long it lasts.
  final int videoIndex;
  final Duration duration;

  /// The microphone used while unmuted (tests pass a fake).
  final MicrophoneService? microphone;

  /// End was pressed, and the duration the timer shows each second. Null:
  /// both go to the [IncomingCallBloc] (the automatic incoming calls).
  /// A Discover video call passes its own.
  final VoidCallback? onEnd;
  final ValueChanged<int>? onDurationShown;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) => VideoCallBloc(
        repository: ctx.read<DiscoverRepository>(),
        partnerId: profile.id,
        videoIndex: videoIndex,
        preloaded: videos,
      )..add(const VideoCallStarted()),
      child: _VideoCallView(
        profile: profile,
        duration: duration,
        microphone: microphone,
        onEnd: onEnd,
        onDurationShown: onDurationShown,
      ),
    );
  }
}

class _VideoCallView extends StatefulWidget {
  const _VideoCallView({
    required this.profile,
    required this.duration,
    this.microphone,
    this.onEnd,
    this.onDurationShown,
  });

  final ProfileModel profile;
  final Duration duration;
  final MicrophoneService? microphone;
  final VoidCallback? onEnd;
  final ValueChanged<int>? onDurationShown;

  @override
  State<_VideoCallView> createState() => _VideoCallViewState();
}

class _VideoCallViewState extends State<_VideoCallView>
    with WidgetsBindingObserver {
  late final int _callSeconds = widget.duration.inSeconds;

  // Call timer.
  Timer? _ticker;
  int _elapsed = 0;

  // Partner video.
  VideoPlayerController? _video;
  bool _videoFailed = false;

  // Own camera.
  List<CameraDescription> _cameras = const [];
  CameraController? _camera;
  bool _cameraAllowed = false;
  bool _cameraUnavailable = false;
  bool _switchingCamera = false;

  // Own microphone: really open while unmuted, closed while muted.
  late final MicrophoneService _mic = widget.microphone ?? MicrophoneService();
  bool _micAllowed = false;

  // Controls.
  bool _muted = true;
  bool _speakerOn = true;

  bool _closed = false;

  /// End is ignored for [_endGuard] after the screen opens.
  static const Duration _endGuard = Duration(milliseconds: 800);
  bool _endArmed = false;
  Timer? _endGuardTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // One tick per second: 00:01, 00:02 ... 00:30.
    _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _elapsed = t.tick.clamp(0, _callSeconds));
      // The call log sends the duration shown here.
      if (!_closed) {
        final onDurationShown = widget.onDurationShown;
        if (onDurationShown != null) {
          onDurationShown(_elapsed);
        } else {
          context.read<IncomingCallBloc>().add(
            IncomingCallDurationShown(_elapsed),
          );
        }
      }
    });
    _endGuardTimer = Timer(_endGuard, () => _endArmed = true);
    _setUpCamera();
  }

  // ---------------------------------------------------------------- camera

  Future<void> _setUpCamera() async {
    final permissions = context.read<PermissionRepository>();
    final camera = await permissions.request(AppPermission.camera);
    final mic = await permissions.request(AppPermission.microphone);
    if (!mounted || _closed) return;
    setState(() {
      _cameraAllowed = camera == PermissionResult.granted;
      _micAllowed = mic == PermissionResult.granted;
    });
    // The call starts unmuted when the microphone is allowed.
    if (_micAllowed) await _setMuted(false);
    if (!mounted || _closed || !_cameraAllowed) return;
    try {
      _cameras = await availableCameras();
    } catch (_) {
      _cameras = const [];
    }
    if (!mounted || _closed) return;
    if (_cameras.isEmpty) {
      setState(() => _cameraUnavailable = true);
      return;
    }
    final front = _cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.front,
      orElse: () => _cameras.first,
    );
    await _openCamera(front);
  }

  Future<void> _openCamera(CameraDescription description) async {
    final controller = CameraController(
      description,
      ResolutionPreset.medium,
      enableAudio: false,
    );
    try {
      await controller.initialize();
    } catch (_) {
      await controller.dispose();
      if (mounted) setState(() => _cameraUnavailable = true);
      return;
    }
    if (!mounted || _closed) {
      await controller.dispose();
      return;
    }
    setState(() {
      _camera = controller;
      _cameraUnavailable = false;
    });
  }

  Future<void> _flipCamera() async {
    final current = _camera;
    if (current == null || _switchingCamera || _cameras.length < 2) return;
    _switchingCamera = true;
    final direction = current.description.lensDirection;
    final next = _cameras.firstWhere(
      (c) => c.lensDirection != direction,
      orElse: () => current.description,
    );
    if (next != current.description) {
      // Most phones cannot keep two cameras open: close this one first,
      // then open the other side.
      setState(() => _camera = null);
      await current.dispose();
      if (mounted && !_closed) await _openCamera(next);
    }
    _switchingCamera = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The camera must be released while the app is in the background.
    final camera = _camera;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      if (camera != null) {
        _camera = null;
        camera.dispose();
        if (mounted) setState(() {});
        _resumeWith = camera.description;
      }
      _video?.pause();
    } else if (state == AppLifecycleState.resumed) {
      final description = _resumeWith;
      _resumeWith = null;
      if (description != null && !_closed) _openCamera(description);
      _video?.play();
    }
  }

  CameraDescription? _resumeWith;

  // ----------------------------------------------------------- partner video

  Future<void> _startVideo(String url) async {
    if (_video != null || !context.read<StartupPopups>().profileVideo) return;
    final controller = VideoPlayerController.networkUrl(Uri.parse(url));
    _video = controller;
    try {
      await controller.initialize().timeout(const Duration(seconds: 25));
      if (!mounted || _closed) return;
      await controller.setLooping(true);
      await controller.setVolume(_speakerOn ? 1 : 0.3);
      await controller.play();
      if (!mounted) return;
      // Background "watched" report; playback does not wait for it.
      context.read<VideoCallBloc>().add(const VideoCallVideoPlaying());
      setState(() {});
    } catch (e) {
      // The URL was valid but the player could not open it: say why.
      debugPrint('[VIDEO CALL] playback failed for $url: $e');
      if (_video == controller) _video = null;
      unawaited(controller.dispose());
      if (mounted) setState(() => _videoFailed = true);
    }
  }

  /// Speaker on: the partner is heard through the loudspeaker.
  /// Speaker off: the loudspeaker is silent.
  void _toggleSpeaker() {
    setState(() => _speakerOn = !_speakerOn);
    _video?.setVolume(_speakerOn ? 1 : 0);
  }

  bool _micBusy = false;

  /// Unmute opens the real microphone, mute closes it.
  Future<void> _setMuted(bool muted) async {
    if (_micBusy) return;
    _micBusy = true;
    try {
      if (muted) {
        await _mic.stop();
        if (mounted) setState(() => _muted = true);
        return;
      }
      if (!_micAllowed) {
        final result = await context.read<PermissionRepository>().request(
          AppPermission.microphone,
        );
        _micAllowed = result == PermissionResult.granted;
      }
      final opened = _micAllowed && !_closed && await _mic.start();
      if (!mounted) return;
      setState(() => _muted = !opened);
      if (!opened) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(AppStrings.callMicUnavailable),
              behavior: SnackBarBehavior.floating,
              duration: Duration(seconds: 2),
            ),
          );
      }
    } finally {
      _micBusy = false;
    }
  }

  void _toggleMute() => _setMuted(!_muted);

  /// Hang up now. The call bloc closes this screen and resumes the schedule.
  void _onEndPressed() {
    if (_closed) return;
    // End sits where Accept was: ignore the Accept tap (or a quick double
    // tap) carrying over into the first moment of the call.
    if (!_endArmed) return;
    final onEnd = widget.onEnd;
    if (onEnd != null) return onEnd();
    context.read<IncomingCallBloc>().add(const IncomingCallHungUp());
  }

  @override
  void dispose() {
    _closed = true;
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    _endGuardTimer?.cancel();
    final video = _video;
    _video = null;
    video?.dispose();
    final camera = _camera;
    _camera = null;
    camera?.dispose();
    // Releases the microphone (only if this screen created it).
    if (widget.microphone == null) {
      _mic.dispose();
    } else {
      _mic.stop();
    }
    super.dispose();
  }

  // -------------------------------------------------------------------- UI

  static String _format(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    return PopScope(
      canPop: false,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: BlocListener<VideoCallBloc, VideoCallState>(
          listenWhen: (a, b) => a.status != b.status,
          listener: (context, state) {
            if (state.status == VideoCallStatus.ready) {
              _startVideo(state.videoUrl!);
            } else if (state.status == VideoCallStatus.failure) {
              setState(() => _videoFailed = true);
            }
          },
          child: Scaffold(
            key: const ValueKey('video-call'),
            backgroundColor: Colors.black,
            body: Stack(
              fit: StackFit.expand,
              children: [
                _PartnerVideo(
                  profile: profile,
                  controller: _video,
                  failed: _videoFailed,
                ),
                const IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0x99000000),
                          Color(0x00000000),
                          Color(0x00000000),
                          Color(0xB3000000),
                        ],
                        stops: [0, 0.25, 0.65, 1],
                      ),
                    ),
                  ),
                ),
                SafeArea(
                  child: Column(
                    children: [
                      _CallHeader(profile: profile, time: _format(_elapsed)),
                      const Spacer(),
                      _CallControls(
                        muted: _muted,
                        speakerOn: _speakerOn,
                        canFlip: _camera != null && _cameras.length > 1,
                        onMute: _toggleMute,
                        onSpeaker: _toggleSpeaker,
                        onFlip: _flipCamera,
                        onEnd: _onEndPressed,
                      ),
                    ],
                  ),
                ),
                _SelfPreview(
                  camera: _camera,
                  showCameraOff: !_cameraAllowed || _cameraUnavailable,
                  muted: _muted,
                  micLevel: _mic.level,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The partner's video, full screen. Until it plays (or if it cannot), the
/// partner's photo is shown blurred with a status line.
class _PartnerVideo extends StatelessWidget {
  const _PartnerVideo({
    required this.profile,
    required this.controller,
    required this.failed,
  });

  final ProfileModel profile;
  final VideoPlayerController? controller;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    if (c != null && c.value.isInitialized) {
      return FittedBox(
        key: const ValueKey('video-call-partner-video'),
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: c.value.size.width,
          height: c.value.size.height,
          child: VideoPlayer(c),
        ),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        ClipRect(
          child: Transform.scale(
            scale: 1.2,
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: NetworkImageFallback(url: profile.selfieUrl),
            ),
          ),
        ),
        const ColoredBox(color: Color(0x66000000)),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!failed)
                const SizedBox(
                  key: ValueKey('video-call-connecting'),
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.6,
                    color: Colors.white,
                  ),
                ),
              if (failed)
                const Icon(
                  Icons.videocam_off_rounded,
                  color: Colors.white70,
                  size: 34,
                ),
              const SizedBox(height: AppDimensions.md),
              Text(
                failed
                    ? AppStrings.videoCallVideoUnavailable
                    : AppStrings.videoCallConnecting,
                key: const ValueKey('video-call-status'),
                style: AppTypography.bodyBold.copyWith(color: Colors.white70),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Partner avatar, name, "Crush Calls video call" and the running time.
class _CallHeader extends StatelessWidget {
  const _CallHeader({required this.profile, required this.time});

  final ProfileModel profile;
  final String time;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.lg,
        AppDimensions.md,
        // Room for the floating self-preview on the right.
        132,
        0,
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: ClipOval(
              child: NetworkImageFallback(url: profile.selfieUrl),
            ),
          ),
          const SizedBox(width: AppDimensions.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.sectionTitle.copyWith(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    const Icon(
                      Icons.lock_rounded,
                      size: 11,
                      color: Colors.white70,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        AppStrings.videoCallLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.caption.copyWith(
                          color: Colors.white70,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppDimensions.sm),
                    Text(
                      time,
                      key: const ValueKey('video-call-timer'),
                      style: AppTypography.bodyBold.copyWith(
                        color: Colors.white,
                        fontSize: 13,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The user's own camera in a small rounded window (top right).
class _SelfPreview extends StatelessWidget {
  const _SelfPreview({
    required this.camera,
    required this.showCameraOff,
    required this.muted,
    required this.micLevel,
  });

  final CameraController? camera;
  final bool showCameraOff;
  final bool muted;

  /// Live microphone loudness (0..1) while unmuted.
  final ValueListenable<double> micLevel;

  static const double _width = 108;
  static const double _height = 156;

  @override
  Widget build(BuildContext context) {
    final c = camera;
    Widget content;
    if (c != null && c.value.isInitialized) {
      final preview = c.value.previewSize;
      content = preview == null
          ? CameraPreview(c)
          : FittedBox(
              fit: BoxFit.cover,
              clipBehavior: Clip.hardEdge,
              // previewSize is landscape; the window is portrait.
              child: SizedBox(
                width: preview.height,
                height: preview.width,
                child: CameraPreview(c),
              ),
            );
    } else {
      content = ColoredBox(
        color: AppColors.vipDarkSoft,
        child: Center(
          child: showCameraOff
              ? const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.videocam_off_rounded,
                      color: Colors.white70,
                      size: 24,
                    ),
                    SizedBox(height: 6),
                    Text(
                      AppStrings.videoCallCameraOff,
                      style: TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                  ],
                )
              : const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                ),
        ),
      );
    }
    return Positioned(
      top: MediaQuery.paddingOf(context).top + AppDimensions.md,
      right: AppDimensions.lg,
      child: Container(
        key: const ValueKey('video-call-self-preview'),
        width: _width,
        height: _height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
          border: Border.all(color: Colors.white.withValues(alpha: 0.85)),
          boxShadow: const [
            BoxShadow(color: Color(0x66000000), blurRadius: 14),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppDimensions.radiusLg - 1),
          child: Stack(
            fit: StackFit.expand,
            children: [
              content,
              Positioned(
                left: 6,
                bottom: 6,
                child: muted
                    ? const CircleAvatar(
                        key: ValueKey('self-mic-off'),
                        radius: 11,
                        backgroundColor: Color(0x99000000),
                        child: Icon(
                          Icons.mic_off_rounded,
                          size: 13,
                          color: Colors.white,
                        ),
                      )
                    : _MicLevel(level: micLevel),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CallControls extends StatelessWidget {
  const _CallControls({
    required this.muted,
    required this.speakerOn,
    required this.canFlip,
    required this.onMute,
    required this.onSpeaker,
    required this.onFlip,
    required this.onEnd,
  });

  final bool muted;
  final bool speakerOn;
  final bool canFlip;
  final VoidCallback onMute;
  final VoidCallback onSpeaker;
  final VoidCallback onFlip;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(
        AppDimensions.lg,
        0,
        AppDimensions.lg,
        AppDimensions.lg,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.md,
        vertical: AppDimensions.md,
      ),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _ControlButton(
            key: const ValueKey('call-speaker'),
            icon: speakerOn
                ? Icons.volume_up_rounded
                : Icons.volume_down_rounded,
            label: AppStrings.callSpeaker,
            active: speakerOn,
            onTap: onSpeaker,
          ),
          _ControlButton(
            key: const ValueKey('call-flip'),
            icon: Icons.cameraswitch_rounded,
            label: AppStrings.callFlip,
            active: false,
            onTap: canFlip ? onFlip : null,
          ),
          _ControlButton(
            key: const ValueKey('call-mute'),
            icon: muted ? Icons.mic_off_rounded : Icons.mic_rounded,
            label: muted ? AppStrings.callUnmute : AppStrings.callMute,
            active: muted,
            onTap: onMute,
          ),
          _ControlButton(
            key: const ValueKey('call-end'),
            icon: Icons.call_end_rounded,
            label: AppStrings.callEnd,
            background: const Color(0xFFE53935),
            onTap: onEnd,
          ),
        ],
      ),
    );
  }
}

class _ControlButton extends StatelessWidget {
  const _ControlButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.background,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool active;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final bg =
        background ??
        (active ? Colors.white : Colors.white.withValues(alpha: 0.18));
    final fg = background != null
        ? Colors.white
        : (active ? AppColors.vipDark : Colors.white);
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: bg,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: 54,
                height: 54,
                child: Icon(icon, color: fg, size: 26),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: AppTypography.caption.copyWith(
              color: Colors.white,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

/// Mic icon with three bars that follow the live microphone level.
class _MicLevel extends StatelessWidget {
  const _MicLevel({required this.level});

  final ValueListenable<double> level;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('self-mic-on'),
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: const Color(0x99000000),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.mic_rounded, size: 13, color: Colors.white),
          const SizedBox(width: 3),
          ValueListenableBuilder<double>(
            valueListenable: level,
            builder: (context, value, _) => Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < 3; i++)
                  Container(
                    margin: const EdgeInsets.only(left: 1.5),
                    width: 3,
                    height: 3 + 9 * ((value * 3 - i).clamp(0.0, 1.0)),
                    decoration: BoxDecoration(
                      color: AppColors.online,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
