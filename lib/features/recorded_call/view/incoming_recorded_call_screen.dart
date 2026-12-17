import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/coin_icon.dart';
import '../../../core/widgets/network_image_fallback.dart';
import '../../../core/widgets/recorded_video_badge.dart';
import '../../../core/widgets/status_indicator.dart';
import '../../../data/models/profile_model.dart';

/// Ringing screen of an automatic recorded-video call. Shows the partner's
/// profile image, name/age, languages/bio, recorded-video notice, and pricing
/// before Accept; nothing is connected or billed until Receive is tapped.
/// Unanswered for [ringTimeout], it declines itself.
class IncomingRecordedCallScreen extends StatefulWidget {
  const IncomingRecordedCallScreen({
    super.key,
    required this.profile,
    required this.onAccept,
    required this.onDecline,
  });

  static const Duration ringTimeout = Duration(seconds: 10);

  final ProfileModel profile;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  State<IncomingRecordedCallScreen> createState() =>
      _IncomingRecordedCallScreenState();
}

class _IncomingRecordedCallScreenState extends State<IncomingRecordedCallScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat();

  late final Timer _timeout = Timer(
    IncomingRecordedCallScreen.ringTimeout,
    _handleDecline,
  );

  bool _handled = false;

  void _handleAccept() {
    if (_handled) return;
    _handled = true;
    _timeout.cancel();
    widget.onAccept();
  }

  void _handleDecline() {
    if (_handled) return;
    _handled = true;
    _timeout.cancel();
    widget.onDecline();
  }

  @override
  void initState() {
    super.initState();
    _timeout;
  }

  @override
  void dispose() {
    _timeout.cancel();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    final photoUrl = profile.selfieUrl ?? profile.imageUrl;
    // The real price from the API, or none at all: never a made-up one.
    final price = profile.hasCallPricing
        ? AppStrings.recordedCallPrice(
            profile.callDiamonds!,
            profile.callMinutes!,
          )
        : AppStrings.recordedCallPriceUnavailable;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleDecline();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          key: const ValueKey('incoming-recorded-call-screen'),
          backgroundColor: AppColors.vipDark,
          body: Stack(
            fit: StackFit.expand,
            children: [
              if (photoUrl != null)
                ClipRect(
                  child: Transform.scale(
                    scale: 1.18,
                    child: ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                      child: NetworkImageFallback(url: photoUrl),
                    ),
                  ),
                ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      AppColors.purpleDeep.withValues(alpha: 0.78),
                      AppColors.purpleMid.withValues(alpha: 0.68),
                      AppColors.vipDark.withValues(alpha: 0.90),
                    ],
                    stops: const [0.0, 0.48, 1.0],
                  ),
                ),
              ),
              SafeArea(
                child: LayoutBuilder(
                  // Scrolls on screens too short for everything.
                  builder: (context, constraints) => SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppDimensions.xl,
                          AppDimensions.lg,
                          AppDimensions.xl,
                          AppDimensions.xl,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _TopCallBadge(isOnline: profile.isOnline),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(height: AppDimensions.lg),
                                _PulsingAvatar(pulse: _pulse, url: photoUrl),
                                const SizedBox(height: AppDimensions.lg),
                                Text(
                                  profile.title,
                                  textAlign: TextAlign.center,
                                  style: AppTypography.sectionTitle.copyWith(
                                    color: Colors.white,
                                    fontSize: 28,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                if (profile.languages.isNotEmpty) ...[
                                  const SizedBox(height: AppDimensions.sm),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    alignment: WrapAlignment.center,
                                    children: [
                                      for (final lang in profile.languages.take(3))
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.white.withValues(
                                              alpha: 0.14,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              AppDimensions.radiusPill,
                                            ),
                                            border: Border.all(
                                              color: Colors.white.withValues(
                                                alpha: 0.22,
                                              ),
                                            ),
                                          ),
                                          child: Text(
                                            lang,
                                            style: AppTypography.captionSmall
                                                .copyWith(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                                if (profile.bio.trim().isNotEmpty) ...[
                                  const SizedBox(height: AppDimensions.sm),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: AppDimensions.md,
                                    ),
                                    child: Text(
                                      profile.bio.trim(),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: AppTypography.body.copyWith(
                                        color: Colors.white.withValues(
                                          alpha: 0.84,
                                        ),
                                        fontSize: 13.5,
                                        height: 1.35,
                                      ),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: AppDimensions.md),
                                const RecordedVideoBadge(),
                                const SizedBox(height: AppDimensions.md),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppDimensions.lg,
                                    vertical: AppDimensions.sm + 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.28),
                                    borderRadius: BorderRadius.circular(
                                      AppDimensions.radiusPill,
                                    ),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.18,
                                      ),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (profile.hasCallPricing) ...[
                                        const CoinIcon(size: 16),
                                        const SizedBox(width: 6),
                                      ],
                                      Flexible(
                                        child: Text(
                                          price,
                                          key: const ValueKey(
                                            'recorded-call-price',
                                          ),
                                          textAlign: TextAlign.center,
                                          style: AppTypography.bodyBold
                                              .copyWith(
                                                color: Colors.white,
                                                fontSize: 13,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: AppDimensions.lg),
                              ],
                            ),
                            _ActionBar(
                              onDecline: _handleDecline,
                              onAccept: _handleAccept,
                            ),
                          ],
                        ),
                      ),
                    ),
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

class _TopCallBadge extends StatelessWidget {
  const _TopCallBadge({required this.isOnline});

  final bool isOnline;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StatusDot(isOnline: isOnline, size: 8),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              AppStrings.incomingRecordedCall,
              textAlign: TextAlign.center,
              style: AppTypography.bodyBold.copyWith(
                color: Colors.white,
                fontSize: 13.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionBar extends StatelessWidget {
  const _ActionBar({required this.onDecline, required this.onAccept});

  final VoidCallback onDecline;
  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.xl,
        vertical: AppDimensions.lg,
      ),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.34),
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _CallButton(
            key: const ValueKey('recorded-call-decline'),
            label: AppStrings.callDecline,
            icon: Icons.call_end_rounded,
            color: const Color(0xFFE53935),
            onTap: onDecline,
          ),
          _CallButton(
            key: const ValueKey('recorded-call-accept'),
            label: AppStrings.callAccept,
            icon: Icons.videocam_rounded,
            color: AppColors.online,
            onTap: onAccept,
          ),
        ],
      ),
    );
  }
}

