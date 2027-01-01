import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/network/dio_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../providers/auth_provider.dart';
import '../../providers/cart_provider.dart';
import '../../providers/customer_prefs_provider.dart';
import '../../providers/locale_provider.dart';
import '../../providers/orders_provider.dart';
import '../../services/extra_services.dart';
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
  final _areaCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _tableCtrl = TextEditingController();
  final _cardHolderCtrl = TextEditingController();
  final _cardNumCtrl = TextEditingController();
  final _cardExpCtrl = TextEditingController();
  final _cardCvvCtrl = TextEditingController();
  String _payment = 'Cash_On_Pickup';
  String _onlineMethod = 'safepay'; // 'safepay' | 'card'
  double? _gpsLat;
  double? _gpsLng;
  bool _locating = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final cart = context.read<CartProvider>();
    final user = context.read<AuthProvider>().user;
    final defaultAddr = context.read<CustomerPrefsProvider>().defaultAddress;
    _notesCtrl.text = cart.orderNotes;
    _tableCtrl.text = cart.tableNumber ?? '';
    _phoneCtrl.text = user?.phone ?? '';
    if (defaultAddr != null) {
      _addressCtrl.text = defaultAddr.addressText;
      _areaCtrl.text = defaultAddr.areaLabel ?? '';
      _gpsLat = defaultAddr.lat;
      _gpsLng = defaultAddr.lng;
    }
  }

  Future<void> _detectCurrentLocation() async {
    setState(() => _locating = true);
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        throw Exception('Please turn on GPS / Location Services on your phone.');
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        throw Exception('Location permission denied. You can still type your address manually.');
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 12),
        ),
      );
      if (!mounted) return;
      setState(() {
        _gpsLat = pos.latitude;
        _gpsLng = pos.longitude;
        if (_areaCtrl.text.trim().isEmpty) {
          _areaCtrl.text = 'GPS Pin (${pos.latitude.toStringAsFixed(3)}, ${pos.longitude.toStringAsFixed(3)})';
        }
        if (_addressCtrl.text.trim().isEmpty) {
          _addressCtrl.text = 'Current Location (${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)})';
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Location detected! Add house/street note if needed.')),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _saveCurrentAddress() async {
    final text = _addressCtrl.text.trim();
    if (text.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter an address first before saving.')),
      );
      return;
    }
    final labelCtrl = TextEditingController(text: 'Home');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save Address'),
        content: TextField(
          controller: labelCtrl,
          decoration: const InputDecoration(labelText: 'Label (Home, Office, Hostel...)'),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<CustomerPrefsProvider>().addAddress(
            label: labelCtrl.text.trim().isEmpty ? 'Saved' : labelCtrl.text.trim(),
            addressText: text,
            areaLabel: _areaCtrl.text.trim().isEmpty ? null : _areaCtrl.text.trim(),
            lat: _gpsLat,
            lng: _gpsLng,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Address saved!')));
      }
    } catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(DioClient.extractErrorMessage(err))));
      }
    }
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    _addressCtrl.dispose();
    _areaCtrl.dispose();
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.confirmOrder, style: const TextStyle(fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              '${cart.itemCount} item${cart.itemCount == 1 ? '' : 's'} · ${cart.orderType.replaceAll('_', ' ').toUpperCase()}'
              '${cart.tableNumber != null ? ' (Table ${cart.tableNumber})' : ''}',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: isDark ? AppTheme.darkMuted : AppTheme.muted),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: isDark ? AppTheme.saffron.withValues(alpha: 0.25) : AppTheme.sandSoft,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.saffron.withValues(alpha: 0.4)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    'Estimated Total',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: isDark ? AppTheme.darkText : AppTheme.espresso,
                    ),
                  ),
                  Text(
                    AppFormatters.formatPkr(cart.total),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: isDark ? AppTheme.amberWarm : AppTheme.saffron,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'We will confirm fresh availability and your final bill right away.',
              style: TextStyle(fontSize: 12, color: isDark ? AppTheme.darkMuted : AppTheme.muted),
            ),
          ],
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

      final Map<String, dynamic>? deliveryLoc = cart.orderType == 'delivery' &&
              (_addressCtrl.text.trim().isNotEmpty || _areaCtrl.text.trim().isNotEmpty || _gpsLat != null)
          ? <String, dynamic>{
              if (_areaCtrl.text.trim().isNotEmpty) 'area_label': _areaCtrl.text.trim(),
              if (_addressCtrl.text.trim().isNotEmpty) 'address_text': _addressCtrl.text.trim(),
              if (_gpsLat != null) 'lat': _gpsLat,
              if (_gpsLng != null) 'lng': _gpsLng,
            }
          : null;

      final order = await orderService.createOrder(
            items: cart.items,
            paymentStatus: _payment,
            orderType: cart.orderType,
            tableNumber: tableValue,
            qrToken: cart.qrToken,
            voucherCode: cart.appliedVoucher?.code,
            notes: combinedNotes,
            deliveryLocation: deliveryLoc,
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
          icon: Icons.shopping_cart_outlined,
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
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<String>(
                      showSelectedIcon: false,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      segments: <ButtonSegment<String>>[
                        ButtonSegment<String>(
                          value: 'dine_in',
                          label: Text(s.dineIn, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis),
                        ),
                        ButtonSegment<String>(
                          value: 'takeaway',
                          label: Text(s.takeaway, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis),
                        ),
                        ButtonSegment<String>(
                          value: 'delivery',
                          label: Text(s.delivery, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis),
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
                    Builder(builder: (ctx) {
                      final saved = ctx.watch<CustomerPrefsProvider>().addresses;
                      if (saved.isEmpty) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: saved
                              .map(
                                (SavedAddressModel a) => ActionChip(
                                  avatar: const Icon(Icons.bookmark_rounded, size: 15, color: AppTheme.saffron),
                                  label: Text(a.label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                                  onPressed: () {
                                    setState(() {
                                      _addressCtrl.text = a.addressText;
                                      _areaCtrl.text = a.areaLabel ?? '';
                                      _gpsLat = a.lat;
                                      _gpsLng = a.lng;
                                    });
                                  },
                                ),
                              )
                              .toList(),
                        ),
                      );
                    }),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _locating ? null : _detectCurrentLocation,
                            icon: Icon(_locating ? Icons.hourglass_top_rounded : Icons.my_location_rounded, size: 16),
                            label: Text(_locating ? 'Locating...' : 'Use Current Location', style: const TextStyle(fontSize: 12)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.outlined(
                          tooltip: 'Save this address',
                          onPressed: _saveCurrentAddress,
                          icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _areaCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Area / Sector / Zone (e.g. F-10, G-11)',
                        prefixIcon: Icon(Icons.map_outlined, size: 18),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _addressCtrl,
                      maxLines: 2,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Delivery Address',
                        hintText: 'House / Street / Apartment details',
                        prefixIcon: Icon(Icons.location_on_outlined, size: 18),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: AppTheme.herbSoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Row(
                        children: <Widget>[
                          Icon(Icons.schedule_rounded, size: 17, color: AppTheme.herb),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Estimated Delivery: ~30–35 min*\n*Times may fluctuate slightly due to kitchen load, weather & traffic.',
                              style: TextStyle(fontSize: 11, color: AppTheme.espresso, height: 1.3),
                            ),
                          ),
                        ],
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
                    runSpacing: 6,
                    children: <Widget>[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: AppTheme.sandSoft,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          cart.orderType == 'dine_in' ? s.dineIn : cart.orderType == 'delivery' ? s.delivery : s.takeaway,
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppTheme.saffron),
                        ),
                      ),
                      if (cart.tableNumber != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: AppTheme.sandSoft,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            'Table ${cart.tableNumber}',
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppTheme.espresso),
                          ),
                        ),
                      if (cart.appliedVoucher != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: AppTheme.herbSoft,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            'Voucher: ${cart.appliedVoucher!.code}',
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF002112)),
                          ),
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
                  const SizedBox(height: 10),
                  _PaymentOptionTile(
                    selected: _payment == 'Cash_On_Pickup',
                    title: 'Cash on Pickup / Delivery',
                    subtitle: 'Pay when you receive your order',
                    badge: _BrandBadge(text: 'CASH', bg: AppTheme.herb, fg: Colors.white),
                    onTap: () => setState(() => _payment = 'Cash_On_Pickup'),
                  ),
                  const SizedBox(height: 8),
                  _PaymentOptionTile(
                    selected: _payment == 'Simulated_Paid' && _onlineMethod == 'easypaisa',
                    title: 'EasyPaisa',
                    subtitle: 'Instant mobile wallet via Safepay',
                    badge: _BrandBadge(text: 'ep', bg: const Color(0xFF00A859), fg: Colors.white),
                    onTap: () => setState(() {
                      _payment = 'Simulated_Paid';
                      _onlineMethod = 'easypaisa';
                    }),
                  ),
                  const SizedBox(height: 8),
                  _PaymentOptionTile(
                    selected: _payment == 'Simulated_Paid' && _onlineMethod == 'jazzcash',
                    title: 'JazzCash',
                    subtitle: 'Mobile wallet checkout via Safepay',
                    badge: _BrandBadge(text: 'JC', bg: const Color(0xFFD91F26), fg: const Color(0xFFFFD100)),
                    onTap: () => setState(() {
                      _payment = 'Simulated_Paid';
                      _onlineMethod = 'jazzcash';
                    }),
                  ),
                  const SizedBox(height: 8),
                  _PaymentOptionTile(
                    selected: _payment == 'Simulated_Paid' && _onlineMethod == 'safepay',
                    title: 'Safepay Checkout',
                    subtitle: 'EasyPaisa, JazzCash & local cards',
                    badge: _BrandBadge(text: 'SP', bg: const Color(0xFF0B2E59), fg: Colors.white),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        _MiniTag(text: 'EP', color: const Color(0xFF00A859)),
                        const SizedBox(width: 4),
                        _MiniTag(text: 'JC', color: const Color(0xFFD91F26)),
                      ],
                    ),
                    onTap: () => setState(() {
                      _payment = 'Simulated_Paid';
                      _onlineMethod = 'safepay';
                    }),
                  ),
                  const SizedBox(height: 8),
                  _PaymentOptionTile(
                    selected: _payment == 'Simulated_Paid' && _onlineMethod == 'card',
                    title: 'Credit / Debit Card',
                    subtitle: 'Visa & Mastercard · masked last 4 only',
                    badge: const _BrandBadge(text: 'CARD', bg: AppTheme.saffron, fg: Colors.white),
                    trailing: const _VisaMastercardBadges(),
                    onTap: () => setState(() {
                      _payment = 'Simulated_Paid';
                      _onlineMethod = 'card';
                    }),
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

class _PaymentOptionTile extends StatelessWidget {
  const _PaymentOptionTile({
    required this.selected,
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.onTap,
    this.trailing,
  });

  final bool selected;
  final String title;
  final String subtitle;
  final Widget badge;
  final Widget? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? (isDark ? AppTheme.saffron.withValues(alpha: 0.22) : AppTheme.sandSoft.withValues(alpha: 0.65))
              : (isDark ? AppTheme.darkContainer : AppTheme.cream.withValues(alpha: 0.6)),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? AppTheme.saffron : (isDark ? AppTheme.darkBorder : AppTheme.sandBorder),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: <Widget>[
            badge,
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(title, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: isDark ? AppTheme.darkText : AppTheme.espresso)),
                  Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: isDark ? AppTheme.darkMuted : AppTheme.muted)),
                ],
              ),
            ),
            if (trailing != null) ...<Widget>[const SizedBox(width: 6), trailing!],
            const SizedBox(width: 6),
            Icon(
              selected ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
              size: 20,
              color: selected ? AppTheme.saffron : (isDark ? AppTheme.darkMuted : AppTheme.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _BrandBadge extends StatelessWidget {
  const _BrandBadge({required this.text, required this.bg, required this.fg});

  final String text;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 34,
      width: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(9)),
      child: Text(
        text,
        style: TextStyle(color: fg, fontSize: text.length > 2 ? 9.5 : 13, fontWeight: FontWeight.w900, letterSpacing: 0.4),
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(5)),
      child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.w900)),
    );
  }
}

class _VisaMastercardBadges extends StatelessWidget {
  const _VisaMastercardBadges();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          decoration: BoxDecoration(color: const Color(0xFF1A1F71), borderRadius: BorderRadius.circular(4)),
          child: const Text('VISA', style: TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic)),
        ),
        const SizedBox(width: 4),
        SizedBox(
          width: 24,
          height: 15,
          child: Stack(
            children: const <Widget>[
              Positioned(
                left: 0,
                child: CircleAvatar(radius: 7.5, backgroundColor: Color(0xFFEB001B)),
              ),
              Positioned(
                right: 0,
                child: CircleAvatar(radius: 7.5, backgroundColor: Color(0xFFF79E1B)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
