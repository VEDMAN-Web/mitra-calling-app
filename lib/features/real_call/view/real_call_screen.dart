import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/call/real_call_engine.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/network_image_fallback.dart';
import '../bloc/real_call_bloc.dart';

/// A real video call: the partner's live video (Agora) full screen, your
/// camera in a small window, and Mute / Flip / End. While calling or
/// connecting it shows the partner's photo and the status. It closes by
/// itself when the call ends (Home removes the route).
class RealCallScreen extends StatelessWidget {
  const RealCallScreen({super.key, required this.engine});

  final RealCallEngine engine;

  static String _time(int seconds) =>
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Back does not drop the call: End does.
      canPop: false,
      child: Scaffold(
        key: const ValueKey('real-call-screen'),
        backgroundColor: AppColors.vipDark,
        body: BlocBuilder<RealCallBloc, RealCallState>(
          builder: (context, state) {
            final profile = state.profile;
            // For fake-partner calls publisherUid is the cloud publisher's
            // known UID. Use it as the initial remote uid so remoteView()
            // wires up as soon as the channel is active, without waiting for
            // onUserJoined — which may fire before onJoinChannelSuccess on
            // some devices, causing the event to be missed.
            final remote = state.remoteUid ?? state.publisherUid;
            final inChannel = state.status == RealCallStatus.active;
            return Stack(
              fit: StackFit.expand,
              children: [
                // Partner: their video once they are in the channel, else
                // their photo.
                if (inChannel && remote != null)
                  KeyedSubtree(
                    key: ValueKey('remote-$remote'),
                    child: engine.remoteView(remote),
                  )
                else if (profile != null)
                  NetworkImageFallback(url: profile.selfieUrl),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x99000000), Color(0x00000000)],
                      stops: [0, 0.35],
                    ),
                  ),
                ),
                SafeArea(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppDimensions.lg,
                          AppDimensions.md,
                          132,
                          0,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    profile?.name ?? '',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.sectionTitle.copyWith(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    key: const ValueKey('real-call-status'),
                                    switch (state.status) {
                                      RealCallStatus.starting =>
                                        AppStrings.realCallCalling,
                                      RealCallStatus.ringing =>
                                        AppStrings.realCallWaiting,
                                      RealCallStatus.incoming =>
                                        AppStrings.incomingCall,
                                      RealCallStatus.connecting =>
                                        AppStrings.realCallConnecting,
                                      _ => _time(state.seconds),
                                    },
                                    style: AppTypography.caption.copyWith(
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      if (state.status == RealCallStatus.incoming)
                        _IncomingControls(
                          onAccept: () => context.read<RealCallBloc>().add(
                            const RealCallAcceptPressed(),
                          ),
                          onDecline: () => context.read<RealCallBloc>().add(
                            const RealCallDeclinePressed(),
                          ),
                        )
                      else
                        _Controls(
                          muted: state.isMuted,
                          canFlip: inChannel,
                          onMute: () => context.read<RealCallBloc>().add(
                            const RealCallMuteToggled(),
                          ),
                          onFlip: () => context.read<RealCallBloc>().add(
                            const RealCallCameraFlipped(),
                          ),
                          onEnd: () => context.read<RealCallBloc>().add(
                            const RealCallEndPressed(),
                          ),
                        ),
                    ],
                  ),
                ),
                // Your camera, once the channel is joined.
                if (state.status == RealCallStatus.active ||
                    state.status == RealCallStatus.connecting)
                  Positioned(
                    top: MediaQuery.paddingOf(context).top + AppDimensions.md,
                    right: AppDimensions.lg,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        key: const ValueKey('real-call-self'),
                        width: 104,
                        height: 140,
                        decoration: BoxDecoration(
                          color: Colors.black,
                          border: Border.all(color: Colors.white, width: 2),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: engine.localView(),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Decline and Accept, in the same rounded bar as the other call controls,
/// for a `call:incoming` ringing on this device.
class _IncomingControls extends StatelessWidget {
  const _IncomingControls({required this.onAccept, required this.onDecline});

  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(
        AppDimensions.lg,
        0,
        AppDimensions.lg,
        AppDimensions.lg,
      ),
      padding: const EdgeInsets.all(AppDimensions.md),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _Button(
            key: const ValueKey('real-call-decline'),
            icon: Icons.call_end_rounded,
            label: AppStrings.callDecline,
            background: const Color(0xFFE53935),
            onTap: onDecline,
          ),
          _Button(
            key: const ValueKey('real-call-accept'),
            icon: Icons.call_rounded,
            label: AppStrings.callAccept,
            background: AppColors.online,
            onTap: onAccept,
          ),
        ],
      ),
    );
  }
}

/// Flip, Mute and End in the same rounded bar as the video call screen.
class _Controls extends StatelessWidget {
  const _Controls({
    required this.muted,
    required this.canFlip,
    required this.onMute,
    required this.onFlip,
    required this.onEnd,
  });

  final bool muted;
  final bool canFlip;
  final VoidCallback onMute;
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
      padding: const EdgeInsets.all(AppDimensions.md),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _Button(
            key: const ValueKey('real-call-flip'),
            icon: Icons.cameraswitch_rounded,
            label: AppStrings.callFlip,
            onTap: canFlip ? onFlip : null,
          ),
          _Button(
            key: const ValueKey('real-call-mute'),
            icon: muted ? Icons.mic_off_rounded : Icons.mic_rounded,
            label: muted ? AppStrings.callUnmute : AppStrings.callMute,
            active: muted,
            onTap: onMute,
          ),
          _Button(
            key: const ValueKey('real-call-end'),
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

class _Button extends StatelessWidget {
  const _Button({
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
    final bg =
        background ??
        (active ? Colors.white : Colors.white.withValues(alpha: 0.18));
    final fg = background != null
        ? Colors.white
        : (active ? AppColors.vipDark : Colors.white);
    return Opacity(
      opacity: onTap != null ? 1 : 0.45,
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
