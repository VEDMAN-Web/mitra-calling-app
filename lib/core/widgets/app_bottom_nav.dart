import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../constants/app_dimensions.dart';
import '../constants/app_typography.dart';
import 'glass.dart';

class NavItem {
  const NavItem(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Floating frosted bar; the pink tile slides to the open tab.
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
  static const double _tileHeight = 52;

  @override
  Widget build(BuildContext context) {
    final idle = dark ? const Color(0xFFF1E3FA) : AppColors.textSecondary;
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
          child: SizedBox(
            height: _barHeight,
            child: Stack(
              children: [
                Positioned.fill(
                  child: AnimatedAlign(
                    duration: const Duration(milliseconds: 280),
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
                          width: 62,
                          height: _tileHeight,
                          decoration: BoxDecoration(
                            gradient: AppColors.buttonGradient,
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x66F0268A),
                                blurRadius: 14,
                                offset: Offset(0, 6),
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
                    for (var i = 0; i < items.length; i++)
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onTap(i),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              AnimatedScale(
                                scale: i == currentIndex ? 1.08 : 1,
                                duration: const Duration(milliseconds: 280),
                                curve: Curves.easeOutBack,
                                child: Icon(
                                  items[i].icon,
                                  size: 22,
                                  color: i == currentIndex
                                      ? Colors.white
                                      : idle,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    items[i].label,
                                    maxLines: 1,
                                    style: AppTypography.navLabel.copyWith(
                                      color: i == currentIndex
                                          ? Colors.white
                                          : idle,
                                      fontWeight: i == currentIndex
                                          ? FontWeight.w800
                                          : FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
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
