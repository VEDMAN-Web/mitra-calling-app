import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/services/call_permissions.dart';
import '../../../core/services/video_call_engine.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/avatars.dart';
import '../../../core/widgets/call_earning_badge.dart';
import '../../../core/widgets/call_emoji_overlay.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../data/models/partner_user.dart';
import '../../../data/repositories/call_repository.dart';
import '../bloc/outgoing_call_bloc.dart';

/// A call the partner starts from the Users tab: ringing, then (once
/// accepted) the live video call. Pops itself once the call ends.
class OutgoingCallScreen extends StatelessWidget {
  const OutgoingCallScreen({super.key, required this.user});

  final PartnerUser user;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) => OutgoingCallBloc(
        user: user,
        repository: ctx.read<CallRepository>(),
        engine: ctx.read<VideoCallEngine>(),
        permissions: ctx.read<CallPermissions>(),
      )..add(const OutgoingCallStarted()),
      child: const _OutgoingCallView(),
    );
  }
}

class _OutgoingCallView extends StatefulWidget {
  const _OutgoingCallView();

  @override
  State<_OutgoingCallView> createState() => _OutgoingCallViewState();
}

class _OutgoingCallViewState extends State<_OutgoingCallView>
    with WidgetsBindingObserver {
  /// The screen must be popped exactly once; a second pop would remove the
  /// page underneath and leave a black screen.
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.paused &&
        state != AppLifecycleState.detached) {
      return;
    }
    final bloc = context.read<OutgoingCallBloc>();
    final phase = bloc.state.phase;
    // Skip `paused` while `starting` so system camera/mic permission prompts
    // don't abort the call; always end on `detached` (app kill).
    final shouldEnd = state == AppLifecycleState.detached
        ? (phase != OutgoingCallPhase.idle && phase != OutgoingCallPhase.ended)
        : (phase == OutgoingCallPhase.ringing || bloc.state.isInCall);
    if (shouldEnd) {
      bloc.add(const OutgoingCallHangUpRequested());
    }
  }

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<OutgoingCallBloc>();
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) bloc.add(const OutgoingCallHangUpRequested());
        },
        child: Scaffold(
          backgroundColor: AppColors.callControl,
          body: BlocConsumer<OutgoingCallBloc, OutgoingCallState>(
            listenWhen: (p, c) =>
                (p.phase != c.phase && c.phase == OutgoingCallPhase.ended) ||
                (p.noticeId != c.noticeId && c.notice != null),
            listener: (context, state) {
              if (state.phase != OutgoingCallPhase.ended) return;
              if (!context.mounted || _closed) return;
              _closed = true;
              final navigator = Navigator.of(context);
              final selfRoute = ModalRoute.of(context);
              // Pop any dialog/popup pushed on top of OutgoingCallScreen first
              // so Navigator.pop() always closes the full call screen too.
              if (selfRoute != null && selfRoute.isActive) {
                navigator.popUntil(
                  (route) => route == selfRoute || route.isFirst,
                );
              }
              if (state.unanswered) {
                // The page that started the call shows the "User is Busy"
                // dialog once this result comes back.
                if (navigator.canPop()) navigator.pop(true);
                return;
              }
              // Shown on the root ScaffoldMessenger before popping so it isn't
              // lost and the (about to be removed) context is not reused.
              if (state.notice != null) {
                ScaffoldMessenger.maybeOf(context)
                  ?..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      content: Text(state.notice!),
                      behavior: SnackBarBehavior.floating,
                      backgroundColor: state.noticeIsError
                          ? AppColors.decline
                          : AppColors.success,
                    ),
                  );
              }
              if (navigator.canPop()) navigator.pop();
            },
            builder: (context, state) => state.isInCall
                ? _LiveCallView(state: state)
                : _CallingView(state: state),
          ),
        ),
      ),
    );
  }
}

/// Starting / ringing: pulsing avatar, name, a single Cancel button.
class _CallingView extends StatelessWidget {
  const _CallingView({required this.state});

  final OutgoingCallState state;

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<OutgoingCallBloc>();
    final user = state.user;
    final photo = RingAvatar.imageFor(url: user.avatarUrl);
    return Stack(
      fit: StackFit.expand,
      children: [
        _Backdrop(photo: photo),
        SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 36),
              Text(
                AppStrings.videoCall,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.4,
                  color: Colors.white.withValues(alpha: 0.85),
                ),
              ),
              const Spacer(flex: 3),
              _PulsingAvatar(name: user.name, photo: photo),
              const SizedBox(height: 32),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(
                  user.name,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    color: AppColors.white,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                AppStrings.callingEllipsis,
                style: TextStyle(
                  fontSize: 15,
                  color: Colors.white.withValues(alpha: 0.85),
                ),
              ),
              const Spacer(flex: 4),
              _RoundCallButton(
                key: const Key('outgoing-call-cancel'),
                color: AppColors.decline,
                icon: Icons.call_end_rounded,
                label: AppStrings.callCancel,
                isLoading: state.isEnding,
                onTap: state.isEnding
                    ? null
                    : () => bloc.add(const OutgoingCallHangUpRequested()),
              ),
              const SizedBox(height: 56),
            ],
          ),
        ),
      ],
    );
  }
}

class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.photo});

  final ImageProvider? photo;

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
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xB33A1A4A), Color(0x994A1D5C), Color(0xE62A0E36)],
            ),
          ),
        ),
      ],
    );
  }
}

class _PulsingAvatar extends StatefulWidget {
  const _PulsingAvatar({required this.name, required this.photo});

  final String name;
  final ImageProvider? photo;

  @override
  State<_PulsingAvatar> createState() => _PulsingAvatarState();
}

