import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/network_image_fallback.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../data/models/profile_model.dart';
import '../bloc/incoming_call_bloc.dart';

/// Full-screen fake incoming call: blurred photo, pulsing avatar, name and
/// Accept / Decline buttons. Accept opens the video call.
class IncomingCallScreen extends StatefulWidget {
  const IncomingCallScreen({super.key, required this.profile});

  final ProfileModel profile;

  @override
  State<IncomingCallScreen> createState() => _IncomingCallScreenState();
}

class _IncomingCallScreenState extends State<IncomingCallScreen>
    with SingleTickerProviderStateMixin {
  static const double _avatar = 150;

  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Respect the system "remove animations" setting.
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    final url = profile.imageUrl;
    // The call is ended by the bloc (decline / timeout), never by "back".
    return PopScope(
      canPop: false,
      child: Scaffold(
        key: const ValueKey('incoming-call'),
        backgroundColor: AppColors.vipDark,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Strongly blurred full-screen photo (scaled up to hide edges).
            ClipRect(
              child: Transform.scale(
                scale: 1.25,
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                  child: NetworkImageFallback(url: url),
                ),
              ),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x99000000),
                    Color(0x55200A3A),
                    Color(0xCC12081F),
                  ],
                ),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  const SizedBox(height: AppDimensions.xxl),
                  Text(
                    AppStrings.incomingCall,
                    key: const ValueKey('incoming-call-label'),
                    style: AppTypography.bodyBold.copyWith(
                      color: Colors.white70,
                      fontSize: 16,
                      letterSpacing: 1,
                    ),
                  ),
                  // Shrinks as a whole on small screens instead of overflowing.
                  Expanded(
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 340),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _PulsingAvatar(
                                animation: _pulse,
                                size: _avatar,
                                url: url,
                              ),
                              const SizedBox(height: AppDimensions.lg),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppDimensions.lg,
                                ),
                                child: Text(
                                  profile.name,
                                  key: const ValueKey('incoming-call-name'),
                                  maxLines: 2,
                                  textAlign: TextAlign.center,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.sectionTitle.copyWith(
                                    color: Colors.white,
                                    fontSize: 32,
                                    fontWeight: FontWeight.w800,
                                    shadows: const [
                                      Shadow(
                                        color: Colors.black54,
                                        blurRadius: 12,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppDimensions.xxxl,
                      0,
                      AppDimensions.xxxl,
                      AppDimensions.xxxl,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _CallButton(
                          key: const ValueKey('call-decline'),
                          label: AppStrings.callDecline,
                          color: const Color(0xFFE53935),
                          icon: Icons.call_end_rounded,
                          onTap: () => context.read<IncomingCallBloc>().add(
                            const IncomingCallDeclined(),
                          ),
                        ),
                        _CallButton(
                          key: const ValueKey('call-accept'),
                          label: AppStrings.callAccept,
                          color: const Color(0xFF2ECC71),
                          icon: Icons.call_rounded,
                          bounce: _pulse,
                          onTap: () => context.read<IncomingCallBloc>().add(
                            const IncomingCallAccepted(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Avatar with three soft rings that expand and fade out.
class _PulsingAvatar extends StatelessWidget {
  const _PulsingAvatar({
    required this.animation,
    required this.size,
    required this.url,
  });

  final Animation<double> animation;
  final double size;
  final String? url;

  @override
  Widget build(BuildContext context) {
    final area = size * 1.9;
    return SizedBox(
      width: area,
      height: area,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: animation,
            builder: (context, _) => CustomPaint(
              size: Size.square(area),
              painter: _RingsPainter(animation.value, size),
            ),
          ),
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: [
                BoxShadow(
                  color: AppColors.pinkDeep.withValues(alpha: 0.4),
                  blurRadius: 30,
                ),
              ],
            ),
            child: ClipOval(child: NetworkImageFallback(url: url)),
          ),
        ],
      ),
    );
  }
}

class _RingsPainter extends CustomPainter {
  _RingsPainter(this.t, this.avatarSize);

  final double t;
  final double avatarSize;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final start = avatarSize / 2;
    final end = size.width / 2;
    for (var i = 0; i < 3; i++) {
      final p = (t + i / 3) % 1.0;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = Colors.white.withValues(alpha: (1 - p) * 0.45);
      canvas.drawCircle(center, start + (end - start) * p, paint);
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.t != t;
}

class _CallButton extends StatelessWidget {
  const _CallButton({
    super.key,
    required this.label,
    required this.color,
    required this.icon,
    required this.onTap,
    this.bounce,
  });

  final String label;
  final Color color;
  final IconData icon;
  final VoidCallback onTap;

  /// When set, the button gently grows and shrinks to draw attention.
  final Animation<double>? bounce;

  @override
  Widget build(BuildContext context) {
    Widget circle = Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.5),
            blurRadius: 22,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Icon(icon, color: Colors.white, size: 34),
    );
    final bounce = this.bounce;
    if (bounce != null) {
      circle = AnimatedBuilder(
        animation: bounce,
        builder: (context, child) => Transform.scale(
          scale: 1 + 0.16 * (0.5 - (bounce.value - 0.5).abs()),
          child: child,
        ),
        child: circle,
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        PressableScale(onTap: onTap, child: circle),
        const SizedBox(height: AppDimensions.sm),
        Text(
          label,
          style: AppTypography.bodyBold.copyWith(
            color: Colors.white,
            fontSize: 14,
          ),
        ),
      ],
    );
  }
}
