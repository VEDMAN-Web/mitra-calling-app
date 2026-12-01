import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_images.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../data/models/gift_record.dart';
import '../../../data/repositories/partner_repository.dart';
import '../bloc/video_call_bloc.dart';

class VideoCallScreen extends StatelessWidget {
  const VideoCallScreen({super.key, required this.callerName});

  final String callerName;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) => VideoCallBloc(
        repository: ctx.read<PartnerRepository>(),
        callerName: callerName,
      )..add(const VideoCallStarted()),
      child: BlocListener<VideoCallBloc, VideoCallState>(
        listenWhen: (p, c) => !p.hasEnded && c.hasEnded,
        listener: (context, _) => Navigator.of(context).maybePop(),
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: Scaffold(
            backgroundColor: AppColors.callControl,
            body: BlocBuilder<VideoCallBloc, VideoCallState>(
              builder: (context, state) =>
                  _CallLayout(callerName: callerName, state: state),
            ),
          ),
        ),
      ),
    );
  }
}

class _CallLayout extends StatelessWidget {
  const _CallLayout({required this.callerName, required this.state});

  final String callerName;
  final VideoCallState state;

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<VideoCallBloc>();
    final soft = Colors.white.withValues(alpha: 0.9);
    final tileWidth = (MediaQuery.sizeOf(context).width * 0.27).clamp(
      90.0,
      130.0,
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        // Partner's own camera, full screen.
        AnimatedOpacity(
          duration: const Duration(milliseconds: 250),
          opacity: state.isCameraOn ? 1 : 0,
          child: Image.asset(
            AppImages.partnerPortrait,
            fit: BoxFit.cover,
            alignment: const Alignment(0, -0.3),
          ),
        ),
        // Legibility scrims.
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x99301A48),
                Color(0x00301A48),
                Color(0x00301A48),
                Color(0xE6231030),
              ],
              stops: [0, 0.22, 0.6, 1],
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(19, 20, 19, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _Pill(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 9,
                            height: 9,
                            decoration: const BoxDecoration(
                              color: AppColors.white,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${AppStrings.live} • '
                            '${Formatters.duration(state.elapsedSeconds)}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    _Pill(
                      child: Text(
                        '${AppStrings.todayKpiPrefix}${state.kpiMinutes} min',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.kpiGold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 32),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 300),
                          child: state.showGiftBanner && state.lastGift != null
                              ? _GiftBanner(gift: state.lastGift!)
                              : const SizedBox.shrink(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    _RemoteTile(name: callerName, width: tileWidth),
                  ],
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.only(left: 11, bottom: 16),
                  child: Text(
                    '${AppStrings.userPrefix}$callerName • online',
                    style: const TextStyle(
                      fontSize: 15,
                      color: AppColors.white,
                    ),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: _ControlButton(
                        emoji: state.isMuted ? '🔇' : '🎙️',
                        label: state.isMuted
                            ? AppStrings.unmute
                            : AppStrings.mute,
                        onTap: () => bloc.add(const VideoCallMuteToggled()),
                      ),
                    ),
                    const SizedBox(width: 30),
                    Expanded(
                      child: _ControlButton(
                        emoji: '🎁',
                        label: AppStrings.gifts,
                        onTap: () => bloc.add(const VideoCallGiftsTapped()),
                      ),
                    ),
                    const SizedBox(width: 30),
                    Expanded(
                      child: _ControlButton(
                        emoji: '📷',
                        label: AppStrings.cam,
                        dimmed: !state.isCameraOn,
                        onTap: () => bloc.add(const VideoCallCameraToggled()),
                      ),
                    ),
                    const SizedBox(width: 30),
                    Expanded(
                      child: _ControlButton(
                        emoji: '☎️',
                        label: AppStrings.end,
                        background: AppColors.callEnd,
                        onTap: () => bloc.add(const VideoCallEnded()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  AppStrings.liveCallFooter,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10.5, color: soft),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Flexible + scale-down so both top pills fit on narrow phones.
    return Flexible(
      child: Container(
        height: 35,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: AppColors.callControl.withValues(alpha: 0.75),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Align(
          widthFactor: 1,
          child: FittedBox(fit: BoxFit.scaleDown, child: child),
        ),
      ),
    );
  }
}

class _GiftBanner extends StatelessWidget {
  const _GiftBanner({required this.gift});

  final GiftRecord gift;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 18, 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${gift.emoji} ${gift.name}${AppStrings.receivedSuffix}',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: AppColors.purpleMid,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '+${Formatters.rupees(gift.bonus)}${AppStrings.bonusAddedSuffix}',
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: AppColors.success,
            ),
          ),
        ],
      ),
    );
  }
}

/// The user's video tile (users have no photo, so it shows their initial).
class _RemoteTile extends StatelessWidget {
  const _RemoteTile({required this.name, required this.width});

  final String name;
  final double width;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: width * 1.36,
      decoration: BoxDecoration(
        gradient: AppColors.remoteTileGradient,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.white, width: 3),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            name.isEmpty ? '?' : name.characters.first.toUpperCase(),
            style: TextStyle(
              fontSize: width * 0.44,
              height: 1,
              fontWeight: FontWeight.w800,
              color: AppColors.white,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _ControlButton extends StatelessWidget {
  const _ControlButton({
    required this.emoji,
    required this.label,
    required this.onTap,
    this.background,
    this.dimmed = false,
  });

  final String emoji;
  final String label;
  final VoidCallback onTap;
  final Color? background;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      scale: 0.92,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: dimmed ? 0.5 : 1,
        child: Container(
          height: 70,
          decoration: BoxDecoration(
            color: background ?? AppColors.callControl.withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(emoji, style: const TextStyle(fontSize: 22, height: 1)),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: AppColors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