class _PulsingAvatarState extends State<_PulsingAvatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat();

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const dimension = 220.0;
    const avatar = 150.0;
    return SizedBox.square(
      dimension: dimension,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: _pulse,
            builder: (context, _) {
              final t = _pulse.value;
              return Container(
                width: avatar + 150 * t,
                height: avatar + 150 * t,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.pinkSoft.withValues(alpha: 0.18 * (1 - t)),
                ),
              );
            },
          ),
          Container(
            width: avatar + 16,
            height: avatar + 16,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.purpleBright.withValues(alpha: 0.55),
              boxShadow: [
                BoxShadow(
                  color: AppColors.pink.withValues(alpha: 0.45),
                  blurRadius: 30,
                ),
              ],
            ),
          ),
          Container(
            width: avatar,
            height: avatar,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.white, width: 4),
            ),
            child: ClipOval(
              child: widget.photo == null
                  ? LetterAvatar(
                      name: widget.name,
                      size: avatar,
                      fontSize: 64,
                      background: AppColors.avatarTint,
                    )
                  : Image(
                      image: widget.photo!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => LetterAvatar(
                        name: widget.name,
                        size: avatar,
                        fontSize: 64,
                        background: AppColors.avatarTint,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoundCallButton extends StatelessWidget {
  const _RoundCallButton({
    super.key,
    required this.color,
    required this.icon,
    required this.label,
    required this.onTap,
    this.isLoading = false,
  });

  final Color color;
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      scale: 0.92,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.6),
                  blurRadius: 26,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: isLoading
                ? const Padding(
                    padding: EdgeInsets.all(24),
                    child: CircularProgressIndicator(
                      strokeWidth: 2.6,
                      color: AppColors.white,
                    ),
                  )
                : Icon(icon, size: 34, color: AppColors.white),
          ),
          const SizedBox(height: 12),
          Text(
            label,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.white,
            ),
          ),
        ],
      ),
    );
  }
}

/// Connecting / active: the user's video full screen, the partner's camera
/// The live call: the user's video full screen, this partner's camera
/// in a corner tile, floating emoji reactions, and Speaker / Flip / Mute /
/// React / End along the bottom.
class _LiveCallView extends StatefulWidget {
  const _LiveCallView({required this.state});

  final OutgoingCallState state;

  @override
  State<_LiveCallView> createState() => _LiveCallViewState();
}

class _LiveCallViewState extends State<_LiveCallView> {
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
    final bloc = context.read<OutgoingCallBloc>();
    final state = widget.state;
    final user = state.user;
    final photo = RingAvatar.imageFor(url: user.avatarUrl);
    final remoteUid = state.remoteUid;
    final channel = state.channel;
    return BlocListener<OutgoingCallBloc, OutgoingCallState>(
      listenWhen: (p, c) =>
          p.emojiSeq != c.emojiSeq && c.lastEmojiReaction != null,
      listener: (context, s) {
        setState(() => _emojiController.addReaction(s.lastEmojiReaction!));
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (remoteUid != null && channel != null && state.isRemoteCameraOn)
            engine.buildRemoteView(uid: remoteUid, channel: channel)
          else
            _WaitingBackdrop(
              name: user.name,
              photo: photo,
              cameraOff: remoteUid != null && !state.isRemoteCameraOn,
              message: state.isReconnecting
                  ? AppStrings.callReconnecting
                  : (remoteUid != null && !state.isRemoteCameraOn)
                  ? AppStrings.cameraIsOff
                  : AppStrings.callWaitingFor(user.name),
            ),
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
                              name: user.name,
                              photo: photo,
                              isRemoteMicMuted: !state.isRemoteMicOn,
                              status: state.isReconnecting
                                  ? AppStrings.callReconnecting
                                  : Formatters.duration(state.elapsedSeconds),
                            ),
                            CallEarningBadge(earnedPaise: state.earnedPaise),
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
                        bloc.add(OutgoingCallEmojiSent(item));
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                  _ControlBar(
                    state: state,
                    bloc: bloc,
                    pickerOpen: _showEmojiPicker,
                    onTogglePicker: _togglePicker,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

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
              if (cameraOff)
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
                )
              else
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
    required this.bloc,
    required this.pickerOpen,
    required this.onTogglePicker,
  });

  final OutgoingCallState state;
  final OutgoingCallBloc bloc;
  final bool pickerOpen;
  final VoidCallback onTogglePicker;

  @override
  Widget build(BuildContext context) {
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
                  key: const Key('outgoing-call-flip'),
                  icon: Icons.cameraswitch_rounded,
                  label: AppStrings.flip,
                  size: buttonSize,
                  onTap: () => bloc.add(const OutgoingCallCameraFlipped()),
                ),
              ),
              Expanded(
                child: _ControlButton(
                  key: const Key('outgoing-call-mute'),
                  icon: state.isMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                  label: AppStrings.mute,
                  isOn: state.isMuted,
                  size: buttonSize,
                  onTap: () => bloc.add(const OutgoingCallMuteToggled()),
                ),
              ),
              if (hasEmojis)
                Expanded(
                  child: _ControlButton(
                    key: const Key('outgoing-call-react'),
                    icon: Icons.emoji_emotions_rounded,
                    label: AppStrings.react,
                    isOn: pickerOpen,
                    size: buttonSize,
                    onTap: onTogglePicker,
                  ),
                ),
              Expanded(
                child: _ControlButton(
                  key: const Key('outgoing-call-end'),
                  icon: Icons.call_end_rounded,
                  label: AppStrings.end,
                  background: AppColors.callEnd,
                  size: buttonSize,
                  onTap: () => bloc.add(const OutgoingCallHangUpRequested()),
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
