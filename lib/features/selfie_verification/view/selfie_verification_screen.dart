import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_images.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/partner_app_bar.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../data/repositories/partner_repository.dart';
import '../bloc/selfie_bloc.dart';

class SelfieVerificationScreen extends StatelessWidget {
  const SelfieVerificationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) => SelfieBloc(repository: ctx.read<PartnerRepository>()),
      child: BlocListener<SelfieBloc, SelfieState>(
        listenWhen: (p, c) => p.status != c.status,
        listener: (context, state) {
          if (state.status == SelfieStatus.submitted) {
            Navigator.of(context).pushNamed(AppRoutes.applicationStatus);
          }
        },
        child: Scaffold(
          body: LightBackground(
            child: SafeArea(
              child: ContentWidth(
                child: Column(
                  children: [
                    const PartnerAppBar(title: AppStrings.selfieVerification),
                    const SizedBox(height: 26),
                    const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: AppDimensions.pagePadding,
                      ),
                      child: Column(
                        children: [
                          Text(
                            AppStrings.takeSelfie,
                            textAlign: TextAlign.center,
                            style: AppTypography.headline,
                          ),
                          SizedBox(height: 6),
                          Text(
                            AppStrings.takeSelfieSubtitle,
                            textAlign: TextAlign.center,
                            style: AppTypography.subtitle,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    const Expanded(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 45),
                        child: Center(
                          child: AspectRatio(
                            aspectRatio: 0.74,
                            child: _CameraPreview(),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.wb_sunny_outlined,
                          size: 13,
                          color: AppColors.textSecondary,
                        ),
                        SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            AppStrings.selfieTip,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 26),
                    BlocBuilder<SelfieBloc, SelfieState>(
                      builder: (context, state) => _ShutterButton(
                        key: const Key('selfie-shutter'),
                        busy: state.status == SelfieStatus.submitting,
                        onTap: () => context.read<SelfieBloc>().add(
                          const SelfieCaptureRequested(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      AppStrings.selfieDemoNote,
                      textAlign: TextAlign.center,
                      style: AppTypography.captionSmall,
                    ),
                    const SizedBox(height: AppDimensions.xl),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Framed camera preview with white corner guides. Shows a sample frame
/// until the camera feed is connected.
class _CameraPreview extends StatelessWidget {
  const _CameraPreview();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.selfieFrame,
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
        boxShadow: [
          BoxShadow(
            color: AppColors.purpleBright.withValues(alpha: 0.14),
            blurRadius: 30,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppDimensions.radiusLg - 4),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(AppImages.partnerPortrait, fit: BoxFit.cover),
            const Padding(
              padding: EdgeInsets.all(14),
              child: CustomPaint(painter: _CornerGuidesPainter()),
            ),
          ],
        ),
      ),
    );
  }
}

class _CornerGuidesPainter extends CustomPainter {
  const _CornerGuidesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final len = size.shortestSide * 0.15;
    const r = 10.0;
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5;
    final w = size.width;
    final h = size.height;
    // Each corner: a short horizontal and vertical stroke joined by an arc.
    canvas
      ..drawPath(
        Path()
          ..moveTo(0, len)
          ..lineTo(0, r)
          ..arcToPoint(const Offset(r, 0), radius: const Radius.circular(r))
          ..lineTo(len, 0),
        paint,
      )
      ..drawPath(
        Path()
          ..moveTo(w - len, 0)
          ..lineTo(w - r, 0)
          ..arcToPoint(Offset(w, r), radius: const Radius.circular(r))
          ..lineTo(w, len),
        paint,
      )
      ..drawPath(
        Path()
          ..moveTo(0, h - len)
          ..lineTo(0, h - r)
          ..arcToPoint(
            Offset(r, h),
            radius: const Radius.circular(r),
            clockwise: false,
          )
          ..lineTo(len, h),
        paint,
      )
      ..drawPath(
        Path()
          ..moveTo(w - len, h)
          ..lineTo(w - r, h)
          ..arcToPoint(
            Offset(w, h - r),
            radius: const Radius.circular(r),
            clockwise: false,
          )
          ..lineTo(w, h - len),
        paint,
      );
  }

  @override
  bool shouldRepaint(_CornerGuidesPainter oldDelegate) => false;
}

class _ShutterButton extends StatelessWidget {
  const _ShutterButton({super.key, required this.busy, required this.onTap});

  final bool busy;
  final VoidCallback onTap;

  static const Color _pink = AppColors.shutterPink;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: busy ? null : onTap,
      scale: 0.92,
      child: Container(
        width: 76,
        height: 76,
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: _pink, width: 4),
        ),
        child: Container(
          decoration: const BoxDecoration(color: _pink, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: busy
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.6,
                    color: Colors.white,
                  ),
                )
              : null,
        ),
      ),
    );
  }
}
