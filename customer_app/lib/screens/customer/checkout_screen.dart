import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/network/dio_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../providers/auth_provider.dart';
import '../../providers/cart_provider.dart';
import '../../providers/locale_provider.dart';
import '../../providers/orders_provider.dart';
import '../../services/order_service.dart';
import '../../widgets/common/order_pathway_stepper.dart';
import '../../widgets/common/state_views.dart';

/// Checkout screen preserving item notes, order notes, order type, QR table binding, and vouchers.
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _notesCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _tableCtrl = TextEditingController();
  final _cardHolderCtrl = TextEditingController();
  final _cardNumCtrl = TextEditingController();
  final _cardExpCtrl = TextEditingController();
  final _cardCvvCtrl = TextEditingController();
  String _payment = 'Cash_On_Pickup';
  String _onlineMethod = 'safepay'; // 'safepay' | 'card'
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final cart = context.read<CartProvider>();
    final user = context.read<AuthProvider>().user;
    _notesCtrl.text = cart.orderNotes;
    _tableCtrl.text = cart.tableNumber ?? '';
    _phoneCtrl.text = user?.phone ?? '';
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    _addressCtrl.dispose();
    _phoneCtrl.dispose();
    _tableCtrl.dispose();
    _cardHolderCtrl.dispose();
    _cardNumCtrl.dispose();
    _cardExpCtrl.dispose();
    _cardCvvCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirmAndSubmit() async {
    final cart = context.read<CartProvider>();
    final s = context.read<LocaleProvider>().strings;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.confirmOrder, style: const TextStyle(fontWeight: FontWeight.w800)),
        content: Text(
          '${cart.itemCount} items · ${cart.orderType.replaceAll('_', ' ')}'
          '${cart.tableNumber != null ? ' (Table ${cart.tableNumber})' : ''}\n'
          'Estimated ${AppFormatters.formatPkr(cart.total)}\n\n'
          'We will confirm fresh availability and your final bill right away.',
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s.cancel)),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text(s.confirm)),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _submitting = true);
    try {
      final orderService = context.read<OrderService>();
      final dioClient = context.read<DioClient>();
      String? paymentRefNote;
      if (_payment == 'Simulated_Paid') {
        String? last4;
        if (_onlineMethod == 'card') {
          final digits = _cardNumCtrl.text.replaceAll(RegExp(r'\D'), '');
          if (digits.length < 13 || _cardExpCtrl.text.trim().length < 4 || _cardCvvCtrl.text.trim().length < 3) {
            setState(() => _submitting = false);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Please enter valid card details (number, expiry, CVV).')),
            );
            return;
          }
          last4 = digits.substring(digits.length - 4);
        }
        // Only send masked last 4 digits — NEVER send or store raw PAN or CVV!
        final payRes = await dioClient.dio.post<Map<String, dynamic>>(
          '/payments/checkout',
          data: <String, dynamic>{
            'method': _onlineMethod,
            'amount': cart.total,
            'currency': 'PKR',
            'card_last4': ?last4,
            if (_cardHolderCtrl.text.trim().isNotEmpty) 'card_holder': _cardHolderCtrl.text.trim(),
          },
        );
        final ref = payRes.data?['reference']?.toString();
        if (ref != null && ref.isNotEmpty) {
          paymentRefNote = '${_onlineMethod == 'safepay' ? 'Safepay' : 'Card'} Ref: $ref';
        }
      }

      final extraParts = <String>[];
      if (paymentRefNote != null) extraParts.add(paymentRefNote);
      if (cart.orderType == 'delivery' && _addressCtrl.text.trim().isNotEmpty) {
        extraParts.add('Delivery Address: ${_addressCtrl.text.trim()}');
      }
      if (_phoneCtrl.text.trim().isNotEmpty) {
        extraParts.add('Phone: ${_phoneCtrl.text.trim()}');
      }
      if (_notesCtrl.text.trim().isNotEmpty) {
        extraParts.add(_notesCtrl.text.trim());
      }
      final combinedNotes = extraParts.join(' | ');
      final tableValue = cart.orderType == 'dine_in'
          ? (_tableCtrl.text.trim().isNotEmpty ? _tableCtrl.text.trim() : cart.tableNumber)
          : null;

      final order = await orderService.createOrder(
            items: cart.items,
            paymentStatus: _payment,
            orderType: cart.orderType,
            tableNumber: tableValue,
            qrToken: cart.qrToken,
            voucherCode: cart.appliedVoucher?.code,
            notes: combinedNotes,
          );
      cart.clear();
      if (mounted) {
        final ordersProvider = context.read<OrdersProvider>();
        ordersProvider.recordConfirmedOrder(order);
        ordersProvider.loadOrders(silent: true);
        context.go('/order-confirmation', extra: order);
      }
    } catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(DioClient.extractErrorMessage(err))),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final user = context.watch<AuthProvider>().user;
    final s = context.watch<LocaleProvider>().strings;

    if (cart.items.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(s.checkout)),
        body: EmptyStateView(
          icon: Icons.shopping_bag_outlined,
          title: s.emptyCart,
          subtitle: 'Add dishes to your cart first.',
          action: ElevatedButton(onPressed: () => context.go('/menu'), child: Text(s.navMenu)),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(s.checkout)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          OrderPathwayStepper(
            currentStep: _addressCtrl.text.trim().isNotEmpty || cart.orderType != 'delivery' ? 3 : 2,
          ),
          const SizedBox(height: 12),
          // Prominent Order Type selector (Dine-in / Takeaway / Delivery)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(s.orderType, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 8),
                  SegmentedButton<String>(
                    segments: <ButtonSegment<String>>[
                      ButtonSegment<String>(
                        value: 'dine_in',
                        icon: const Icon(Icons.table_restaurant_rounded, size: 16),
                        label: Text(s.dineIn),
                      ),
                      ButtonSegment<String>(
                        value: 'takeaway',
                        icon: const Icon(Icons.shopping_bag_outlined, size: 16),
                        label: Text(s.takeaway),
                      ),
                      ButtonSegment<String>(
                        value: 'delivery',
                        icon: const Icon(Icons.delivery_dining_rounded, size: 16),
                        label: Text(s.delivery),
                      ),
                    ],
                    selected: <String>{cart.orderType},
                    onSelectionChanged: (sel) {
                      if (sel.isNotEmpty) {
                        cart.setOrderType(sel.first);
                        setState(() {});
                      }
                    },
                  ),
                  if (cart.orderType == 'dine_in') ...<Widget>[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _tableCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Table Number (optional)',
                        hintText: 'e.g. 4 or A2',
                        prefixIcon: Icon(Icons.tag_rounded, size: 18),
                      ),
                    ),
                  ],
                  if (cart.orderType == 'delivery') ...<Widget>[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _addressCtrl,
                      maxLines: 2,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Delivery Address',
                        hintText: 'House / Street / Sector (e.g. F-10/3, Islamabad)',
                        prefixIcon: Icon(Icons.location_on_outlined, size: 18),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Contact Phone',
                      hintText: '+92 3XX XXXXXXX',
                      prefixIcon: Icon(Icons.phone_outlined, size: 18),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(user?.name ?? 'Guest', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  Text(user?.email ?? '', style: const TextStyle(color: AppTheme.muted, fontSize: 13)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: <Widget>[
                      Chip(label: Text(cart.orderType == 'dine_in' ? s.dineIn : cart.orderType == 'delivery' ? s.delivery : s.takeaway)),
                      if (cart.tableNumber != null) Chip(label: Text('Table ${cart.tableNumber}')),
                      if (cart.appliedVoucher != null)
                        Chip(
                          label: Text(cart.appliedVoucher!.code),
                          backgroundColor: AppTheme.herbSoft,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text('Payment Method', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 6),
                  RadioGroup<String>(
                    groupValue: _payment == 'Cash_On_Pickup' ? 'cash' : _onlineMethod,
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() {
                        if (v == 'cash') {
                          _payment = 'Cash_On_Pickup';
                        } else {
                          _payment = 'Simulated_Paid';
                          _onlineMethod = v;
                        }
                      });
                    },
                    child: const Column(
                      children: <Widget>[
                        RadioListTile<String>(
                          value: 'cash',
                          title: Text('Cash on Pickup / Delivery', style: TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text('Pay when you receive your order', style: TextStyle(fontSize: 11.5)),
                          contentPadding: EdgeInsets.zero,
                          activeColor: AppTheme.saffron,
                        ),
                        RadioListTile<String>(
                          value: 'safepay',
                          title: Text('Safepay Online (Sandbox)', style: TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text('Pay securely via Safepay checkout (wallets & cards)', style: TextStyle(fontSize: 11.5)),
                          contentPadding: EdgeInsets.zero,
                          activeColor: AppTheme.saffron,
                        ),
                        RadioListTile<String>(
                          value: 'card',
                          title: Text('Credit / Debit Card (Sandbox)', style: TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text('Visa / Mastercard · only last 4 digits sent', style: TextStyle(fontSize: 11.5)),
                          contentPadding: EdgeInsets.zero,
                          activeColor: AppTheme.saffron,
                        ),
                      ],
                    ),
                  ),
                  if (_payment == 'Simulated_Paid' && _onlineMethod == 'card') ...<Widget>[
                    const SizedBox(height: 10),
                    TextField(
                      controller: _cardHolderCtrl,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Cardholder Name',
                        prefixIcon: Icon(Icons.person_outline_rounded, size: 18),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _cardNumCtrl,
                      keyboardType: TextInputType.number,
                      maxLength: 19,
                      decoration: const InputDecoration(
                        labelText: 'Card Number',
                        hintText: '4242 4242 4242 4242',
                        counterText: '',
                        prefixIcon: Icon(Icons.credit_card_rounded, size: 18),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: TextField(
                            controller: _cardExpCtrl,
                            keyboardType: TextInputType.datetime,
                            maxLength: 5,
                            decoration: const InputDecoration(
                              labelText: 'Expiry (MM/YY)',
                              hintText: '12/28',
                              counterText: '',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _cardCvvCtrl,
                            keyboardType: TextInputType.number,
                            obscureText: true,
                            maxLength: 4,
                            decoration: const InputDecoration(
                              labelText: 'CVV',
                              hintText: '•••',
                              counterText: '',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                controller: _notesCtrl,
                maxLines: 3,
                maxLength: 400,
                onChanged: cart.setOrderNotes,
                decoration: InputDecoration(
                  labelText: s.orderNotes,
                  hintText: s.orderNotesHint,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text('Items', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 8),
                  ...cart.items.map(
                    (e) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text('${e.quantity} × ${e.menuItem.name}'),
                                if (e.notes != null && e.notes!.isNotEmpty)
                                  Text(
                                    'Note: ${e.notes}',
                                    style: const TextStyle(fontSize: 11, color: AppTheme.saffronDark),
                                  ),
                              ],
                            ),
                          ),
                          Text(AppFormatters.formatPkr(e.lineTotal), style: const TextStyle(fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  ),
                  const Divider(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(s.subtotal, style: const TextStyle(color: AppTheme.muted)),
                      Text(AppFormatters.formatPkr(cart.subtotal), style: const TextStyle(fontWeight: FontWeight.w600)),
                    ],
                  ),
                  if (cart.deliveryFee > 0)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Text(s.deliveryFee, style: const TextStyle(color: AppTheme.muted)),
                        Text(AppFormatters.formatPkr(cart.deliveryFee), style: const TextStyle(fontWeight: FontWeight.w600)),
                      ],
                    ),
                  if (cart.discountAmount > 0)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Text(s.discount, style: const TextStyle(color: AppTheme.herb)),
                        Text('-${AppFormatters.formatPkr(cart.discountAmount)}', style: const TextStyle(color: AppTheme.herb, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(s.total, style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text(
                        AppFormatters.formatPkr(cart.total),
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.saffron),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          ElevatedButton(
            onPressed: _submitting ? null : _confirmAndSubmit,
            child: _submitting
                ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : Text(s.placeOrder),
          ),
        ],
      ),
    );
  }
}
