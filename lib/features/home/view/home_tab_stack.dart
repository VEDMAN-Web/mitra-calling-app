import 'package:flutter/material.dart';

/// The bottom tabs. All of them stay alive (an [IndexedStack]); the newly
/// opened one glides in a little from the side it sits on.
class HomeTabStack extends StatefulWidget {
  const HomeTabStack({super.key, required this.index, required this.children});

  final int index;
  final List<Widget> children;

  @override
  State<HomeTabStack> createState() => _HomeTabStackState();
}

class _HomeTabStackState extends State<HomeTabStack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: 1,
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );
  double _from = 0;

  @override
  void didUpdateWidget(HomeTabStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index == widget.index) return;
    _from = widget.index > oldWidget.index ? 0.07 : -0.07;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _curve,
      child: SlideTransition(
        position: Tween(
          begin: Offset(_from, 0),
          end: Offset.zero,
        ).animate(_curve),
        child: IndexedStack(
          index: widget.index,
          children: [
            // Nothing moves in a tab that is not showing.
            for (final (i, tab) in widget.children.indexed)
              TickerMode(enabled: i == widget.index, child: tab),
          ],
        ),
      ),
    );
  }
}
