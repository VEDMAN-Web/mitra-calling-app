import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/call/real_call_engine.dart';
import '../../../core/call/ringtone_service.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/network_image_fallback.dart';
import '../../../data/models/call_emoji.dart';
import '../../../data/repositories/discover_repository.dart';
import '../../video_call/view/call_emoji_overlay.dart';
import '../../video_call/view/continue_call_dialog.dart';
import '../../wallet/bloc/diamond_bloc.dart';
import '../bloc/real_call_bloc.dart';
import 'low_diamond_call_dialog.dart';

/// A real video call: the partner's live video (Agora) full screen, your
/// camera in a small window, and Mute / Flip / End. While calling or
/// connecting it shows the partner's photo and the status. It closes by
/// itself when the call ends (Home removes the route).
class RealCallScreen extends StatefulWidget {
  const RealCallScreen({
    super.key,
    required this.engine,
    this.continuePromptTimeout = const Duration(seconds: 15),
    this.openPurchaseDialog,
  });

  final RealCallEngine engine;
  final Duration continuePromptTimeout;
  final Future<int?> Function(BuildContext context)? openPurchaseDialog;

  static String _time(int seconds) =>
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

  @override
  State<RealCallScreen> createState() => _RealCallScreenState();
}

class _RealCallScreenState extends State<RealCallScreen> {
  bool _continueDialogOpen = false;
  ValueNotifier<bool>? _continueCancelSignal;
  bool _lowDiamondDialogOpen = false;
  ValueNotifier<bool>? _lowDiamondCancelSignal;
  RealCallState? _pendingLowDiamondState;
  final CallEmojiOverlayController _emojiController =
      CallEmojiOverlayController();
  List<CallEmoji> _emojis = const [];
  bool _emojiPickerOpen = false;
  Timer? _emojiAutoHideTimer;

