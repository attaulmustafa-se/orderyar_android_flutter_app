import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Stitch-styled 5-dot connected pathway stepper:
/// Completed = Herb Green check, Active = Burgundy dot, Pending = Soft Blush.
class OrderPathwayStepper extends StatelessWidget {
  const OrderPathwayStepper({
    super.key,
    required this.currentStep,
    this.labels = const <String>['Cart', 'Billing', 'Address', 'Checkout', 'Tracking'],
  });

  /// Zero-based active step index (0..4).
  final int currentStep;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final inactiveColor = isDark ? AppTheme.darkBorder : const Color(0xFFD9CECB);
    final lineInactive = isDark ? AppTheme.darkBorder : AppTheme.sandSoft;
    final textInactive = isDark ? AppTheme.darkMuted : AppTheme.muted;
    final textActive = isDark ? AppTheme.darkPrimary : AppTheme.saffron;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isDark ? AppTheme.darkBorder : AppTheme.sandBorder),
        boxShadow: AppTheme.softShadow(isDark),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: List<Widget>.generate(labels.length * 2 - 1, (index) {
              if (index.isOdd) {
                final leftStep = index ~/ 2;
                final done = leftStep < currentStep;
                return Expanded(
                  child: Container(
                    height: 3,
                    decoration: BoxDecoration(
                      color: done ? AppTheme.herb : lineInactive,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                );
              }
              final step = index ~/ 2;
              final completed = step < currentStep;
              final active = step == currentStep;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                height: active ? 26 : 22,
                width: active ? 26 : 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: completed
                      ? AppTheme.herb
                      : (active ? AppTheme.saffron : (isDark ? AppTheme.darkContainer : AppTheme.sandSoft)),
                  boxShadow: active
                      ? <BoxShadow>[
                          BoxShadow(
                            color: AppTheme.saffron.withValues(alpha: 0.35),
                            blurRadius: 8,
                            spreadRadius: 1,
                          ),
                        ]
                      : null,
                ),
                child: completed
                    ? const Icon(Icons.check_rounded, size: 13, color: Colors.white)
                    : active
                        ? Center(
                            child: Container(
                              height: 8,
                              width: 8,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white,
                              ),
                            ),
                          )
                        : Center(
                            child: Container(
                              height: 7,
                              width: 7,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: inactiveColor,
                              ),
                            ),
                          ),
              );
            }),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List<Widget>.generate(labels.length, (step) {
              final active = step == currentStep;
              final completed = step < currentStep;
              return SizedBox(
                width: 58,
                child: Text(
                  labels[step],
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: active ? FontWeight.w800 : (completed ? FontWeight.w700 : FontWeight.w500),
                    color: active ? textActive : (completed ? (isDark ? AppTheme.darkText : AppTheme.espresso) : textInactive),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}
