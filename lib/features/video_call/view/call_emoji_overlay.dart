import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../data/models/call_emoji.dart';

/// Data for one active floating emoji reaction on top of a video call.
class FloatingEmojiItem {
  const FloatingEmojiItem({
    required this.id,
    required this.emoji,
    required this.startOffsetX,
    required this.driftAmplitude,
    required this.tiltRadians,
    this.fromPartner = false,
  });

  final String id;
  final String emoji;
  final double startOffsetX;
  final double driftAmplitude;
  final double tiltRadians;
  final bool fromPartner;
}

/// Manages the active floating emojis rendered by [FloatingEmojiOverlay].
class CallEmojiOverlayController extends ChangeNotifier {
  static const int maxActive = 18;
  final math.Random _random = math.Random();
  final List<FloatingEmojiItem> _items = [];
  int _seq = 0;

  List<FloatingEmojiItem> get items => List.unmodifiable(_items);

  void spawn(String emoji, {bool fromPartner = false}) {
    if (emoji.trim().isEmpty) return;
    if (_items.length >= maxActive) {
      _items.removeAt(0);
    }
    _seq++;
    _items.add(
      FloatingEmojiItem(
        id: 'emoji_$_seq',
        emoji: emoji,
        startOffsetX: (_random.nextDouble() * 48) - 24,
        driftAmplitude: 14 + _random.nextDouble() * 10,
        tiltRadians: (_random.nextDouble() * 0.4) - 0.2,
        fromPartner: fromPartner,
      ),
    );
    notifyListeners();
  }

  void remove(String id) {
    final before = _items.length;
    _items.removeWhere((item) => item.id == id);
    if (_items.length != before) {
      notifyListeners();
    }
  }

  void clear() {
    if (_items.isEmpty) return;
    _items.clear();
    notifyListeners();
  }
}

/// Non-blocking (`IgnorePointer`) floating S-wave emoji reaction layer placed
/// above the video feed inside a call `Stack`.
class FloatingEmojiOverlay extends StatelessWidget {
  const FloatingEmojiOverlay({super.key, required this.controller});

  final CallEmojiOverlayController controller;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final items = controller.items;
          if (items.isEmpty) return const SizedBox.shrink();
          return Stack(
            clipBehavior: Clip.none,
            children: [
              for (final item in items)
                _FloatingEmojiBubble(
                  key: ValueKey(item.id),
                  item: item,
                  onDone: () => controller.remove(item.id),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _FloatingEmojiBubble extends StatefulWidget {
  const _FloatingEmojiBubble({
    super.key,
    required this.item,
    required this.onDone,
  });

  final FloatingEmojiItem item;
  final VoidCallback onDone;

  @override
  State<_FloatingEmojiBubble> createState() => _FloatingEmojiBubbleState();
}

class _FloatingEmojiBubbleState extends State<_FloatingEmojiBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  );

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        widget.onDone();
      }
    });
    unawaited(_controller.forward());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        final bottom = 114 + (t * 280);
        final sway = math.sin(t * math.pi * 2) * widget.item.driftAmplitude;
        final baseRight = widget.item.fromPartner ? 56.0 : 32.0;
        final right = (baseRight + widget.item.startOffsetX + sway).clamp(
          12.0,
          220.0,
        );
        final scale = t < 0.14
            ? _lerp(0.4, 1.28, Curves.easeOutBack.transform(t / 0.14))
            : (t < 0.28 ? _lerp(1.28, 1.0, (t - 0.14) / 0.14) : 1.0);
        final opacity = t > 0.65
            ? (1.0 - (t - 0.65) / 0.35).clamp(0.0, 1.0)
            : 1.0;

        return Positioned(
          bottom: bottom,
          right: right,
          child: Opacity(
            opacity: opacity,
            child: Transform.rotate(
              angle: widget.item.tiltRadians * (1 - t * 0.3),
              child: Transform.scale(scale: scale, child: child),
            ),
          ),
        );
      },
      child: Text(
        widget.item.emoji,
        style: const TextStyle(
          fontSize: 34,
          shadows: [
            Shadow(
              color: Color(0x55000000),
              blurRadius: 10,
              offset: Offset(0, 3),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact frosted horizontal reaction bar matching the call toolbar theme.
class CallEmojiPickerBar extends StatelessWidget {
  const CallEmojiPickerBar({
    super.key,
    required this.emojis,
    required this.onSelected,
  });

  final List<CallEmoji> emojis;
  final ValueChanged<CallEmoji> onSelected;

  @override
  Widget build(BuildContext context) {
    if (emojis.isEmpty) return const SizedBox.shrink();
    return Container(
      key: const ValueKey('call-emoji-picker'),
      margin: const EdgeInsets.fromLTRB(
        AppDimensions.lg,
        0,
        AppDimensions.lg,
        AppDimensions.sm,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.md,
        vertical: AppDimensions.xs,
      ),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.48),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: AppColors.pinkSoft.withValues(alpha: 0.35),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.purpleDeep.withValues(alpha: 0.25),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final item in emojis)
              _EmojiPickerTile(
                key: ValueKey('call-emoji-item-${item.id.isNotEmpty ? item.id : item.emoji}'),
                emoji: item,
                onTap: () => onSelected(item),
              ),
          ],
        ),
      ),
    );
  }
}

class _EmojiPickerTile extends StatefulWidget {
  const _EmojiPickerTile({super.key, required this.emoji, required this.onTap});

  final CallEmoji emoji;
  final VoidCallback onTap;

  @override
  State<_EmojiPickerTile> createState() => _EmojiPickerTileState();
}

class _EmojiPickerTileState extends State<_EmojiPickerTile> {
  double _scale = 1.0;

  void _handleTap() {
    unawaited(HapticFeedback.lightImpact());
    setState(() => _scale = 1.28);
    Future<void>.delayed(const Duration(milliseconds: 120), () {
      if (mounted) setState(() => _scale = 1.0);
    });
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _handleTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
        child: AnimatedScale(
          scale: _scale,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOutBack,
          child: Semantics(
            label: widget.emoji.label.isNotEmpty
                ? widget.emoji.label
                : widget.emoji.emoji,
            button: true,
            child: Text(
              widget.emoji.emoji,
              style: const TextStyle(fontSize: 26),
            ),
          ),
        ),
      ),
    );
  }
}
