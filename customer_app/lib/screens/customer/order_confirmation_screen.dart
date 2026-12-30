import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/order.dart';
import '../../widgets/common/state_views.dart';

/// Backend-verified receipt displayed after explicit order confirmation.
class OrderConfirmationScreen extends StatelessWidget {
  const OrderConfirmationScreen({super.key, this.order});

  final OrderModel? order;

  @override
  Widget build(BuildContext context) {
    if (order == null) {
      return Scaffold(
        body: EmptyStateView(
          icon: Icons.check_circle_outline_rounded,
          title: 'Order confirmed',
          subtitle: 'View your latest orders inside Order Tracking.',
          action: ElevatedButton(
            onPressed: () => context.go('/orders'),
            child: const Text('Track Orders'),
          ),
        ),
      );
    }

    final data = order!;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: <Widget>[
            const SizedBox(height: 20),
            Center(
              child: Container(
                height: 76,
                width: 76,
                decoration: const BoxDecoration(
                  color: AppTheme.herbSoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.check_rounded, size: 42, color: AppTheme.herb),
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Order Confirmed!',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppTheme.espresso),
            ),
            const SizedBox(height: 6),
            const Text(
              'Your meal is confirmed and heading straight to our kitchen!',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.muted, fontSize: 13.5),
            ),
            const SizedBox(height: 24),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Text(
                          data.orderNumber,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                        ),
                        OrderStatusBadge(status: data.status),
                      ],
                    ),
                    const Divider(height: 22),
                    ...data.items.map(
                      (i) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            Expanded(child: Text('${i.quantity} × ${i.name}')),
                            Text(
                              AppFormatters.formatPkr(i.lineTotal),
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 22),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        const Text('Verified Total', style: TextStyle(fontWeight: FontWeight.w800)),
                        Text(
                          AppFormatters.formatPkr(data.total),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.saffron,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 22),
            ElevatedButton(
              onPressed: () => context.go('/orders'),
              child: const Text('Track Order Live'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: () => context.go('/'),
              child: const Text('Back to Home'),
            ),
          ],
        ),
      ),
    );
  }
}