class _PulsingAvatar extends StatelessWidget {
  const _PulsingAvatar({required this.pulse, required this.url});

  final Animation<double> pulse;
  final String? url;

  static const double _size = 132;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: _size * 1.5,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: pulse,
            builder: (_, _) => Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: _size * (1 + pulse.value * 0.5),
                  height: _size * (1 + pulse.value * 0.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.pink.withValues(
                      alpha: 0.28 * (1 - pulse.value),
                    ),
                  ),
                ),
                Container(
                  width: _size * (1 + ((pulse.value + 0.5) % 1.0) * 0.42),
                  height: _size * (1 + ((pulse.value + 0.5) % 1.0) * 0.42),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(
                        alpha: 0.35 * (1 - ((pulse.value + 0.5) % 1.0)),
                      ),
                      width: 2,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: _size,
            height: _size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3.5),
              boxShadow: [
                BoxShadow(
                  color: AppColors.pinkDeep.withValues(alpha: 0.4),
                  blurRadius: 24,
                  spreadRadius: 2,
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

class _CallButton extends StatelessWidget {
  const _CallButton({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.45),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Material(
            color: color,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox.square(
                dimension: 68,
                child: Icon(icon, size: 30, color: Colors.white),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppDimensions.sm),
        Text(
          label,
          style: AppTypography.bodyBold.copyWith(color: Colors.white),
        ),
      ],
    );
  }
}
