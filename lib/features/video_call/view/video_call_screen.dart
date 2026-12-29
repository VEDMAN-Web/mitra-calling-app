import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/services/video_call_engine.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/avatars.dart';
import '../../../core/widgets/call_earning_badge.dart';
import '../../../core/widgets/call_emoji_overlay.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../call/bloc/call_bloc.dart';

/// The live call: the caller's video full screen, the partner's camera in a
/// corner tile, the caller and timer top left, floating emoji reactions, and
/// Speaker / Flip / Mute / React / End along the bottom.
class VideoCallScreen extends StatefulWidget {
  const VideoCallScreen({super.key});

  @override
  State<VideoCallScreen> createState() => _VideoCallScreenState();
}

class _VideoCallScreenState extends State<VideoCallScreen> {
  final _emojiController = CallEmojiController();
  bool _showEmojiPicker = false;
  Timer? _pickerTimer;

  void _togglePicker() {
    setState(() => _showEmojiPicker = !_showEmojiPicker);
    if (_showEmojiPicker) {
      _resetPickerTimer();
    } else {
      _pickerTimer?.cancel();
    }
  }

  void _resetPickerTimer() {
    _pickerTimer?.cancel();
    _pickerTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _showEmojiPicker) {
        setState(() => _showEmojiPicker = false);
      }
    });
  }

  @override
  void dispose() {
    _pickerTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final engine = context.read<VideoCallEngine>();
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      // Leaving the call is only through End, so Back can't drop it silently.
      child: PopScope(
        canPop: false,
        child: Scaffold(
          backgroundColor: AppColors.callControl,
          body: BlocConsumer<CallBloc, CallState>(
            listenWhen: (p, c) =>
                p.emojiSeq != c.emojiSeq && c.lastEmojiReaction != null,
            listener: (context, state) {
              setState(
                () => _emojiController.addReaction(state.lastEmojiReaction!),
              );
            },
            builder: (context, state) {
              final call = state.call;
              if (call == null) return const SizedBox.expand();
              final photo = RingAvatar.imageFor(url: call.callerAvatarUrl);
              final remoteUid = state.remoteUid;
              final channel = state.channel;
              return Stack(
                fit: StackFit.expand,
                children: [
                  if (remoteUid != null &&
                      channel != null &&
                      state.isRemoteCameraOn)
                    engine.buildRemoteView(uid: remoteUid, channel: channel)
                  else
                    _WaitingBackdrop(
                      name: call.callerName,
                      photo: photo,
                      cameraOff: remoteUid != null && !state.isRemoteCameraOn,
                      message: state.isReconnecting
                          ? AppStrings.callReconnecting
                          : (remoteUid != null && !state.isRemoteCameraOn)
                          ? AppStrings.cameraIsOff
                          : state.phase == CallPhase.connecting
                          ? AppStrings.callConnecting
                          : AppStrings.callWaitingFor(call.callerName),
                    ),
                  // Keeps the header and controls readable on bright video.
                  const IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x66000000),
                            Color(0x00000000),
                            Color(0x00000000),
                            Color(0x59000000),
                          ],
                          stops: [0, 0.2, 0.75, 1],
                        ),
                      ),
                    ),
                  ),
                  CallEmojiOverlay(
                    items: _emojiController.items,
                    onDone: (id) {
                      if (mounted) {
                        setState(() => _emojiController.removeById(id));
                      }
                    },
                  ),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _CallHeader(
                                      name: call.callerName,
                                      photo: photo,
                                      isRemoteMicMuted: !state.isRemoteMicOn,
                                      status: state.isReconnecting
                                          ? AppStrings.callReconnecting
                                          : Formatters.duration(
                                              state.elapsedSeconds,
                                            ),
                                    ),
                                    CallEarningBadge(
                                      earnedPaise: state.earnedPaise,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              _LocalPreview(
                                engine: engine,
                                isMuted: state.isMuted,
                                isCameraOn: state.isCameraOn,
                                show: state.isInCall,
                              ),
                            ],
                          ),
                          const Spacer(),
                          if (state.emojis.isNotEmpty && _showEmojiPicker) ...[
                            CallEmojiPickerBar(
                              emojis: state.emojis,
                              onEmojiSelected: (item) {
                                _resetPickerTimer();
                                context.read<CallBloc>().add(
                                  CallEmojiSent(item),
                                );
                              },
                            ),
                            const SizedBox(height: 12),
                          ],
                          _ControlBar(
                            state: state,
                            pickerOpen: _showEmojiPicker,
                            onTogglePicker: _togglePicker,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Before the caller's video arrives: their photo blurred, with a status.
class _WaitingBackdrop extends StatelessWidget {
  const _WaitingBackdrop({
    required this.name,
    required this.photo,
    required this.message,
    this.cameraOff = false,
  });

  final String name;
  final ImageProvider? photo;
  final String message;
  final bool cameraOff;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(gradient: AppColors.incomingCallGradient),
        ),
        if (photo != null)
          ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
            child: Image(
              image: photo!,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        const ColoredBox(color: Color(0x80200C2C)),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RingAvatar(image: photo, size: 110, ringWidth: 3),
              const SizedBox(height: 18),
              if (cameraOff) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x99000000),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.videocam_off_rounded,
                        size: 16,
                        color: AppColors.white,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        message,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ] else
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Caller photo, name, and "🔒 Mitra video call  00:19".
class _CallHeader extends StatelessWidget {
  const _CallHeader({
    required this.name,
    required this.photo,
    required this.status,
    this.isRemoteMicMuted = false,
  });

