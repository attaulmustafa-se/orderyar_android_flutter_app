import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Larger, high-readability 5-dot connected order pathway stepper:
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
    final inactiveColor = isDark ? AppTheme.darkBorder : const Color(0xFFD5C8C3);
    final lineInactive = isDark ? AppTheme.darkBorder : AppTheme.sandSoft;
    final textInactive = isDark ? AppTheme.darkMuted : AppTheme.muted;
    final textActive = isDark ? AppTheme.darkPrimary : AppTheme.saffron;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: isDark ? AppTheme.darkBorder : AppTheme.sandBorder),
        boxShadow: AppTheme.softShadow(isDark),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: List<Widget>.generate(labels.length * 2 - 1, (index) {
                if (index.isOdd) {
                  final leftStep = index ~/ 2;
                  final done = leftStep < currentStep;
                  return Expanded(
                    child: Container(
                      height: 3.5,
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
                  height: active ? 28 : 24,
                  width: active ? 28 : 24,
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
                      ? const Icon(Icons.check_rounded, size: 15, color: Colors.white)
                      : active
                          ? Center(
                              child: Container(
                                height: 9,
                                width: 9,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white,
                                ),
                              ),
                            )
                          : Center(
                              child: Container(
                                height: 8,
                                width: 8,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: inactiveColor,
                                ),
                              ),
                            ),
                );
              }),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: List<Widget>.generate(labels.length, (step) {
              final active = step == currentStep;
              final completed = step < currentStep;
              return Expanded(
                child: Text(
                  labels[step],
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: active ? 12.5 : 11.8,
                    fontWeight: active ? FontWeight.w800 : (completed ? FontWeight.w700 : FontWeight.w600),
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
