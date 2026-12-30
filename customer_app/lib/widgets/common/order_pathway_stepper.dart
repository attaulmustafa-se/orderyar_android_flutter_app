import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// 5-dot connected pathway stepper: Cart -> Billing -> Address -> Checkout -> Tracking.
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
    final inactiveColor = isDark ? AppTheme.darkBorder : AppTheme.sandBorder;
    final textInactive = isDark ? AppTheme.darkMuted : AppTheme.muted;
    final textActive = isDark ? AppTheme.darkText : AppTheme.espresso;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: inactiveColor),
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
                      color: done ? AppTheme.saffron : inactiveColor,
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
                height: active ? 22 : 18,
                width: active ? 22 : 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: (completed || active) ? AppTheme.saffron : inactiveColor,
                  boxShadow: active
                      ? <BoxShadow>[
                          BoxShadow(
                            color: AppTheme.saffron.withValues(alpha: 0.4),
                            blurRadius: 8,
                            spreadRadius: 1,
                          ),
                        ]
                      : null,
                ),
                child: completed
                    ? const Icon(Icons.check_rounded, size: 12, color: Colors.white)
                    : active
                        ? Center(
                            child: Container(
                              height: 7,
                              width: 7,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white,
                              ),
                            ),
                          )
                        : null,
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
                    fontSize: 9.5,
                    fontWeight: active ? FontWeight.w800 : (completed ? FontWeight.w700 : FontWeight.w500),
                    color: active ? AppTheme.saffron : (completed ? textActive : textInactive),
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
