import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../constants/app_dimensions.dart';
import '../constants/app_typography.dart';
import 'glass.dart';

class NavItem {
  const NavItem(this.label, this.icon, this.activeIcon);
  final String label;
  final IconData icon;
  final IconData activeIcon;
}

/// Floating frosted bar. A pink pill slides behind the open tab's icon.
class AppBottomNav extends StatelessWidget {
  const AppBottomNav({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
    this.dark = false,
  });

  final List<NavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  /// Over the full-screen Reels videos.
  final bool dark;

  static const double _barHeight = 68;
  static const double _pillTop = 8;
  static const double _pillWidth = 52;
  static const double _pillHeight = 32;
  static const Duration _move = Duration(milliseconds: 320);

  @override
  Widget build(BuildContext context) {
    final idle = dark ? const Color(0xFFF1E3FA) : AppColors.textSecondary;
    final active = dark ? Colors.white : AppColors.packBestValue;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppDimensions.md,
          0,
          AppDimensions.md,
          AppDimensions.bottomNavHeight - _barHeight,
        ),
        child: GlassBar(
          dark: dark,
          radius: 26,
          child: SizedBox(
            height: _barHeight,
            child: Stack(
              children: [
                Positioned(
                  top: _pillTop,
                  left: 0,
                  right: 0,
                  height: _pillHeight,
                  child: AnimatedAlign(
                    duration: _move,
                    curve: Curves.easeOutCubic,
                    alignment: Alignment(
                      items.length < 2
                          ? 0
                          : -1 + 2 * currentIndex / (items.length - 1),
                      0,
                    ),
                    child: FractionallySizedBox(
                      widthFactor: 1 / items.length,
                      child: Center(
                        child: Container(
                          width: _pillWidth,
                          decoration: BoxDecoration(
                            gradient: AppColors.buttonGradient,
                            borderRadius: BorderRadius.circular(
                              AppDimensions.radiusPill,
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x59F0268A),
                                blurRadius: 12,
                                offset: Offset(0, 5),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (final (i, item) in items.indexed)
                      Expanded(
                        child: _Tab(
                          item: item,
                          selected: i == currentIndex,
                          idle: idle,
                          active: active,
                          onTap: () => onTap(i),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.item,
    required this.selected,
    required this.idle,
    required this.active,
    required this.onTap,
  });

  final NavItem item;
  final bool selected;
  final Color idle;
  final Color active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          children: [
            const SizedBox(height: AppBottomNav._pillTop),
            SizedBox(
              height: AppBottomNav._pillHeight,
              child: AnimatedSwitcher(
                duration: AppBottomNav._move,
                child: Icon(
                  selected ? item.activeIcon : item.icon,
                  key: ValueKey(selected),
                  size: 23,
                  color: selected ? Colors.white : idle,
                ),
              ),
            ),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(3, 0, 3, 4),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      item.label,
                      maxLines: 1,
                      style: AppTypography.navLabel.copyWith(
                        color: selected ? active : idle,
                        fontWeight: selected
                            ? FontWeight.w800
                            : FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
