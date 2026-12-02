import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/widgets/avatars.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../data/models/call_models.dart';
import '../../call/bloc/call_bloc.dart';

/// Ringing screen for a call from a user: blurred caller photo, pulsing
/// rings round the avatar, the caller's name, Decline and Accept.
class IncomingCallScreen extends StatelessWidget {
  const IncomingCallScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      // The call is answered or declined with the buttons; Back can't skip it.
      child: PopScope(
        canPop: false,
        child: Scaffold(
          backgroundColor: AppColors.purpleDeep,
          body: BlocBuilder<CallBloc, CallState>(
            buildWhen: (p, c) =>
                p.call != c.call || p.isResponding != c.isResponding,
            builder: (context, state) {
              final call = state.call;
              if (call == null) return const SizedBox.expand();
              return _IncomingCallView(
                call: call,
                isResponding: state.isResponding,
              );
            },
          ),
        ),
      ),
    );
  }
}

class _IncomingCallView extends StatelessWidget {
  const _IncomingCallView({required this.call, required this.isResponding});

  final IncomingCall call;
  final bool isResponding;

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<CallBloc>();
    final photo = RingAvatar.imageFor(url: call.callerAvatarUrl);
    return Stack(
      fit: StackFit.expand,
      children: [
        _CallerBackdrop(photo: photo),
        SafeArea(
          // Everything except the avatar needs about 360 dp, so the avatar
          // takes what's left (170–300): small or zoomed displays fit, and
          // anything smaller still scrolls instead of overflowing.
          child: LayoutBuilder(
            builder: (context, constraints) => FillScrollView(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  const SizedBox(height: 36),
                  Text(
                    AppStrings.incomingCall,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.4,
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
                  ),
                  const Spacer(flex: 3),
                  _PulsingAvatar(
                    name: call.callerName,
                    photo: photo,
                    dimension: (constraints.maxHeight - 360).clamp(
                      170.0,
                      300.0,
                    ),
                  ),
                  const SizedBox(height: 44),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Text(
                      call.callerName,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        color: AppColors.white,
                        shadows: [
                          Shadow(color: Color(0x66000000), blurRadius: 12),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(flex: 4),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 48),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _RoundCallButton(
                          key: const Key('call-decline'),
                          color: AppColors.decline,
                          icon: Icons.call_end_rounded,
                          label: AppStrings.decline,
                          onTap: isResponding
                              ? null
                              : () => bloc.add(const CallDeclineRequested()),
                        ),
                        _RoundCallButton(
                          key: const Key('call-accept'),
                          color: AppColors.accept,
                          icon: Icons.call_rounded,
                          label: AppStrings.accept,
                          isLoading: isResponding,
                          onTap: isResponding
                              ? null
                              : () => bloc.add(const CallAcceptRequested()),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 48),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The caller's photo, blurred and tinted purple (or the brand gradient
/// when there's no photo).
class _CallerBackdrop extends StatelessWidget {
  const _CallerBackdrop({required this.photo});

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

/// Avatar inside two thin rings, with a soft pulse rippling outwards.
class _PulsingAvatar extends StatefulWidget {
  const _PulsingAvatar({
    required this.name,
    required this.photo,
    this.dimension = 300,
  });

  final String name;
  final ImageProvider? photo;

  /// Outer size; everything inside scales with it (300 is full size).
  final double dimension;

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
    final k = widget.dimension / 300;
    final avatar = 150 * k;
    return SizedBox.square(
      dimension: widget.dimension,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: _pulse,
            builder: (context, _) {
              final t = _pulse.value;
              return Container(
                width: avatar + 150 * k * t,
                height: avatar + 150 * k * t,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.pinkSoft.withValues(alpha: 0.18 * (1 - t)),
                ),
              );
            },
          ),
          for (final size in [262.0 * k, 214.0 * k])
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.45),
                  width: 1.6,
                ),
              ),
            ),
          Container(
            width: avatar + 16 * k,
            height: avatar + 16 * k,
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
                      fontSize: 64 * k,
                      background: AppColors.avatarTint,
                    )
                  : Image(
                      image: widget.photo!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => LetterAvatar(
                        name: widget.name,
                        size: avatar,
                        fontSize: 64 * k,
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
