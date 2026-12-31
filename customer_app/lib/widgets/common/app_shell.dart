import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/locale_provider.dart';

/// Stylish layered floating bottom navigation bar with active burgundy capsule pills
/// and a raised circular Orderyar AI Mascot button in the center.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<LocaleProvider>().strings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final current = navigationShell.currentIndex;

    final barGradient = isDark
        ? const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[Color(0xFF31272D), Color(0xFF20191D)],
          )
        : const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[Colors.white, Color(0xFFFBF6F1)],
          );
    final borderClr = isDark ? const Color(0xFF4B3C45) : const Color(0xFFE7D8CE);
    final activePillBg = isDark ? AppTheme.saffron.withValues(alpha: 0.42) : AppTheme.sandSoft;
    final activeClr = isDark ? AppTheme.amberWarm : AppTheme.saffron;
    final inactiveClr = isDark ? const Color(0xFFC5B8BE) : const Color(0xFF6B6268);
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
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
          child: SizedBox(
            height: 82,
            child: Stack(
              alignment: Alignment.bottomCenter,
              clipBehavior: Clip.none,
              children: <Widget>[
                Container(
                  height: 68,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    gradient: barGradient,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: borderClr, width: 1.2),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: AppTheme.saffron.withValues(alpha: isDark ? 0.25 : 0.12),
                        blurRadius: 24,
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
                        activePillBg: activePillBg,
                        activeColor: activeClr,
                        inactiveColor: inactiveClr,
                        onTap: () => onTap(0),
                      ),
                      _NavSlot(
                        icon: Icons.restaurant_menu_outlined,
                        activeIcon: Icons.restaurant_menu_rounded,
                        label: s.navMenu,
                        selected: current == 1,
                        activePillBg: activePillBg,
                        activeColor: activeClr,
                        inactiveColor: inactiveClr,
                        onTap: () => onTap(1),
                      ),
                      const SizedBox(width: 72), // Spacer for raised center mascot button
                      _NavSlot(
                        icon: Icons.receipt_long_outlined,
                        activeIcon: Icons.receipt_long_rounded,
                        label: s.navOrders,
                        selected: current == 3,
                        activePillBg: activePillBg,
                        activeColor: activeClr,
                        inactiveColor: inactiveClr,
                        onTap: () => onTap(3),
                      ),
                      _NavSlot(
                        icon: Icons.person_outline_rounded,
                        activeIcon: Icons.person_rounded,
                        label: s.navProfile,
                        selected: current == 4,
                        activePillBg: activePillBg,
                        activeColor: activeClr,
                        inactiveColor: inactiveClr,
                        onTap: () => onTap(4),
                      ),
                    ],
                  ),
                ),
                // Raised circular Orderyar AI Mascot button with gold halo
                Positioned(
                  top: 0,
                  child: GestureDetector(
                    onTap: () => onTap(2),
                    child: Container(
                      height: 64,
                      width: 64,
                      padding: const EdgeInsets.all(2.5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          colors: <Color>[AppTheme.amberWarm, AppTheme.saffron],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        border: Border.all(color: ringBg, width: 3.5),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: AppTheme.saffron.withValues(alpha: current == 2 ? 0.58 : 0.36),
                            blurRadius: current == 2 ? 20 : 12,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: Image.asset(
                          'assets/images/orderyar_mascot.jpg',
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(
                            color: AppTheme.saffron,
                            child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 26),
                          ),
                        ),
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
    required this.activePillBg,
    required this.activeColor,
    required this.inactiveColor,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final Color activePillBg;
  final Color activeColor;
  final Color inactiveColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: selected ? activePillBg : Colors.transparent,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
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
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected ? activeColor : inactiveColor,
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
