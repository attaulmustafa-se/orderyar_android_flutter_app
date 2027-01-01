import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/network/dio_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/order.dart';
import '../../providers/auth_provider.dart';
import '../../providers/cart_provider.dart';
import '../../providers/locale_provider.dart';
import '../../providers/menu_provider.dart';
import '../../providers/orders_provider.dart';
import '../../services/feature_services.dart';
import '../../services/order_service.dart';
import '../../widgets/common/dish_image.dart';
import '../../widgets/common/order_pathway_stepper.dart';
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
  final Map<String, int> _ratedOrders = <String, int>{};
  Timer? _poller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.read<AuthProvider>().isAuthenticated) {
        context.read<OrdersProvider>().loadOrders();
        _loadMyRatings();
      }
      final menu = context.read<MenuProvider>();
      if (menu.items.isEmpty && !menu.loading) {
        menu.loadMenu();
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

  Future<void> _loadMyRatings() async {
    try {
      final map = await context.read<FeedbackService>().fetchMyOrderRatings();
      if (mounted) {
        setState(() {
          _ratedOrders
            ..clear()
            ..addAll(map);
        });
      }
    } catch (_) {
      // Non-blocking
    }
  }

  Future<void> _openRatingSheet(OrderModel order) async {
    int overall = 5;
    final dishRatings = <String, int>{
      for (final item in order.items) item.menuItemId: 5,
    };
    final commentCtrl = TextEditingController();
    bool submitting = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              4,
              20,
              20 + MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'How was ${order.orderNumber}?',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Rate your experience and dishes — your feedback helps our kitchen shine!',
                    style: TextStyle(fontSize: 12.5, color: AppTheme.muted),
                  ),
                  const SizedBox(height: 14),
                  const Text('Overall Experience', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  Row(
                    children: List<Widget>.generate(5, (idx) {
                      final star = idx + 1;
                      return IconButton(
                        onPressed: () => setSheetState(() => overall = star),
                        icon: Icon(
                          star <= overall ? Icons.star_rounded : Icons.star_outline_rounded,
                          color: star <= overall ? AppTheme.amberWarm : AppTheme.muted,
                          size: 34,
                        ),
                      );
                    }),
                  ),
                  if (order.items.isNotEmpty) ...<Widget>[
                    const Divider(height: 18),
                    const Text('Rate Your Dishes', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    const SizedBox(height: 6),
                    ...order.items.map((item) {
                      final cur = dishRatings[item.menuItemId] ?? 5;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                item.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: List<Widget>.generate(5, (idx) {
                                final sVal = idx + 1;
                                return GestureDetector(
                                  onTap: () => setSheetState(() => dishRatings[item.menuItemId] = sVal),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 2),
                                    child: Icon(
                                      sVal <= cur ? Icons.star_rounded : Icons.star_outline_rounded,
                                      size: 20,
                                      color: sVal <= cur ? AppTheme.amberWarm : AppTheme.muted,
                                    ),
                                  ),
                                );
                              }),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: commentCtrl,
                    maxLines: 3,
                    maxLength: 500,
                    decoration: const InputDecoration(
                      labelText: 'Share a note (optional)',
                      hintText: 'Loved the spice level, fresh naan, quick service...',
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: submitting
                          ? null
                          : () async {
                              setSheetState(() => submitting = true);
                              try {
                                await context.read<FeedbackService>().submitOrderFeedback(
                                      orderNumber: order.orderNumber,
                                      rating: overall,
                                      foodRatings: order.items
                                          .map(
                                            (item) => <String, dynamic>{
                                              'menu_item_id': item.menuItemId,
                                              'name': item.name,
                                              'rating': dishRatings[item.menuItemId] ?? overall,
                                            },
                                          )
                                          .toList(),
                                      comment: commentCtrl.text.trim(),
                                    );
                                if (mounted) {
                                  setState(() => _ratedOrders[order.orderNumber] = overall);
                                }
                                if (ctx.mounted) Navigator.pop(ctx);
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Thank you for rating your meal!')),
                                  );
                                }
                              } catch (err) {
                                setSheetState(() => submitting = false);
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(DioClient.extractErrorMessage(err))),
                                  );
                                }
                              }
                            },
                      icon: const Icon(Icons.favorite_rounded, size: 17),
                      label: Text(submitting ? 'Submitting...' : 'Submit Review'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _reorder(OrderModel order) {
    final menuItems = context.read<MenuProvider>().items;
    final cart = context.read<CartProvider>();
    var added = 0;
    for (final line in order.items) {
      final matches = menuItems.where((m) => m.id == line.menuItemId);
      if (matches.isNotEmpty) {
        if (cart.addItem(matches.first, quantity: line.quantity, notes: line.notes)) {
          added++;
        }
      }
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            added > 0
                ? 'Added $added item${added > 1 ? 's' : ''} from ${order.orderNumber} to cart!'
                : 'These items are currently unavailable.',
          ),
          action: added > 0
              ? SnackBarAction(
                  label: 'Cart',
                  textColor: AppTheme.amberWarm,
                  onPressed: () => context.push('/cart'),
                )
              : null,
        ),
      );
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

  void _showReceipt(OrderModel order) {
    final buffer = StringBuffer()
      ..writeln('ORDERYAR BISTRO — OFFICIAL RECEIPT')
      ..writeln('Order #: ${order.orderNumber}')
      ..writeln('Status: ${order.status}')
      ..writeln('Type: ${order.orderType.replaceAll('_', ' ').toUpperCase()}${order.tableNumber != null ? ' (Table ${order.tableNumber})' : ''}')
      ..writeln('Payment: ${order.paymentStatus.replaceAll('_', ' ')}')
      ..writeln('--------------------------------');
    for (final item in order.items) {
      buffer.writeln('${item.quantity}x ${item.name} — ${AppFormatters.formatPkr(item.lineTotal)}');
      if (item.notes != null && item.notes!.isNotEmpty) {
        buffer.writeln('   Note: ${item.notes}');
      }
    }
    buffer.writeln('--------------------------------');
    buffer.writeln('Subtotal: ${AppFormatters.formatPkr(order.subtotal)}');
    if (order.deliveryFee > 0) {
      buffer.writeln('Delivery Fee: ${AppFormatters.formatPkr(order.deliveryFee)}');
    }
    if (order.discountAmount > 0) {
      buffer.writeln('Discount (${order.voucherCode ?? ''}): -${AppFormatters.formatPkr(order.discountAmount)}');
    }
    buffer.writeln('TOTAL: ${AppFormatters.formatPkr(order.total)}');
    final receiptText = buffer.toString();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'ORDERYAR DIGITAL RECEIPT',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: AppTheme.saffron),
                      ),
                      Text('Orderyar Bistro — Islamabad', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    ],
                  ),
                  OrderStatusBadge(status: order.status),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                '${order.orderNumber} · ${order.orderType.replaceAll('_', ' ').toUpperCase()}${order.tableNumber != null ? ' · Table ${order.tableNumber}' : ''}',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.muted),
              ),
              const Divider(height: 20),
              ...order.items.map(
                (i) {
                  final matched = context.read<MenuProvider>().items.where((m) => m.id == i.menuItemId).toList();
                  final imgUrl = matched.isNotEmpty ? matched.first.imageUrl : '';
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: <Widget>[
                        DishImage(
                          url: imgUrl,
                          height: 40,
                          width: 40,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text('${i.quantity} × ${i.name}', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                              if (i.notes != null && i.notes!.isNotEmpty)
                                Text('Note: ${i.notes}', style: const TextStyle(fontSize: 11, color: AppTheme.saffronDark)),
                            ],
                          ),
                        ),
                        Text(AppFormatters.formatPkr(i.lineTotal), style: const TextStyle(fontWeight: FontWeight.w700)),
                      ],
                    ),
                  );
                },
              ),
              const Divider(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  const Text('Subtotal', style: TextStyle(color: AppTheme.muted)),
                  Text(AppFormatters.formatPkr(order.subtotal)),
                ],
              ),
              if (order.deliveryFee > 0)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    const Text('Delivery Fee', style: TextStyle(color: AppTheme.muted)),
                    Text(AppFormatters.formatPkr(order.deliveryFee)),
                  ],
                ),
              if (order.discountAmount > 0)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text('Discount (${order.voucherCode ?? ''})', style: const TextStyle(color: AppTheme.herb)),
                    Text('-${AppFormatters.formatPkr(order.discountAmount)}', style: const TextStyle(color: AppTheme.herb, fontWeight: FontWeight.w700)),
                  ],
                ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  const Text('Total Paid / Due', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  Text(AppFormatters.formatPkr(order.total), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: AppTheme.saffron)),
                ],
              ),
              if (order.notes != null && order.notes!.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                Text('Notes: ${order.notes}', style: const TextStyle(fontSize: 11.5, color: AppTheme.muted)),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: receiptText));
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Receipt copied to clipboard.')),
                      );
                    }
                  },
                  icon: const Icon(Icons.copy_rounded, size: 17),
                  label: const Text('Copy Receipt'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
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
    final rawOrders = ordersProvider.orders;
    final query = _lookupCtrl.text.trim().toLowerCase();
    final orders = query.isEmpty
        ? rawOrders
        : rawOrders.where((o) {
            return o.orderNumber.toLowerCase().contains(query) ||
                o.status.toLowerCase().contains(query) ||
                o.items.any((it) => it.name.toLowerCase().contains(query));
          }).toList();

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
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: OrderPathwayStepper(currentStep: 4),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _lookupCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Search by dish name or ORD-...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 18),
                      suffixIcon: _lookupCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () {
                                _lookupCtrl.clear();
                                setState(() {});
                              },
                            )
                          : null,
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
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 108),
                              itemCount: orders.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 12),
                              itemBuilder: (_, idx) {
                                final order = orders[idx];
                                final isCancelled = order.status == 'Cancelled';
                                final stepIdx = isCancelled
                                    ? -1
                                    : AppConstants.orderStatuses.indexOf(order.status).clamp(0, 3);
                                final stripeColor = isCancelled
                                    ? Colors.red.shade600
                                    : order.status == 'Completed'
                                        ? AppTheme.herb
                                        : AppTheme.saffron;
                                final isDark = Theme.of(context).brightness == Brightness.dark;
                                return InkWell(
                                  borderRadius: BorderRadius.circular(20),
                                  onTap: () => _showReceipt(order),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: isDark ? AppTheme.darkSurface : Colors.white,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: isDark ? AppTheme.darkBorder : AppTheme.sandBorder,
                                      ),
                                      boxShadow: AppTheme.softShadow(isDark),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: IntrinsicHeight(
                                      child: Row(
                                        crossAxisAlignment: CrossAxisAlignment.stretch,
                                        children: <Widget>[
                                          Container(width: 5, color: stripeColor),
                                          Expanded(
                                            child: Padding(
                                              padding: const EdgeInsets.all(15),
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
                                                      if (order.estimatedMinutes != null &&
                                                          order.status != 'Completed' &&
                                                          order.status != 'Cancelled')
                                                        Text(
                                                          '· Est. ~${order.estimatedMinutes} min*',
                                                          style: const TextStyle(
                                                            fontSize: 10.5,
                                                            fontWeight: FontWeight.w800,
                                                            color: AppTheme.saffron,
                                                          ),
                                                        ),
                                                      if (order.voucherCode != null)
                                                        Text(
                                                          '· ${order.voucherCode} (-${AppFormatters.formatPkr(order.discountAmount)})',
                                                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppTheme.herb),
                                                        ),
                                                    ],
                                                  ),
                                                  if (order.estimatedMinutes != null &&
                                                      order.status != 'Completed' &&
                                                      order.status != 'Cancelled')
                                                    const Padding(
                                                      padding: EdgeInsets.only(top: 2),
                                                      child: Text(
                                                        '*Delivery/prep time may vary due to kitchen load & traffic.',
                                                        style: TextStyle(fontSize: 9.5, color: AppTheme.muted, fontStyle: FontStyle.italic),
                                                      ),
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
                                        if (order.items.isNotEmpty) ...<Widget>[
                                          SizedBox(
                                            height: 50,
                                            child: ListView.separated(
                                              scrollDirection: Axis.horizontal,
                                              itemCount: order.items.length,
                                              separatorBuilder: (_, _) => const SizedBox(width: 8),
                                              itemBuilder: (_, itemIdx) {
                                                final line = order.items[itemIdx];
                                                final matched = context
                                                    .watch<MenuProvider>()
                                                    .items
                                                    .where((m) => m.id == line.menuItemId)
                                                    .toList();
                                                final imgUrl = matched.isNotEmpty ? matched.first.imageUrl : '';
                                                return Container(
                                                  padding: const EdgeInsets.only(right: 10),
                                                  decoration: BoxDecoration(
                                                    color: Theme.of(context).brightness == Brightness.dark
                                                        ? AppTheme.darkBg
                                                        : AppTheme.cream,
                                                    borderRadius: BorderRadius.circular(12),
                                                    border: Border.all(
                                                      color: Theme.of(context).brightness == Brightness.dark
                                                          ? AppTheme.darkBorder
                                                          : AppTheme.sandBorder,
                                                    ),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: <Widget>[
                                                      DishImage(
                                                        url: imgUrl,
                                                        height: 48,
                                                        width: 48,
                                                        borderRadius: BorderRadius.circular(11),
                                                      ),
                                                      const SizedBox(width: 8),
                                                      Column(
                                                        mainAxisAlignment: MainAxisAlignment.center,
                                                        crossAxisAlignment: CrossAxisAlignment.start,
                                                        children: <Widget>[
                                                          Text(
                                                            '${line.quantity}× ${line.name}',
                                                            maxLines: 1,
                                                            overflow: TextOverflow.ellipsis,
                                                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                                                          ),
                                                          Text(
                                                            AppFormatters.formatPkr(line.lineTotal),
                                                            style: const TextStyle(fontSize: 10.5, color: AppTheme.muted),
                                                          ),
                                                        ],
                                                      ),
                                                    ],
                                                  ),
                                                );
                                              },
                                            ),
                                          ),
                                          const SizedBox(height: 10),
                                        ],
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
                                        Wrap(
                                          alignment: WrapAlignment.end,
                                          spacing: 4,
                                          runSpacing: 2,
                                          children: <Widget>[
                                            if (order.status == 'Completed' && _ratedOrders.containsKey(order.orderNumber))
                                              Padding(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                                                child: Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: <Widget>[
                                                    const Icon(Icons.star_rounded, size: 16, color: AppTheme.amberWarm),
                                                    const SizedBox(width: 2),
                                                    Text(
                                                      'Rated ${_ratedOrders[order.orderNumber]}/5',
                                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.amberWarm),
                                                    ),
                                                  ],
                                                ),
                                              )
                                            else if (order.status == 'Completed')
                                              TextButton.icon(
                                                onPressed: () => _openRatingSheet(order),
                                                icon: const Icon(Icons.star_outline_rounded, size: 16, color: AppTheme.amberWarm),
                                                label: const Text('Rate & Review', style: TextStyle(fontSize: 12, color: AppTheme.amberWarm, fontWeight: FontWeight.w700)),
                                              ),
                                            TextButton.icon(
                                              onPressed: () => _reorder(order),
                                              icon: const Icon(Icons.replay_rounded, size: 16, color: AppTheme.herb),
                                              label: const Text('Reorder', style: TextStyle(fontSize: 12, color: AppTheme.herb, fontWeight: FontWeight.w700)),
                                            ),
                                            TextButton.icon(
                                              onPressed: () => _showReceipt(order),
                                              icon: const Icon(Icons.receipt_long_rounded, size: 16),
                                              label: Text(
                                                order.status == 'Completed' ? 'View Receipt' : 'Order Receipt',
                                                style: const TextStyle(fontSize: 12),
                                              ),
                                            ),
                                            if (order.canRequestCancellation)
                                              TextButton.icon(
                                                style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
                                                onPressed: () => _requestCancellation(order),
                                                icon: const Icon(Icons.cancel_outlined, size: 16),
                                                label: Text(s.requestCancel, style: const TextStyle(fontSize: 12)),
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                            ),
                                          ),
                                        ],
                                      ),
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
