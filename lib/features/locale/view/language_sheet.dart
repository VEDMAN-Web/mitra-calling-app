import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/localization/app_language.dart';
import '../../../core/widgets/app_bottom_sheet_container.dart';
import '../../../core/widgets/app_toast.dart';
import '../bloc/locale_bloc.dart';

/// Lets the user pick English or Hindi. Applies at once (no restart) and is
/// remembered for next time.
Future<void> showLanguageSheet(BuildContext context) async {
  final bloc = context.read<LocaleBloc>();
  final picked = await showModalBottomSheet<AppLanguage>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (_) => BlocProvider.value(
      value: bloc,
      child: const _LanguageSheet(),
    ),
  );
  if (picked == null || picked == bloc.state.language) return;
  bloc.add(LocaleChanged(picked));
  // Bloc events apply asynchronously: wait for AppStrings to actually be in
  // the new language before reading its (now-translated) toast message.
  await bloc.stream.firstWhere((s) => s.language == picked);
  if (!context.mounted) return;
  AppToast.show(
    context,
    message: AppStrings.languageChanged,
    icon: Icons.translate_rounded,
  );
}

class _LanguageSheet extends StatelessWidget {
  const _LanguageSheet();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<LocaleBloc, LocaleState>(
      builder: (context, state) => AppBottomSheetContainer(
        key: const ValueKey('language-sheet'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: AppDimensions.lg),
            Text(
              AppStrings.languageSheetTitle,
              style: AppTypography.sectionTitle.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.title,
              ),
            ),
            const SizedBox(height: AppDimensions.lg),
            for (final language in AppLanguage.values) ...[
              _LanguageOption(
                key: ValueKey('language-option-${language.code}'),
                language: language,
                selected: state.language == language,
                onTap: () => Navigator.of(context).pop(language),
              ),
              const SizedBox(height: AppDimensions.sm),
            ],
          ],
        ),
      ),
    );
  }
}

class _LanguageOption extends StatelessWidget {
  const _LanguageOption({
    super.key,
    required this.language,
    required this.selected,
    required this.onTap,
  });

  final AppLanguage language;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppDimensions.radiusMd - 2);
    return Material(
      color: selected ? AppColors.pinkTint : AppColors.surface,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimensions.md,
            vertical: AppDimensions.md,
          ),
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: selected ? AppColors.purpleBright : AppColors.border,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                  color: AppColors.pinkTint,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    language.code.toUpperCase(),
                    style: AppTypography.bodyBold.copyWith(
                      fontSize: 11,
                      color: AppColors.pinkDeep,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppDimensions.md),
              Expanded(
                child: Text(
                  language.nativeName,
                  style: AppTypography.bodyBold.copyWith(
                    fontSize: 15,
                    color: AppColors.heading,
                  ),
                ),
              ),
              if (selected)
                const Icon(
                  Icons.check_circle_rounded,
                  size: 22,
                  color: AppColors.purpleBright,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
