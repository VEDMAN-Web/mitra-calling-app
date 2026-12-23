import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/models/call_models.dart';
import '../constants/app_colors.dart';
import 'pressable_scale.dart';

/// A single floating emoji particle on top of the live video call.
class FloatingEmojiItem {
  const FloatingEmojiItem({
    required this.id,
    required this.emoji,
    required this.startOffsetX,
    required this.driftAmplitude,
    required this.tiltRadians,
    required this.baseRight,
  });

  final int id;
  final String emoji;
  final double startOffsetX;
  final double driftAmplitude;
  final double tiltRadians;
  final double baseRight;
}

/// Manages active [FloatingEmojiItem]s and renders them in a non-blocking
/// Instagram Live / Tango-style S-wave overlay above the video feed.
class CallEmojiOverlay extends StatelessWidget {
  const CallEmojiOverlay({super.key, required this.items, required this.onDone});

  final List<FloatingEmojiItem> items;
  final ValueChanged<int> onDone;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          for (final item in items)
            _FloatingEmojiBubble(
              key: ValueKey('floating-emoji-${item.id}'),
              item: item,
              onDone: () => onDone(item.id),
            ),
        ],
      ),
    );
  }
}

class _FloatingEmojiBubble extends StatelessWidget {
  const _FloatingEmojiBubble({
    super.key,
    required this.item,
    required this.onDone,
  });

  final FloatingEmojiItem item;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 2000),
      onEnd: onDone,
      builder: (context, t, child) {
        final double scale;
        if (t < 0.15) {
          final popT = Curves.easeOutBack.transform((t / 0.15).clamp(0.0, 1.0));
          scale = 0.4 + (1.25 - 0.4) * popT;
        } else if (t < 0.30) {
          final settleT = ((t - 0.15) / 0.15).clamp(0.0, 1.0);
          scale = 1.25 - (1.25 - 1.0) * settleT;
        } else {
          scale = 1.0;
        }

        final opacity = t > 0.65
            ? (1.0 - (t - 0.65) / 0.35).clamp(0.0, 1.0)
            : 1.0;
        final bottom = 112.0 + (t * 270.0);
        final right =
            item.baseRight +
            item.startOffsetX +
            math.sin(t * math.pi * 2) * item.driftAmplitude;

        return Positioned(
          bottom: bottom,
          right: right.clamp(12.0, 260.0),
          child: Opacity(
            opacity: opacity,
            child: Transform.rotate(
              angle: item.tiltRadians * (1.0 - t * 0.35),
              child: Transform.scale(scale: scale, child: child),
            ),
          ),
        );
      },
      child: Text(
        item.emoji,
        style: const TextStyle(
          fontSize: 34,
          shadows: [Shadow(color: Color(0x66000000), blurRadius: 8)],
        ),
      ),
    );
  }
}

/// Frosted horizontal emoji reaction bar shown above the call toolbar.
class CallEmojiPickerBar extends StatelessWidget {
  const CallEmojiPickerBar({
    super.key,
    required this.emojis,
    required this.onEmojiSelected,
  });

  final List<CallEmojiItem> emojis;
  final ValueChanged<CallEmojiItem> onEmojiSelected;

  @override
  Widget build(BuildContext context) {
    if (emojis.isEmpty) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.center,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Container(
          key: const Key('call-emoji-picker'),
          constraints: const BoxConstraints(maxWidth: 360),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xB31A1022),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final item in emojis)
                  _EmojiChipButton(
                    item: item,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      onEmojiSelected(item);
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmojiChipButton extends StatefulWidget {
  const _EmojiChipButton({required this.item, required this.onTap});

  final CallEmojiItem item;
  final VoidCallback onTap;

  @override
  State<_EmojiChipButton> createState() => _EmojiChipButtonState();
}

class _EmojiChipButtonState extends State<_EmojiChipButton> {
  bool _bouncing = false;
  Timer? _bounceTimer;

  @override
  void dispose() {
    _bounceTimer?.cancel();
    super.dispose();
  }

  void _handleTap() {
    widget.onTap();
    setState(() => _bouncing = true);
    _bounceTimer?.cancel();
    _bounceTimer = Timer(const Duration(milliseconds: 160), () {
      if (mounted) setState(() => _bouncing = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      key: ValueKey('call-emoji-${widget.item.emoji}'),
      onTap: _handleTap,
      scale: 0.84,
      child: AnimatedScale(
        scale: _bouncing ? 1.24 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutBack,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          child: Semantics(
            label: widget.item.label.isEmpty
                ? widget.item.emoji
                : widget.item.label,
            button: true,
            child: Text(
              widget.item.emoji,
              style: const TextStyle(fontSize: 26, color: AppColors.white),
            ),
          ),
        ),
      ),
    );
  }
}

/// Mixin helper for live call screens to store, cap, and auto-collapse
/// floating emoji items without duplicating animation state.
class CallEmojiController {
  CallEmojiController({this.maxItems = 18});

  final int maxItems;
  final math.Random _random = math.Random();
  int _nextId = 0;
  final List<FloatingEmojiItem> items = [];

  void addReaction(CallEmojiReaction reaction) {
    if (items.length >= maxItems) {
      items.removeAt(0);
    }
    final isOwn = reaction.senderRole == 'partner';
    items.add(
      FloatingEmojiItem(
        id: ++_nextId,
        emoji: reaction.emoji,
        startOffsetX: (_random.nextDouble() * 48.0) - 24.0,
        driftAmplitude: 14.0 + _random.nextDouble() * 10.0,
        tiltRadians: (_random.nextDouble() * 0.4) - 0.2,
        baseRight: isOwn ? 34.0 : 72.0,
      ),
    );
  }

  bool removeById(int id) {
    final before = items.length;
    items.removeWhere((item) => item.id == id);
    return items.length != before;
  }
}
