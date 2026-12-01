import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../constants/app_dimensions.dart';

/// Soft pink note card. Either an inline bold [prefix] + [text]
/// ("Tip: …", "Remember: …") or a [title] line above the [text]
/// ("Total day payout: ₹900", "How this works").
class TipCard extends StatelessWidget {
  const TipCard({
    super.key,
    required this.text,
    this.prefix,
    this.title,
    this.padding = const EdgeInsets.fromLTRB(16, 14, 16, 14),
  });

  final String text;
  final String? prefix;
  final String? title;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.tipBg,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        border: Border.all(color: AppColors.tipBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null) ...[
            Text(
              title!,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.tipTitle,
              ),
            ),
            const SizedBox(height: 6),
          ],
          Text.rich(
            TextSpan(
              children: [
                if (prefix != null)
                  TextSpan(
                    text: prefix,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppColors.tipTitle,
                    ),
                  ),
                TextSpan(text: text),
              ],
            ),
            style: TextStyle(
              fontSize: title != null ? 13 : 12,
              height: 1.45,
              color: title != null
                  ? AppColors.textSecondary
                  : AppColors.tipText,
            ),
          ),
        ],
      ),
    );
  }
}
