import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Reusable loading, empty, error, and status badge widgets.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.message = 'Loading...'});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const CircularProgressIndicator(color: AppTheme.saffron, strokeWidth: 3),
            const SizedBox(height: 14),
            Text(message, style: const TextStyle(color: AppTheme.muted, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}

class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              height: 64,
              width: 64,
              decoration: BoxDecoration(
                color: AppTheme.sandSoft,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(icon, size: 30, color: AppTheme.saffron),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppTheme.espresso,
              ),
              textAlign: TextAlign.center,
            ),
            if (subtitle != null) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                style: const TextStyle(color: AppTheme.muted, fontSize: 13, height: 1.4),
                textAlign: TextAlign.center,
              ),
            ],
            if (action != null) ...<Widget>[
              const SizedBox(height: 20),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

class ErrorStateView extends StatelessWidget {
  const ErrorStateView({
    super.key,
    required this.message,
    this.onRetry,
  });

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return EmptyStateView(
      icon: Icons.wifi_off_rounded,
      title: 'Could not load data',
      subtitle: message,
      action: onRetry != null
          ? OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Try Again'),
            )
          : null,
    );
  }
}

class StockBadge extends StatelessWidget {
  const StockBadge({
    super.key,
    required this.isAvailable,
    this.stockQuantity,
    this.lowStockThreshold = 5,
  });

  final bool isAvailable;
  final int? stockQuantity;
  final int lowStockThreshold;

  @override
  Widget build(BuildContext context) {
    final qty = stockQuantity ?? 0;
    Color bg;
    Color fg;
    String label;

    if (!isAvailable || qty == 0) {
      bg = AppTheme.espresso.withValues(alpha: 0.85);
      fg = Colors.white;
      label = 'Sold Out';
    } else if (qty <= lowStockThreshold) {
      bg = AppTheme.amberSoft;
      fg = const Color(0xFFB36B08);
      label = '$qty left';
    } else {
      bg = AppTheme.herbSoft;
      fg = const Color(0xFF235D3F);
      label = 'Fresh';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(color: fg, fontSize: 10, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class OrderStatusBadge extends StatelessWidget {
  const OrderStatusBadge({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color fg;
    switch (status) {
      case 'Pending':
        bg = AppTheme.amberSoft;
        fg = const Color(0xFFB36B08);
      case 'Preparing':
        bg = AppTheme.saffronSoft;
        fg = AppTheme.saffronDark;
      case 'Ready':
        bg = AppTheme.herbSoft;
        fg = const Color(0xFF235D3F);
      case 'Completed':
        bg = AppTheme.espresso;
        fg = Colors.white;
      case 'Cancelled':
        bg = Colors.red.shade50;
        fg = Colors.red.shade700;
      default:
        bg = AppTheme.sandSoft;
        fg = AppTheme.espresso;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Text(
        status,
        style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }
}
