import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/call/ringtone_service.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/widgets/fade_slide_in.dart';
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/ring_stage.dart';
import '../../../core/widgets/status_indicator.dart';
import '../../../data/models/profile_model.dart';

/// Ringing screen of an automatic recorded-video call. Shows the partner's
/// uploaded preview clip (or, without one, their profile picture), name/age,
/// languages/bio and the recorded-video notice before Accept; nothing is
/// connected or billed until Accept is tapped.
/// Unanswered for [ringTimeout], it declines itself.
class IncomingRecordedCallScreen extends StatefulWidget {
  const IncomingRecordedCallScreen({
    super.key,
    required this.profile,
    required this.onAccept,
    required this.onDecline,
    this.onTimeout,
    this.previewVideoUrl,
  });

  static const Duration ringTimeout = Duration(seconds: 15);

  final ProfileModel profile;
  final VoidCallback onAccept;
  final VoidCallback onDecline;
  final VoidCallback? onTimeout;

  /// The partner's uploaded preview clip, played muted behind the buttons.
  /// Null when nothing was uploaded: the profile picture shows instead.
  final String? previewVideoUrl;

  @override
  State<IncomingRecordedCallScreen> createState() =>
      _IncomingRecordedCallScreenState();
}

class _IncomingRecordedCallScreenState
    extends State<IncomingRecordedCallScreen> {
  late final Timer _timeout = Timer(
    IncomingRecordedCallScreen.ringTimeout,
    _handleTimeout,
  );

  bool _handled = false;

  /// The preview clip is showing, so the big photo steps aside.
  bool _clipPlaying = false;

  void _handleAccept() {
    if (_handled) return;
    _handled = true;
    _timeout.cancel();
    unawaited(RingtoneService.instance.stop());
    widget.onAccept();
  }

  void _handleDecline() {
    if (_handled) return;
    _handled = true;
    _timeout.cancel();
    unawaited(RingtoneService.instance.stop());
    widget.onDecline();
  }

  void _handleTimeout() {
    if (_handled) return;
    _handled = true;
    _timeout.cancel();
    unawaited(RingtoneService.instance.stop());
    (widget.onTimeout ?? widget.onDecline)();
  }

  @override
  void initState() {
    super.initState();
    _timeout;
    unawaited(RingtoneService.instance.start());
  }

  @override
  void dispose() {
    _timeout.cancel();
    unawaited(RingtoneService.instance.stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    final photoUrl = profile.avatarImageUrl;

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
              RingBackdrop(
                photoUrl: photoUrl,
                videoUrl: widget.previewVideoUrl,
                onVideoPlaying: (playing) =>
                    setState(() => _clipPlaying = playing),
              ),
              SafeArea(
                child: Column(
                  children: [
                    Expanded(
                      child: LayoutBuilder(
                        // Scrolls on screens too short for everything.
                        builder: (context, constraints) =>
                            SingleChildScrollView(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppDimensions.xl,
                              ),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: constraints.maxHeight,
                                  minWidth: constraints.maxWidth,
                                ),
                                child: Column(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    _TopBadges(isOnline: profile.isOnline),
                                    // Photo and name in the middle only when
                                    // there is no full-screen photo or clip;
                                    // otherwise keep the name low down so her
                                    // face stays clear.
                                    if (!_clipPlaying && photoUrl == null)
                                      _CallerInfo(
                                        profile: profile,
                                        photoUrl: photoUrl,
                                        showPhoto: true,
                                      ),
                                    if (_clipPlaying || photoUrl != null)
                                      FadeSlideIn(
                                        child: _CallerInfo(
                                          profile: profile,
                                          photoUrl: photoUrl,
                                          showPhoto: false,
                                        ),
                                      )
                                    else
                                      const SizedBox.shrink(),
                                  ],
                                ),
                              ),
                            ),
                      ),
                    ),
                    _ActionBar(
                      onDecline: _handleDecline,
                      onAccept: _handleAccept,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Incoming call" and, under it, that the video was recorded earlier.
class _TopBadges extends StatelessWidget {
  const _TopBadges({required this.isOnline});

  final bool isOnline;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppDimensions.xl),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            decoration: Glass.onPhoto(shape: BoxShape.rectangle),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                StatusDot(isOnline: isOnline, size: 10),
                const SizedBox(width: 9),
                Flexible(
                  child: Text(
                    AppStrings.incomingCall,
                    textAlign: TextAlign.center,
                    style: AppTypography.bodyBold.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            key: const ValueKey('recorded-video-badge'),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
            decoration: BoxDecoration(
              gradient: AppColors.goldGradient,
              borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.play_circle_outline_rounded,
                  size: 16,
                  color: AppColors.onGold,
                ),
                const SizedBox(width: 6),
                Text(
                  AppStrings.recordedVideo,
                  style: AppTypography.caption.copyWith(
                    color: AppColors.onGold,
                    fontWeight: FontWeight.w800,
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

/// Big profile picture (when no clip plays), name, languages and bio.
class _CallerInfo extends StatelessWidget {
  const _CallerInfo({
    required this.profile,
    required this.photoUrl,
    required this.showPhoto,
  });

  final ProfileModel profile;
  final String? photoUrl;
  final bool showPhoto;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showPhoto)
          RingAvatar(
            url: photoUrl,
            // Smaller on a short phone, so the name still fits below.
            size: (MediaQuery.sizeOf(context).height * 0.2).clamp(104, 164),
          ),
        Text(
          profile.title,
          textAlign: TextAlign.center,
          style: AppTypography.screenTitle.copyWith(
            color: Colors.white,
            fontSize: 32,
            letterSpacing: -0.7,
          ),
        ),
        if (profile.languages.isNotEmpty) ...[
          const SizedBox(height: AppDimensions.md),
          Wrap(
            spacing: AppDimensions.sm,
            runSpacing: AppDimensions.sm,
            alignment: WrapAlignment.center,
            children: [
              for (final lang in profile.languages.take(3))
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 5,
                  ),
                  decoration: Glass.onPhoto(shape: BoxShape.rectangle),
                  child: Text(
                    lang,
                    style: AppTypography.caption.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ],
        if (profile.bio.trim().isNotEmpty) ...[
          const SizedBox(height: AppDimensions.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppDimensions.md),
            child: Text(
              profile.bio.trim(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppTypography.body.copyWith(
                color: const Color(0xFFEFE2F9),
                fontWeight: FontWeight.w600,
                height: 1.45,
              ),
            ),
          ),
        ],
        const SizedBox(height: AppDimensions.lg),
      ],
    );
  }
}

class _ActionBar extends StatelessWidget {
  const _ActionBar({required this.onDecline, required this.onAccept});

  final VoidCallback onDecline;
  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, AppDimensions.lg),
      child: GlassBar(
        dark: true,
        radius: 36,
        // A clip may be moving behind it.
        blur: false,
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            RingButton(
              key: const ValueKey('recorded-call-decline'),
              label: AppStrings.callDecline,
              icon: Icons.call_end_rounded,
              colors: RingButton.decline,
              onTap: onDecline,
            ),
            RingButton(
              key: const ValueKey('recorded-call-accept'),
              label: AppStrings.callAccept,
              icon: Icons.videocam_rounded,
              colors: RingButton.accept,
              onTap: onAccept,
              pulse: true,
              alwaysPulse: true,
            ),
          ],
        ),
      ),
    );
  }
}