  bool _startedRingtone = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadEmojis());
    if (context.read<RealCallBloc>().state.status == RealCallStatus.incoming) {
      _startedRingtone = true;
      unawaited(RingtoneService.instance.start());
    }
  }

  Future<void> _loadEmojis() async {
    try {
      final list = await context.read<DiscoverRepository>().getCallEmojis();
      if (!mounted || list.isEmpty) return;
      setState(() => _emojis = list);
    } catch (_) {
      // Optional UI enhancement: missing/failed fetch keeps emoji bar hidden.
    }
  }

  void _toggleEmojiPicker() {
    if (_emojis.isEmpty) return;
    final next = !_emojiPickerOpen;
    setState(() => _emojiPickerOpen = next);
    if (next) {
      _resetEmojiAutoHide();
    } else {
      _emojiAutoHideTimer?.cancel();
    }
  }

  void _resetEmojiAutoHide() {
    _emojiAutoHideTimer?.cancel();
    _emojiAutoHideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _emojiPickerOpen) {
        setState(() => _emojiPickerOpen = false);
      }
    });
  }

  void _onEmojiSelected(CallEmoji emoji) {
    _resetEmojiAutoHide();
    context.read<RealCallBloc>().add(RealCallEmojiSent(emoji));
  }

  @override
  void dispose() {
    if (_startedRingtone) {
      _startedRingtone = false;
      unawaited(RingtoneService.instance.stop());
    }
    _continueCancelSignal?.dispose();
    _continueCancelSignal = null;
    _lowDiamondCancelSignal?.dispose();
    _lowDiamondCancelSignal = null;
    _emojiAutoHideTimer?.cancel();
    _emojiController.dispose();
    super.dispose();
  }

  Future<void> _showContinuePrompt(RealCallState state) async {
    if (_continueDialogOpen || !mounted) return;
    final bloc = context.read<RealCallBloc>();
    if (!state.isCallActive || state.status != RealCallStatus.active) return;
    _continueDialogOpen = true;
    _continueCancelSignal?.dispose();
    final cancelSignal = ValueNotifier<bool>(false);
    _continueCancelSignal = cancelSignal;

    ContinueCallOutcome outcome = ContinueCallOutcome.ended;
    try {
      outcome = await showContinueCallDialog(
        context,
        partnerId: state.profile?.id ?? '',
        timeout: widget.continuePromptTimeout,
        cancelSignal: cancelSignal,
        openPurchaseDialog: widget.openPurchaseDialog,
        onContinueCheckingStarted: () {
          if (!bloc.isClosed) bloc.add(const RealCallContinueCheckStarted());
        },
        onDiamondBalanceUpdated: (balance) {
          if (!mounted) return;
          if (!bloc.isClosed) {
            bloc.add(RealCallDiamondBalanceSynced(balance));
          }
          try {
            final diamonds = context.read<DiamondBloc>();
            if (!diamonds.isClosed) {
              diamonds.add(DiamondBalanceUpdated(balance));
            }
          } catch (_) {}
        },
      );
    } finally {
      _continueDialogOpen = false;
      if (_continueCancelSignal == cancelSignal) {
        _continueCancelSignal = null;
      }
      cancelSignal.dispose();
    }

    if (!mounted || bloc.isClosed) return;
    if (!bloc.state.isCallActive || bloc.state.status != RealCallStatus.active) {
      _pendingLowDiamondState = null;
      return;
    }
    if (outcome == ContinueCallOutcome.continued) {
      bloc.add(const RealCallContinueConfirmed());
      final pendingLow = _pendingLowDiamondState;
      _pendingLowDiamondState = null;
      if (pendingLow != null) {
        final currentBalance =
            bloc.state.diamondBalance ?? pendingLow.lowDiamondBalance;
        if (currentBalance <= pendingLow.lowDiamondRequired) {
          await _showLowDiamondPrompt(bloc.state);
        }
      }
    } else {
      _pendingLowDiamondState = null;
      bloc.add(const RealCallContinueDeclined());
    }
  }

  Future<void> _showLowDiamondPrompt(RealCallState state) async {
    if (_lowDiamondDialogOpen || !mounted) return;
    if (_continueDialogOpen) {
      _pendingLowDiamondState = state;
      return;
    }
    final bloc = context.read<RealCallBloc>();
    if (!state.isCallActive || state.status != RealCallStatus.active) return;
    _lowDiamondDialogOpen = true;
    _lowDiamondCancelSignal?.dispose();
    final cancelSignal = ValueNotifier<bool>(false);
    _lowDiamondCancelSignal = cancelSignal;

    LowDiamondDialogOutcome outcome = LowDiamondDialogOutcome.continued;
    try {
      outcome = await showLowDiamondCallDialog(
        context,
        diamondBalance: state.lowDiamondBalance,
        requiredDiamonds: state.lowDiamondRequired,
        cancelSignal: cancelSignal,
        openPurchaseDialog: widget.openPurchaseDialog,
        onDiamondBalanceUpdated: (balance) {
          if (!mounted) return;
          if (!bloc.isClosed) {
            bloc.add(RealCallDiamondBalanceSynced(balance));
          }
          try {
            final diamonds = context.read<DiamondBloc>();
            if (!diamonds.isClosed) {
              diamonds.add(DiamondBalanceUpdated(balance));
            }
          } catch (_) {}
        },
      );
    } finally {
      _lowDiamondDialogOpen = false;
      if (_lowDiamondCancelSignal == cancelSignal) {
        _lowDiamondCancelSignal = null;
      }
      cancelSignal.dispose();
    }

    if (!mounted || bloc.isClosed) return;
    if (!bloc.state.isCallActive || bloc.state.status != RealCallStatus.active) {
      return;
    }
    if (outcome == LowDiamondDialogOutcome.ended) {
      bloc.add(const RealCallEndPressed());
    } else if (outcome == LowDiamondDialogOutcome.dismissed) {
      bloc.add(const RealCallLowDiamondDismissed());
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Back does not drop the call: End does.
      canPop: false,
      child: Scaffold(
        key: const ValueKey('real-call-screen'),
        backgroundColor: AppColors.vipDark,
        body: MultiBlocListener(
          listeners: [
            BlocListener<RealCallBloc, RealCallState>(
              listenWhen: (a, b) => a.status != b.status,
              listener: (_, state) {
                if (state.status == RealCallStatus.incoming) {
                  _startedRingtone = true;
                  unawaited(RingtoneService.instance.start());
                } else if (_startedRingtone) {
                  _startedRingtone = false;
                  unawaited(RingtoneService.instance.stop());
                }
              },
            ),
            BlocListener<RealCallBloc, RealCallState>(
              listenWhen: (a, b) =>
                  b.continueCallNotice != a.continueCallNotice &&
                  b.status == RealCallStatus.active,
              listener: (_, state) => _showContinuePrompt(state),
            ),
            BlocListener<RealCallBloc, RealCallState>(
              listenWhen: (a, b) =>
                  b.lowDiamondNotice != a.lowDiamondNotice &&
                  b.status == RealCallStatus.active,
              listener: (_, state) => _showLowDiamondPrompt(state),
            ),
            BlocListener<RealCallBloc, RealCallState>(
              listenWhen: (a, b) =>
                  b.emojiNotice != a.emojiNotice && b.lastEmoji != null,
              listener: (_, state) {
                final emoji = state.lastEmoji;
                if (emoji == null) return;
                _emojiController.spawn(
                  emoji,
                  fromPartner: state.lastEmojiFromPartner,
                );
              },
            ),
            BlocListener<RealCallBloc, RealCallState>(
              listenWhen: (a, b) => a.isCallActive && !b.isCallActive,
              listener: (context, _) {
                _pendingLowDiamondState = null;
                if (_continueDialogOpen) {
                  _continueCancelSignal?.value = true;
                }
                if (_lowDiamondDialogOpen) {
                  _lowDiamondCancelSignal?.value = true;
                }
                // Safety fallback: if RealCallScreen was pushed outside
                // HomeScreen (so HomeScreen._onRealCallChanged won't remove it),
                // close any dialogs above it and remove this route too.
                final selfRoute = ModalRoute.of(context);
                if (selfRoute != null && !selfRoute.isFirst) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!context.mounted) return;
                    final nav = Navigator.of(context, rootNavigator: true);
                    if (selfRoute.isActive) {
                      nav.popUntil((r) => r == selfRoute || r.isFirst);
                      if (selfRoute.isActive) nav.removeRoute(selfRoute);
                    }
                  });
                }
              },
            ),
          ],
          child: BlocBuilder<RealCallBloc, RealCallState>(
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
                    child: widget.engine.remoteView(remote),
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
                Positioned.fill(
                  child: FloatingEmojiOverlay(controller: _emojiController),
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
                                  if (state.status != RealCallStatus.active ||
                                      state.showTimer)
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
                                        _ => RealCallScreen._time(state.seconds),
                                      },
                                      style: AppTypography.caption.copyWith(
                                        color: Colors.white,
                                      ),
                                    ),
                                  if (state.isFreeCall) ...[
                                    const SizedBox(height: 6),
                                    Container(
                                      key: const ValueKey(
                                        'real-call-free-trial-pill',
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.online.withValues(
                                          alpha: 0.9,
                                        ),
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Text(
                                        AppStrings.freeTrialBanner(
                                          state.freeCallSeconds > 0
                                              ? state.freeCallSeconds
                                              : 30,
                                        ),
                                        style: AppTypography.caption.copyWith(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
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
                      else ...[
                        if (inChannel &&
                            _emojiPickerOpen &&
                            _emojis.isNotEmpty)
                          CallEmojiPickerBar(
                            emojis: _emojis,
                            onSelected: _onEmojiSelected,
                          ),
                        _Controls(
                          muted: state.isMuted,
                          canFlip: inChannel,
                          showEmoji: inChannel && _emojis.isNotEmpty,
                          emojiOpen: _emojiPickerOpen,
                          onEmojiToggle: _toggleEmojiPicker,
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
                        child: widget.engine.localView(),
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

/// Flip, Mute, Emoji (when active & configured), and End in the same rounded bar.
class _Controls extends StatelessWidget {
  const _Controls({
    required this.muted,
    required this.canFlip,
    required this.onMute,
    required this.onFlip,
    required this.onEnd,
    this.showEmoji = false,
    this.emojiOpen = false,
    this.onEmojiToggle,
  });

  final bool muted;
  final bool canFlip;
  final bool showEmoji;
  final bool emojiOpen;
  final VoidCallback onMute;
  final VoidCallback onFlip;
  final VoidCallback onEnd;
  final VoidCallback? onEmojiToggle;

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
          if (showEmoji)
            _Button(
              key: const ValueKey('real-call-emoji'),
              icon: Icons.emoji_emotions_rounded,
              label: AppStrings.callEmoji,
              active: emojiOpen,
              onTap: onEmojiToggle,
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
