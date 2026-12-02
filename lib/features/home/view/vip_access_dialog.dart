import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_images.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../video_call/view/call_limit_dialog.dart';

/// "Get VIP Access" dialog (at app start right after the Diamond Purchase
/// dialog, and when a locked VIP card is tapped). × closes it; "Access VIP
/// Now" closes it and opens the Diamond Purchase dialog. The returned future
/// completes once that purchase dialog is closed too, so a flow that waits
/// for this dialog (the startup popups) never overlaps it.
Future<void> showVipAccessDialog(BuildContext context) async {
  final openPurchase = await showDialog<bool>(
    context: context,
    builder: (_) => const _VipAccessDialog(),
  );
  if (openPurchase == true && context.mounted) {
    await showDiamondPurchaseDialog(context);
  }
}

class _VipAccessDialog extends StatelessWidget {
  const _VipAccessDialog();

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.86;
    return Dialog(
      key: const ValueKey('vip-access-dialog'),
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.lg,
        vertical: AppDimensions.lg,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 400, maxHeight: maxHeight),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.vipTint,
                AppColors.surface,
                AppColors.pinkTint,
              ],
            ),
            border: Border.all(color: AppColors.surface, width: 2),
            boxShadow: [
              BoxShadow(
                color: AppColors.purpleDeep.withValues(alpha: 0.25),
                blurRadius: 30,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Stack(
            children: [
              SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.lg,
                  AppDimensions.xxl,
                  AppDimensions.lg,
                  AppDimensions.lg,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const _Crown(size: 76),
                    const SizedBox(height: AppDimensions.md),
                    Text(
                      AppStrings.vipAccessTitle,
                      textAlign: TextAlign.center,
                      style: AppTypography.sectionTitle.copyWith(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: AppColors.heading,
                      ),
                    ),
                    const SizedBox(height: AppDimensions.sm),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppDimensions.lg,
                      ),
                      child: Text(
                        AppStrings.vipAccessSubtitle,
                        textAlign: TextAlign.center,
                        style: AppTypography.body.copyWith(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                          height: 1.35,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppDimensions.xl),
                    _RequirementCard(
                      icon: Image.asset(
                        AppImages.diamondIcon,
                        width: 22,
                        height: 22,
                      ),
                      title: AppStrings.vipAccessStockTitle,
                      text: AppStrings.vipAccessStockText,
                    ),
                    const SizedBox(height: AppDimensions.md),
                    const _RequirementCard(
                      icon: Icon(
                        Icons.calendar_month_rounded,
                        size: 20,
                        color: AppColors.goldDeep,
                      ),
                      title: AppStrings.vipAccessDaysTitle,
                      text: AppStrings.vipAccessDaysText,
                    ),
                    const SizedBox(height: AppDimensions.xl),
                    _AccessButton(onTap: () => Navigator.of(context).pop(true)),
                  ],
                ),
              ),
              Positioned(
                top: AppDimensions.md,
                right: AppDimensions.md,
                child: Material(
                  color: AppColors.surface,
                  shape: const CircleBorder(),
                  elevation: 2,
                  shadowColor: AppColors.purpleMid.withValues(alpha: 0.3),
                  child: InkWell(
                    key: const ValueKey('vip-access-close'),
                    customBorder: const CircleBorder(),
                    onTap: () => Navigator.of(context).pop(),
                    child: const SizedBox(
                      width: 36,
                      height: 36,
                      child: Icon(
                        Icons.close_rounded,
                        size: 22,
                        color: AppColors.heading,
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

/// One fulfilled requirement: gold-ringed icon, title and description.
class _RequirementCard extends StatelessWidget {
  const _RequirementCard({
    required this.icon,
    required this.title,
    required this.text,
  });

  final Widget icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.md,
        vertical: AppDimensions.md,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: Border.all(color: AppColors.goldLight, width: 1.4),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.vipTint,
              border: Border.all(color: AppColors.goldLight, width: 1.4),
            ),
            child: icon,
          ),
          const SizedBox(width: AppDimensions.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.sectionTitle.copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.title,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  text,
                  style: AppTypography.caption.copyWith(
                    color: AppColors.textSecondary,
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

/// Full-width gold "Access VIP Now →" pill.
class _AccessButton extends StatelessWidget {
  const _AccessButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: AppColors.goldGradient,
        borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
        boxShadow: [
          BoxShadow(
            color: AppColors.gold.withValues(alpha: 0.35),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const ValueKey('vip-access-button'),
          borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
          onTap: onTap,
          child: SizedBox(
            height: 52,
            width: double.infinity,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      AppStrings.vipAccessButton,
                      style: AppTypography.bodyBold.copyWith(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(
                      Icons.arrow_forward_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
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

/// A gold crown (drawn, so no extra image asset is needed).
class _Crown extends StatelessWidget {
  const _Crown({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size * 0.8,
      child: const CustomPaint(painter: _CrownPainter()),
    );
  }
}

class _CrownPainter extends CustomPainter {
  const _CrownPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final gold = Paint()..shader = AppColors.goldGradient.createShader(rect);

    // Crown body with three points.
    final body = Path()
      ..moveTo(w * 0.08, h * 0.30)
      ..lineTo(w * 0.30, h * 0.55)
      ..lineTo(w * 0.50, h * 0.18)
      ..lineTo(w * 0.70, h * 0.55)
      ..lineTo(w * 0.92, h * 0.30)
      ..lineTo(w * 0.84, h * 0.78)
      ..lineTo(w * 0.16, h * 0.78)
      ..close();
    canvas.drawPath(body, gold);

    // Band.
    final band = RRect.fromRectAndRadius(
      Rect.fromLTRB(w * 0.14, h * 0.78, w * 0.86, h * 0.96),
      Radius.circular(h * 0.05),
    );
    canvas.drawRRect(
      band,
      Paint()
        ..shader = const LinearGradient(
          colors: [AppColors.gold, AppColors.goldDeep],
        ).createShader(rect),
    );

    // Balls on the points.
    final ball = Paint()..color = AppColors.goldLight;
    for (final c in [
      Offset(w * 0.08, h * 0.28),
      Offset(w * 0.50, h * 0.14),
      Offset(w * 0.92, h * 0.28),
    ]) {
      canvas.drawCircle(c, w * 0.06, ball);
    }

    // Shine.
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.50, h * 0.30)
        ..lineTo(w * 0.42, h * 0.66)
        ..lineTo(w * 0.50, h * 0.74)
        ..close(),
      Paint()..color = Colors.white.withValues(alpha: 0.35),
    );
  }

  @override
  bool shouldRepaint(_CrownPainter oldDelegate) => false;
}
