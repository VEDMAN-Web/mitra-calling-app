import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_typography.dart';

/// Six single-digit boxes. Typing a digit moves to the next box; Backspace
/// clears the box and goes back to the previous one; tapping a box edits
/// that digit; digits only, and a pasted code fills the boxes from the one
/// pasted into. [onChanged] gets the digits typed so far (0 to [length]).
class OtpCodeField extends StatefulWidget {
  const OtpCodeField({
    super.key,
    required this.onChanged,
    this.length = 6,
    this.enabled = true,
    this.hasError = false,
    this.resetNotice = 0,
  });

  final int length;
  final ValueChanged<String> onChanged;
  final bool enabled;

  /// Draws the boxes in the error color.
  final bool hasError;

  /// When this changes the boxes are emptied (a new code was sent).
  final int resetNotice;

  @override
  State<OtpCodeField> createState() => _OtpCodeFieldState();
}

class _OtpCodeFieldState extends State<OtpCodeField> {
  late final List<TextEditingController> _controllers = [
    for (var i = 0; i < widget.length; i++) TextEditingController(),
  ];
  late final List<FocusNode> _nodes = [
    for (var i = 0; i < widget.length; i++) _node(i),
  ];

  FocusNode _node(int i) => FocusNode(
    onKeyEvent: (node, event) {
      // Backspace in a box that is already empty: clear and go back.
      if (event is KeyDownEvent &&
          event.logicalKey == LogicalKeyboardKey.backspace &&
          _controllers[i].text.isEmpty &&
          i > 0) {
        _controllers[i - 1].clear();
        _nodes[i - 1].requestFocus();
        _notify();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    },
  );

  @override
  void didUpdateWidget(covariant OtpCodeField old) {
    super.didUpdateWidget(old);
    if (old.resetNotice != widget.resetNotice) {
      for (final c in _controllers) {
        c.clear();
      }
      _nodes.first.requestFocus();
    }
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    for (final n in _nodes) {
      n.dispose();
    }
    super.dispose();
  }

  String get _code => _controllers.map((c) => c.text).join();

  void _notify() => widget.onChanged(_code);

  void _onBoxChanged(int i, String value) {
    final digits = value.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) {
      // Deleted: this box is empty; move back to the previous one.
      _controllers[i].clear();
      if (i > 0) _nodes[i - 1].requestFocus();
    } else if (digits.length == 1) {
      _controllers[i].text = digits;
      if (i < widget.length - 1) {
        _nodes[i + 1].requestFocus();
      } else {
        _nodes[i].unfocus();
      }
    } else {
      // Several digits at once (paste / autofill): fill from this box on.
      var j = i;
      for (final ch in digits.split('')) {
        if (j >= widget.length) break;
        _controllers[j].text = ch;
        j++;
      }
      if (j < widget.length) {
        _nodes[j].requestFocus();
      } else {
        _nodes[widget.length - 1].unfocus();
      }
    }
    _notify();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < widget.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: SizedBox(
              height: 54,
              child: TextField(
                key: ValueKey('otp-box-$i'),
                controller: _controllers[i],
                focusNode: _nodes[i],
                enabled: widget.enabled,
                autofocus: i == 0,
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                textInputAction: i == widget.length - 1
                    ? TextInputAction.done
                    : TextInputAction.next,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (v) => _onBoxChanged(i, v),
                // A tap selects the digit, so typing replaces it.
                onTap: () => _controllers[i].selection = TextSelection(
                  baseOffset: 0,
                  extentOffset: _controllers[i].text.length,
                ),
                style: AppTypography.sectionTitle.copyWith(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
                cursorColor: AppColors.pinkLight,
                decoration: InputDecoration(
                  counterText: '',
                  contentPadding: EdgeInsets.zero,
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.12),
                  enabledBorder: _border(
                    widget.hasError
                        ? AppColors.pinkLight
                        : Colors.white.withValues(alpha: 0.6),
                  ),
                  focusedBorder: _border(AppColors.pinkLight, width: 2),
                  disabledBorder: _border(Colors.white.withValues(alpha: 0.3)),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  static OutlineInputBorder _border(Color color, {double width = 1}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: width),
      );
}
