import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Branded pulsing Orderyar Logo loader replacing generic circular spinners.
class OrderyarLogoLoader extends StatefulWidget {
  const OrderyarLogoLoader({super.key, this.size = 56});

  final double size;

  @override
  State<OrderyarLogoLoader> createState() => _OrderyarLogoLoaderState();
}

class _OrderyarLogoLoaderState extends State<OrderyarLogoLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _pulse;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    )..repeat(reverse: true);
    _pulse = Tween<double>(begin: 0.90, end: 1.07).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOutCubic),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, _) {
        return SizedBox(
          width: s + 16,
          height: s + 16,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              Opacity(
                opacity: (0.45 - (_pulse.value - 0.90) * 1.8).clamp(0.12, 0.45),
                child: Transform.scale(
                  scale: _pulse.value + 0.08,
                  child: Container(
                    width: s + 10,
                    height: s + 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: AppTheme.amberWarm, width: 1.8),
                    ),
                  ),
                ),
              ),
              Transform.scale(
                scale: _pulse.value,
                child: Container(
                  width: s,
                  height: s,
                  padding: EdgeInsets.all(s * 0.14),
                  decoration: BoxDecoration(
                    color: AppTheme.saffron,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppTheme.amberWarm, width: 1.6),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: AppTheme.saffron.withValues(alpha: 0.22),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: Image.asset(
                      'assets/images/orderyar_logo.png',
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const Icon(
                        Icons.restaurant_rounded,
                        color: AppTheme.amberWarm,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Reusable loading, empty, error, offline, and status badge widgets.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.message = 'Preparing Orderyar...'});

  final String message;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const OrderyarLogoLoader(size: 58),
            const SizedBox(height: 16),
            Text(
              message,
              style: TextStyle(
                color: isDark ? AppTheme.darkMuted : AppTheme.muted,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              height: 68,
              width: 68,
              decoration: BoxDecoration(
                color: isDark ? AppTheme.darkSurface : AppTheme.sandSoft,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: isDark ? AppTheme.darkBorder : AppTheme.sandBorder,
                ),
              ),
              child: Icon(
                icon,
                size: 32,
                color: isDark ? AppTheme.amberWarm : AppTheme.saffron,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: isDark ? AppTheme.darkText : AppTheme.espresso,
              ),
              textAlign: TextAlign.center,
            ),
            if (subtitle != null) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                style: TextStyle(
                  color: isDark ? AppTheme.darkMuted : AppTheme.muted,
                  fontSize: 13.5,
                  height: 1.4,
                ),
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

/// Returns true if an error message indicates missing internet connectivity.
bool isNoInternetMessage(String msg) {
  final m = msg.toLowerCase();
  return m.contains('no internet') ||
      m.contains('connection') ||
      m.contains('socketexception') ||
      m.contains('failed host lookup') ||
      m.contains('network is unreachable') ||
      m.contains('timed out');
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
    final offline = isNoInternetMessage(message);
    return EmptyStateView(
      icon: offline ? Icons.wifi_off_rounded : Icons.error_outline_rounded,
      title: offline ? 'No Internet Connection' : 'Something went wrong',
      subtitle: offline
          ? 'Please check your Wi-Fi or mobile data and try again.'
          : message,
      action: onRetry != null
          ? ElevatedButton.icon(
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
    this.compact = false,
  });

  final bool isAvailable;
  final int? stockQuantity;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final outOfStock = !isAvailable || (stockQuantity != null && stockQuantity! <= 0);
    final lowStock = !outOfStock && stockQuantity != null && stockQuantity! <= 5;

    final Color bg;
    final Color fg;
    final String label;
    if (outOfStock) {
      bg = const Color(0xFFFDE8E8);
      fg = const Color(0xFFB3261E);
      label = 'Sold Out';
    } else if (lowStock) {
      bg = AppTheme.amberSoft;
      fg = const Color(0xFF8A5405);
      label = compact ? '$stockQuantity left' : 'Only $stockQuantity left';
    } else {
      bg = AppTheme.herbSoft;
      fg = AppTheme.herb;
      label = compact ? 'Fresh' : 'In Stock';
    }

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontSize: compact ? 10 : 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class OrderStatusBadge extends StatelessWidget {
  const OrderStatusBadge({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg) = switch (status) {
      'Pending' => (AppTheme.amberSoft, const Color(0xFF8A5405)),
      'Preparing' => (const Color(0xFFE6EEFA), const Color(0xFF1D4D8F)),
      'Ready' => (AppTheme.herbSoft, AppTheme.herb),
      'Completed' => (AppTheme.sandSoft, AppTheme.espresso),
      'Cancelled' => (const Color(0xFFFDE8E8), const Color(0xFFB3261E)),
      _ => (AppTheme.sandSoft, AppTheme.muted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status,
        style: TextStyle(color: fg, fontSize: 11.5, fontWeight: FontWeight.w800),
      ),
    );
  }
}

class CancellationStatusBadge extends StatelessWidget {
  const CancellationStatusBadge({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    if (status == 'No Request' || status.isEmpty) return const SizedBox.shrink();
    final (Color bg, Color fg) = switch (status) {
      'Pending Approval' => (AppTheme.amberSoft, const Color(0xFF8A5405)),
      'Approved' => (const Color(0xFFFDE8E8), const Color(0xFFB3261E)),
      'Rejected' => (const Color(0xFFEAE5DD), AppTheme.muted),
      _ => (AppTheme.sandSoft, AppTheme.muted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        'Cancel: $status',
        style: TextStyle(color: fg, fontSize: 10.5, fontWeight: FontWeight.w700),
      ),
    );
  }
}
