import 'package:flutter/material.dart';

import 'coin_icon.dart';

/// A price label shown with the Diamond icon instead of a currency symbol
/// (₹, $ ...). Text without a symbol (e.g. "Free") is shown as is.
class DiamondPriceText extends StatelessWidget {
  const DiamondPriceText(
    this.label, {
    super.key,
    this.style,
    this.iconSize = 14,
  });

  final String label;
  final TextStyle? style;
  final double iconSize;

  static final RegExp _symbol = RegExp(r'^\s*[₹$€£¥]\s*');

  @override
  Widget build(BuildContext context) {
    if (!_symbol.hasMatch(label)) {
      return Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CoinIcon(size: iconSize),
        const SizedBox(width: 3),
        Flexible(
          child: Text(
            label.replaceFirst(_symbol, ''),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
      ],
    );
  }
}
