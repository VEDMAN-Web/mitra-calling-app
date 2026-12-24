import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/constants/app_urls.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/app_bottom_sheet_container.dart';
import '../../../core/widgets/crush_mark.dart';
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/primary_button.dart';
import '../../web_view/view/web_view_screen.dart';

/// The terms, as a bottom sheet. Resolves to `true` only when the user taps
/// "Agree and continue".
Future<bool> showAgreementDialog(BuildContext context) async {
  final agreed = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x991C0838),
    constraints: const BoxConstraints(maxWidth: 520),
    builder: (_) => const _AgreementSheet(),
  );
  return agreed ?? false;
}

class _AgreementSheet extends StatelessWidget {
  const _AgreementSheet();

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.92,
      ),
      child: AppBottomSheetContainer(
        key: const ValueKey('agreement-sheet'),
        child: Stack(
          children: [
            // The button stays in sight; the rest scrolls on a small phone.
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFDCCBEB),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: AppDimensions.xl),
                  const CrushMark(size: 64),
                  const SizedBox(height: AppDimensions.md),
                  Text(
                    AppStrings.agreeIntro,
                    textAlign: TextAlign.center,
                    style: AppTypography.screenTitle.copyWith(fontSize: 27),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    AppStrings.agreeTitle,
                    textAlign: TextAlign.center,
                    style: AppTypography.screenSubtitle,
                  ),
                  const SizedBox(height: AppDimensions.xl),
                  _Rule(
                    icon: Icons.verified_user_rounded,
                    color: AppColors.packBestValue,
                    title: AppStrings.agreeAgeTitle,
                    text: AppStrings.agreeAgeText,
                  ),
                  _Rule(
                    icon: Icons.volunteer_activism_rounded,
                    color: AppColors.purpleBright,
                    title: AppStrings.agreeKindTitle,
                    text: AppStrings.agreeKindText,
                  ),
                  _Rule(
                    icon: Icons.videocam_rounded,
                    color: AppColors.goldDeep,
                    title: AppStrings.agreeRecordedTitle,
                    text: AppStrings.agreeRecordedText,
                  ),
                  const SizedBox(height: AppDimensions.xs),
                  // Side by side, or one under the other with large text.
                  Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      _DocumentLink(
                        title: AppStrings.menuTermsConditions,
                        url: AppUrls.termsConditions,
                      ),
                      _DocumentLink(
                        title: AppStrings.privacyPolicy,
                        url: AppUrls.privacyPolicy,
                      ),
                    ],
                  ),
                ],
              ),
            ),
                ),
                const SizedBox(height: AppDimensions.sm),
                PrimaryButton(
                  label: AppStrings.agreeAndContinue,
                  height: 56,
                  onPressed: () => Navigator.of(context).pop(true),
                ),
              ],
            ),
            Positioned(
              top: 0,
              right: 0,
              child: IconButton(
                key: const ValueKey('agreement-close'),
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: () => Navigator.of(context).pop(false),
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.sayHelloBg,
                ),
                icon: const Icon(
                  Icons.close_rounded,
                  size: 20,
                  color: AppColors.sayHelloText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule({
    required this.icon,
    required this.color,
    required this.title,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(AppDimensions.md),
      decoration: Glass.card(radius: 20),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(icon, size: 23, color: color),
          ),
          const SizedBox(width: AppDimensions.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.bodyBold.copyWith(fontSize: 16.5),
                ),
                const SizedBox(height: 1),
                Text(
                  text,
                  textAlign: TextAlign.justify,
                  style: AppTypography.caption.copyWith(height: 1.35),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DocumentLink extends StatelessWidget {
  const _DocumentLink({required this.title, required this.url});

  final String title;
  final String url;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: () => Navigator.of(context).pushNamed(
        AppRoutes.webView,
        arguments: WebViewArgs(title: title, url: url),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Text(
          title,
          style: AppTypography.bodyBold.copyWith(
            fontSize: 14,
            color: AppColors.sayHelloText,
            decoration: TextDecoration.underline,
            decorationColor: AppColors.sayHelloText,
          ),
        ),
      ),
    );
  }
}
