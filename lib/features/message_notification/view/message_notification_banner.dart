import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/call/ringtone_service.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/avatar_image.dart';
import '../../../data/models/profile_model.dart';

/// "New message" banner at the top of the screen, in the app's toast style
/// (white card, soft purple shadow): the partner's photo, name and message.
/// Only one is visible at a time; it hides by itself after a few seconds
/// or when tapped.
class MessageNotificationBanner {
  MessageNotificationBanner._();

  static OverlayEntry? _current;

  static bool get isVisible => _current != null;

  static void show(
    BuildContext context, {
    required ProfileModel partner,
    required String message,
    VoidCallback? onTap,
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    hide();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _BannerView(
        partner: partner,
        message: message,
        topOffset: MediaQuery.paddingOf(context).top + AppDimensions.sm,
        onTap: onTap,
        onFinished: () {
          if (_current == entry) hide();
        },
      ),
    );
    _current = entry;
    overlay.insert(entry);
    // Notification sound / vibration (audioplayers works on both Android & iOS).
    unawaited(RingtoneService.instance.playNotificationTone());
    HapticFeedback.mediumImpact();
  }

  /// Removes the banner now (e.g. a call starts).
  static void hide() {
    final entry = _current;
    _current = null;
    if (entry == null) return;
    if (entry.mounted) entry.remove();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (entry.mounted) entry.remove();
      entry.dispose();
    });
  }
}

class _BannerView extends StatefulWidget {
  const _BannerView({
    required this.partner,
    required this.message,
    required this.topOffset,
    this.onTap,
    required this.onFinished,
  });

  final ProfileModel partner;
  final String message;
  final double topOffset;
  final VoidCallback? onTap;
  final VoidCallback onFinished;

  @override
  State<_BannerView> createState() => _BannerViewState();
}

class _BannerViewState extends State<_BannerView>
    with SingleTickerProviderStateMixin {
  static const _inMs = 350;
  static const _holdMs = 3500;
  static const _outMs = 300;
  static const _totalMs = _inMs + _holdMs + _outMs;

  late final AnimationController _controller =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: _totalMs),
        // With animations switched off on the phone it would be gone at once.
        animationBehavior: AnimationBehavior.preserve,
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) widget.onFinished();
      });

  late final Animation<double> _appear = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, _inMs / _totalMs, curve: Curves.easeOutCubic),
  );

  late final Animation<double> _fadeOut = CurvedAnimation(
    parent: _controller,
    curve: const Interval(
      (_inMs + _holdMs) / _totalMs,
      1,
      curve: Curves.easeIn,
    ),
  );

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      key: const ValueKey('message-notification'),
      left: AppDimensions.md,
      right: AppDimensions.md,
      top: widget.topOffset,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final appear = _appear.value.clamp(0.0, 1.0);
          return Opacity(
            opacity: appear * (1 - _fadeOut.value),
            child: Transform.translate(
              offset: Offset(0, (1 - appear) * -70),
              child: child,
            ),
          );
        },
        child: Dismissible(
          key: const ValueKey('message-notification-dismiss'),
          direction: DismissDirection.up,
          onDismissed: (_) => widget.onFinished(),
          child: GestureDetector(
            onTap: () {
              widget.onFinished();
              widget.onTap?.call();
            },
            child: _BannerCard(
              partner: widget.partner,
              message: widget.message,
            ),
          ),
        ),
      ),
    );
  }
}

class _BannerCard extends StatelessWidget {
  const _BannerCard({required this.partner, required this.message});

  final ProfileModel partner;
  final String message;

  static final _radius = BorderRadius.circular(28);

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: DecoratedBox(
        // A thin pink to purple edge.
        decoration: BoxDecoration(
          borderRadius: _radius,
          gradient: const LinearGradient(
            colors: [AppColors.pinkLight, AppColors.purpleBright],
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x4D2A0F4F),
              blurRadius: 30,
              offset: Offset(0, 14),
            ),
          ],
        ),
        child: Container(
          margin: const EdgeInsets.all(1.6),
          padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(26.4),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(2.5),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppColors.buttonGradient,
                ),
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                  ),
                  child: AvatarImage(
                    asset: partner.imageUrl ?? '',
                    size: 48,
                    radius: 24,
                  ),
                ),
              ),
              const SizedBox(width: AppDimensions.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            partner.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.sectionTitle.copyWith(
                              fontSize: 17,
                              color: AppColors.heading,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          AppStrings.messageJustNow,
                          style: AppTypography.captionSmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      message,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body.copyWith(
                        fontSize: 13.5,
                        height: 1.3,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  gradient: AppColors.buttonGradient,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
                ),
                child: Text(
                  AppStrings.reply,
                  style: AppTypography.bodyBold.copyWith(
                    fontSize: 14,
                    color: Colors.white,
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
