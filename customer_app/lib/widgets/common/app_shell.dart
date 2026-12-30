import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/locale_provider.dart';

/// Stitch-faithful floating pill bottom navigation bar with raised circular Burgundy AI Host button.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<LocaleProvider>().strings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final current = navigationShell.currentIndex;

    final pillBg = isDark ? AppTheme.darkSurface : Colors.white;
    final borderClr = isDark ? AppTheme.darkBorder : AppTheme.sandBorder;
    final activeClr = isDark ? AppTheme.darkPrimary : AppTheme.saffron;
    final inactiveClr = isDark ? AppTheme.darkMuted : AppTheme.muted;
    final ringBg = isDark ? AppTheme.darkBg : AppTheme.cream;

    void onTap(int index) {
      navigationShell.goBranch(
        index,
        initialLocation: index == navigationShell.currentIndex,
      );
    }

    return Scaffold(
      extendBody: true,
      body: navigationShell,
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: SizedBox(
            height: 74,
            child: Stack(
              alignment: Alignment.bottomCenter,
              clipBehavior: Clip.none,
              children: <Widget>[
                Container(
                  height: 62,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: pillBg,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: borderClr),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.11),
                        blurRadius: 22,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Row(
                    children: <Widget>[
                      _NavSlot(
                        icon: Icons.home_outlined,
                        activeIcon: Icons.home_rounded,
                        label: s.navHome,
                        selected: current == 0,
                        activeColor: activeClr,
                        inactiveColor: inactiveClr,
                        onTap: () => onTap(0),
                      ),
                      _NavSlot(
                        icon: Icons.restaurant_menu_outlined,
                        activeIcon: Icons.restaurant_menu_rounded,
                        label: s.navMenu,
                        selected: current == 1,
                        activeColor: activeClr,
                        inactiveColor: inactiveClr,
                        onTap: () => onTap(1),
                      ),
                      const SizedBox(width: 68), // Spacer for raised center AI button
                      _NavSlot(
                        icon: Icons.receipt_long_outlined,
                        activeIcon: Icons.receipt_long_rounded,
                        label: s.navOrders,
                        selected: current == 3,
                        activeColor: activeClr,
                        inactiveColor: inactiveClr,
                        onTap: () => onTap(3),
                      ),
                      _NavSlot(
                        icon: Icons.person_outline_rounded,
                        activeIcon: Icons.person_rounded,
                        label: s.navProfile,
                        selected: current == 4,
                        activeColor: activeClr,
                        inactiveColor: inactiveClr,
                        onTap: () => onTap(4),
                      ),
                    ],
                  ),
                ),
                // Raised circular Burgundy AI Host button
                Positioned(
                  top: 0,
                  child: GestureDetector(
                    onTap: () => onTap(2),
                    child: Container(
                      height: 60,
                      width: 60,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppTheme.saffron,
                        border: Border.all(color: ringBg, width: 4),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: AppTheme.saffron.withValues(alpha: current == 2 ? 0.55 : 0.34),
                            blurRadius: current == 2 ? 18 : 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.auto_awesome_rounded,
                        color: Colors.white,
                        size: 26,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavSlot extends StatelessWidget {
  const _NavSlot({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.activeColor,
    required this.inactiveColor,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final Color activeColor;
  final Color inactiveColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(
              selected ? activeIcon : icon,
              color: selected ? activeColor : inactiveColor,
              size: 22,
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? activeColor : inactiveColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