  final String name;
  final ImageProvider? photo;
  final String status;
  final bool isRemoteMicMuted;

  @override
  Widget build(BuildContext context) {
    const shadow = [Shadow(color: Color(0x80000000), blurRadius: 8)];
    return Row(
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.white, width: 2),
          ),
          child: ClipOval(
            child: photo == null
                ? LetterAvatar(name: name, size: 42, fontSize: 18)
                : Image(
                    image: photo!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) =>
                        LetterAvatar(name: name, size: 42, fontSize: 18),
                  ),
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColors.white,
                        shadows: shadow,
                      ),
                    ),
                  ),
                  if (isRemoteMicMuted) ...[
                    const SizedBox(width: 6),
                    Container(
                      key: const Key('remote-mic-muted-badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xB3000000),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.mic_off_rounded,
                            size: 11,
                            color: AppColors.decline,
                          ),
                          SizedBox(width: 3),
                          Text(
                            AppStrings.micMuted,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppColors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.lock_rounded,
                    size: 12,
                    color: AppColors.white,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      '${AppStrings.mitraVideoCall}   $status',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.white,
                        shadows: shadow,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The partner's own camera, top right, with a mic indicator.
class _LocalPreview extends StatelessWidget {
  const _LocalPreview({
    required this.engine,
    required this.isMuted,
    required this.isCameraOn,
    required this.show,
  });

  final VideoCallEngine engine;
  final bool isMuted;
  final bool isCameraOn;
  final bool show;

  @override
  Widget build(BuildContext context) {
    final width = (MediaQuery.sizeOf(context).width * 0.28).clamp(96.0, 132.0);
    return Container(
      width: width,
      height: width * 1.4,
      decoration: BoxDecoration(
        color: const Color(0xFF2A1A36),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
        boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 14)],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (show && isCameraOn)
            engine.buildLocalView()
          else
            const Center(
              child: Icon(
                Icons.videocam_off_rounded,
                key: Key('local-camera-off'),
                color: Colors.white70,
                size: 28,
              ),
            ),
          Positioned(
            left: 8,
            top: 8,
            child: Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: const Color(0x99000000),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                isMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                size: 14,
                color: isMuted ? AppColors.decline : AppColors.online,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ControlBar extends StatelessWidget {
  const _ControlBar({
    required this.state,
    required this.pickerOpen,
    required this.onTogglePicker,
  });

  final CallState state;
  final bool pickerOpen;
  final VoidCallback onTogglePicker;

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<CallBloc>();
    final hasEmojis = state.emojis.isNotEmpty;
    final buttonSize = hasEmojis ? 48.0 : 54.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 16, 8, 12),
          color: const Color(0x8C1A1022),
          child: Row(
            children: [
              Expanded(
                child: _ControlButton(
                  key: const Key('call-flip'),
                  icon: Icons.cameraswitch_rounded,
                  label: AppStrings.flip,
                  size: buttonSize,
                  onTap: () => bloc.add(const CallCameraFlipped()),
                ),
              ),
              Expanded(
                child: _ControlButton(
                  key: const Key('call-mute'),
                  icon: state.isMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                  label: AppStrings.mute,
                  isOn: state.isMuted,
                  size: buttonSize,
                  onTap: () => bloc.add(const CallMuteToggled()),
                ),
              ),
              if (hasEmojis)
                Expanded(
                  child: _ControlButton(
                    key: const Key('call-react'),
                    icon: Icons.emoji_emotions_rounded,
                    label: AppStrings.react,
                    isOn: pickerOpen,
                    size: buttonSize,
                    onTap: onTogglePicker,
                  ),
                ),
              Expanded(
                child: _ControlButton(
                  key: const Key('call-end'),
                  icon: Icons.call_end_rounded,
                  label: AppStrings.end,
                  background: AppColors.callEnd,
                  size: buttonSize,
                  onTap: () => bloc.add(const CallHangUpRequested()),
                ),
              ),
            ],
          ),
        ),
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
    this.isOn = false,
    this.background,
    this.size = 54,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// Highlighted (white disc, dark icon), e.g. while muted.
  final bool isOn;
  final Color? background;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fill =
        background ??
        (isOn ? AppColors.white : Colors.white.withValues(alpha: 0.18));
    final iconColor = background != null || !isOn
        ? AppColors.white
        : AppColors.callControl;
    return PressableScale(
      onTap: onTap,
      scale: 0.9,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: size,
            height: size,
            decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
            child: Icon(icon, size: size * 0.48, color: iconColor),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: size < 50 ? 10.5 : 12,
              color: AppColors.white,
            ),
          ),
        ],
      ),
    );
  }
}
