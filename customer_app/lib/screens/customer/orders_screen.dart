import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/network/dio_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/order.dart';
import '../../providers/auth_provider.dart';
import '../../providers/locale_provider.dart';
import '../../providers/orders_provider.dart';
import '../../services/feature_services.dart';
import '../../services/order_service.dart';
import '../../widgets/common/state_views.dart';

const List<String> _cancelReasons = <String>[
  'Changed my mind',
  'Ordered by mistake',
  'Wrong items or quantity',
  'Taking too long',
  'Need to change order details',
  'Other',
];

/// Order Tracking screen with live 8s polling, notes, voucher/table metadata, and admin-controlled cancellation requests.
class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  final _lookupCtrl = TextEditingController();
  Timer? _poller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.read<AuthProvider>().isAuthenticated) {
        context.read<OrdersProvider>().loadOrders();
      }
      _poller = Timer.periodic(const Duration(seconds: 8), (_) {
        if (!mounted) return;
        final auth = context.read<AuthProvider>();
        final orders = context.read<OrdersProvider>();
        if (auth.isAuthenticated && orders.hasActiveOrder) {
          orders.loadOrders(silent: true);
        }
      });
    });
  }

  @override
  void dispose() {
    _poller?.cancel();
    _lookupCtrl.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    final ref = _lookupCtrl.text.trim();
    if (ref.isEmpty) return;
    try {
      final found = await context.read<OrderService>().fetchOrderByRef(ref);
      if (!mounted) return;
      context.push('/order-confirmation', extra: found);
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(DioClient.extractErrorMessage(err))),
      );
    }
  }

  Future<void> _requestCancellation(OrderModel order) async {
    final s = context.read<LocaleProvider>().strings;
    String selectedReason = _cancelReasons.first;
    final customCtrl = TextEditingController();

    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(s.cancelReasonTitle, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                RadioGroup<String>(
                  groupValue: selectedReason,
                  onChanged: (v) {
                    if (v != null) setDialogState(() => selectedReason = v);
                  },
                  child: Column(
                    children: _cancelReasons
                        .map(
                          (r) => RadioListTile<String>(
                            value: r,
                            title: Text(r, style: const TextStyle(fontSize: 13)),
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        )
                        .toList(),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: customCtrl,
                  maxLines: 2,
                  maxLength: 300,
                  decoration: InputDecoration(hintText: s.customReasonHint),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s.cancel)),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text(s.requestCancel)),
          ],
        ),
      ),
    );

    if (submitted != true || !mounted) return;
    try {
      await context.read<CancellationService>().submitRequest(
            orderNumber: order.orderNumber,
            reason: selectedReason,
            customReason: customCtrl.text.trim(),
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.cancelSubmitted)));
        context.read<OrdersProvider>().loadOrders();
      }
    } catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(DioClient.extractErrorMessage(err))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final ordersProvider = context.watch<OrdersProvider>();
    final s = context.watch<LocaleProvider>().strings;
    final orders = ordersProvider.orders;

    if (!auth.isAuthenticated) {
      return Scaffold(
        appBar: AppBar(title: Text(s.myOrders)),
        body: EmptyStateView(
          icon: Icons.lock_outline_rounded,
          title: 'Sign in to track your orders',
          subtitle: 'Order history and live kitchen updates are linked to your account.',
          action: ElevatedButton(onPressed: () => context.push('/login'), child: Text(s.signIn)),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(s.myOrders),
        actions: <Widget>[
          IconButton(onPressed: () => ordersProvider.loadOrders(), icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _lookupCtrl,
                    decoration: const InputDecoration(
                      hintText: 'Lookup ORD-...',
                      prefixIcon: Icon(Icons.search_rounded, size: 18),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(onPressed: _lookup, child: const Text('Find')),
              ],
            ),
          ),
          Expanded(
            child: ordersProvider.loading && orders.isEmpty
                ? LoadingView(message: s.loading)
                : ordersProvider.error != null && orders.isEmpty
                    ? ErrorStateView(message: ordersProvider.error!, onRetry: () => ordersProvider.loadOrders())
                    : orders.isEmpty
                        ? EmptyStateView(
                            icon: Icons.receipt_long_outlined,
                            title: 'No orders yet',
                            subtitle: 'Place your first order to watch it progress live.',
                            action: ElevatedButton(onPressed: () => context.go('/menu'), child: Text(s.navMenu)),
                          )
                        : RefreshIndicator(
                            color: AppTheme.saffron,
                            onRefresh: () => ordersProvider.loadOrders(),
                            child: ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                              itemCount: orders.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 12),
                              itemBuilder: (_, idx) {
                                final order = orders[idx];
                                final isCancelled = order.status == 'Cancelled';
                                final stepIdx = isCancelled
                                    ? -1
                                    : AppConstants.orderStatuses.indexOf(order.status).clamp(0, 3);
                                return Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: <Widget>[
                                            Text(order.orderNumber, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                            OrderStatusBadge(status: order.status),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          children: <Widget>[
                                            Text(
                                              '${order.orderType.replaceAll('_', ' ').toUpperCase()}${order.tableNumber != null ? ' · TABLE ${order.tableNumber}' : ''}',
                                              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppTheme.muted),
                                            ),
                                            if (order.voucherCode != null)
                                              Text(
                                                '· ${order.voucherCode} (-${AppFormatters.formatPkr(order.discountAmount)})',
                                                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppTheme.herb),
                                              ),
                                          ],
                                        ),
                                        if (!isCancelled) ...<Widget>[
                                          const SizedBox(height: 10),
                                          Row(
                                            children: List<Widget>.generate(
                                              AppConstants.orderStatuses.length,
                                              (i) => Expanded(
                                                child: Container(
                                                  margin: const EdgeInsets.only(right: 4),
                                                  height: 5,
                                                  decoration: BoxDecoration(
                                                    color: i <= stepIdx ? AppTheme.saffron : AppTheme.sandSoft,
                                                    borderRadius: BorderRadius.circular(99),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: AppConstants.orderStatuses
                                                .map(
                                                  (label) => Text(
                                                    s.localizeStatus(label),
                                                    style: TextStyle(
                                                      fontSize: 9.5,
                                                      fontWeight: label == order.status ? FontWeight.w800 : FontWeight.w500,
                                                      color: label == order.status ? AppTheme.saffron : AppTheme.muted,
                                                    ),
                                                  ),
                                                )
                                                .toList(),
                                          ),
                                        ],
                                        if (order.notes != null && order.notes!.isNotEmpty) ...<Widget>[
                                          const SizedBox(height: 8),
                                          Text('Note: ${order.notes}', style: const TextStyle(fontSize: 11.5, color: AppTheme.saffronDark)),
                                        ],
                                        if (order.cancellationStatus != 'No Request') ...<Widget>[
                                          const SizedBox(height: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: order.cancellationStatus == 'Approved'
                                                  ? AppTheme.herbSoft
                                                  : order.cancellationStatus == 'Rejected'
                                                      ? Colors.red.shade50
                                                      : AppTheme.amberSoft,
                                              borderRadius: BorderRadius.circular(99),
                                            ),
                                            child: Text(
                                              'Cancellation: ${order.cancellationStatus}',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: order.cancellationStatus == 'Rejected'
                                                    ? Colors.red.shade700
                                                    : AppTheme.espresso,
                                              ),
                                            ),
                                          ),
                                        ],
                                        const Divider(height: 20),
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: <Widget>[
                                            Text(
                                              '${order.items.fold<int>(0, (sum, i) => sum + i.quantity)} items · ${order.source == 'ai_agent' ? 'AI' : order.source == 'qr' ? 'QR' : 'Cart'}',
                                              style: const TextStyle(fontSize: 12, color: AppTheme.muted),
                                            ),
                                            Text(AppFormatters.formatPkr(order.total), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                          ],
                                        ),
                                        if (order.canRequestCancellation) ...<Widget>[
                                          const SizedBox(height: 10),
                                          Align(
                                            alignment: AlignmentDirectional.centerEnd,
                                            child: TextButton.icon(
                                              style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
                                              onPressed: () => _requestCancellation(order),
                                              icon: const Icon(Icons.cancel_outlined, size: 16),
                                              label: Text(s.requestCancel, style: const TextStyle(fontSize: 12)),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}
