import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/network/dio_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../providers/auth_provider.dart';
import '../../providers/cart_provider.dart';
import '../../providers/locale_provider.dart';
import '../../services/feature_services.dart';
import '../../services/order_service.dart';
import '../../widgets/common/dish_image.dart';
import '../../widgets/common/order_pathway_stepper.dart';
import '../../widgets/common/state_views.dart';

/// Cart screen with live stock sync, item-level notes, order type, voucher apply/remove, and budget check.
class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  final _budgetCtrl = TextEditingController();
  final _voucherCtrl = TextEditingController();
  bool _checking = false;
  bool _applyingVoucher = false;
  String? _voucherError;

  @override
  void initState() {
    super.initState();
    final cart = context.read<CartProvider>();
    if (cart.budget != null) _budgetCtrl.text = cart.budget!.toStringAsFixed(0);
    if (cart.appliedVoucher != null) _voucherCtrl.text = cart.appliedVoucher!.code;
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncStock(silent: true));
  }

  @override
  void dispose() {
    _budgetCtrl.dispose();
    _voucherCtrl.dispose();
    super.dispose();
  }

  Future<void> _syncStock({bool silent = false}) async {
    final cart = context.read<CartProvider>();
    if (cart.items.isEmpty) return;
    setState(() => _checking = true);
    try {
      final results = await context.read<OrderService>().checkBatchStock(cart.items);
      cart.syncStockResults(results);
      if (!silent && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Prices & dish availability updated!')),
        );
      }
    } catch (err) {
      if (!silent && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(DioClient.extractErrorMessage(err))),
        );
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _applyVoucher() async {
    final code = _voucherCtrl.text.trim().toUpperCase();
    if (code.isEmpty) return;
    final auth = context.read<AuthProvider>();
    if (!auth.isAuthenticated) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please sign in first to apply a voucher.')),
      );
      return;
    }
    final cart = context.read<CartProvider>();
    setState(() {
      _applyingVoucher = true;
      _voucherError = null;
    });
    try {
      final res = await context.read<VoucherService>().validate(
            code: code,
            items: cart.items,
            orderType: cart.orderType,
          );
      cart.applyVoucherResult(res);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.message)));
      }
    } catch (err) {
      if (mounted) setState(() => _voucherError = DioClient.extractErrorMessage(err));
    } finally {
      if (mounted) setState(() => _applyingVoucher = false);
    }
  }

  Future<void> _editItemNote(String itemId, String name, String? currentNote) async {
    final ctrl = TextEditingController(text: currentNote ?? '');
    final s = context.read<LocaleProvider>().strings;
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        content: TextField(
          controller: ctrl,
          maxLength: 200,
          maxLines: 3,
          decoration: InputDecoration(hintText: s.itemNoteHint),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: Text(s.save)),
        ],
      ),
    );
    if (saved != null && mounted) {
      context.read<CartProvider>().updateItemNotes(itemId, saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final s = context.watch<LocaleProvider>().strings;
    final hasStockIssue = cart.items.any(
      (i) => !i.menuItem.isAvailable || (i.menuItem.stockQuantity ?? 0) < i.quantity,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(s.cart),
        actions: <Widget>[
          if (cart.items.isNotEmpty)
            IconButton(
              tooltip: 'Refresh live stock',
              onPressed: _checking ? null : () => _syncStock(silent: false),
              icon: _checking
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.saffron),
                    )
                  : const Icon(Icons.refresh_rounded),
            ),
        ],
      ),
      body: cart.items.isEmpty
          ? EmptyStateView(
              icon: Icons.shopping_cart_outlined,
              title: s.emptyCart,
              subtitle: 'Explore our charcoal BBQ, karahis, and biryanis to start your order.',
              action: ElevatedButton(
                onPressed: () => context.go('/menu'),
                child: Text(s.navMenu),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: <Widget>[
                const OrderPathwayStepper(currentStep: 0),
                const SizedBox(height: 12),
                // Order Type Selector
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            Text(s.orderType, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                            if (cart.tableNumber != null)
                              Text(
                                'Table ${cart.tableNumber}',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppTheme.herb),
                              ),
                          ],
                        ),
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
                              if (sel.isNotEmpty) cart.setOrderType(sel.first);
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                ...cart.items.map((entry) {
                  final issue = !entry.menuItem.isAvailable
                      ? s.unavailable
                      : (entry.menuItem.stockQuantity ?? 0) < entry.quantity
                          ? 'Only ${entry.menuItem.stockQuantity ?? 0} left'
                          : null;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                DishImage(
                                  url: entry.menuItem.imageUrl,
                                  height: 64,
                                  width: 64,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        entry.menuItem.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                      ),
                                      Text(
                                        AppFormatters.formatPkr(entry.unitPrice),
                                        style: const TextStyle(color: AppTheme.muted, fontSize: 12),
                                      ),
                                      if (entry.selectedAddons.isNotEmpty)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 3),
                                          child: Wrap(
                                            spacing: 4,
                                            runSpacing: 3,
                                            children: entry.selectedAddons
                                                .map(
                                                  (a) => Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: AppTheme.sandSoft,
                                                      borderRadius: BorderRadius.circular(6),
                                                    ),
                                                    child: Text(
                                                      '+${a['option_name']}${(a['extra_price'] as num? ?? 0) > 0 ? ' (Rs. ${(a['extra_price'] as num).toStringAsFixed(0)})' : ''}',
                                                      style: const TextStyle(
                                                        fontSize: 10.5,
                                                        fontWeight: FontWeight.w600,
                                                        color: AppTheme.espresso,
                                                      ),
                                                    ),
                                                  ),
                                                )
                                                .toList(),
                                          ),
                                        ),
                                      if (issue != null)
                                        Text(
                                          issue,
                                          style: TextStyle(color: Colors.red.shade700, fontSize: 11, fontWeight: FontWeight.w700),
                                        ),
                                    ],
                                  ),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => cart.updateQuantity(entry.menuItem.id, entry.quantity - 1),
                                      icon: const Icon(Icons.remove_circle_outline, size: 20),
                                    ),
                                    Text('${entry.quantity}', style: const TextStyle(fontWeight: FontWeight.w800)),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => cart.updateQuantity(entry.menuItem.id, entry.quantity + 1),
                                      icon: const Icon(Icons.add_circle_outline, size: 20),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            InkWell(
                              onTap: () => _editItemNote(entry.menuItem.id, entry.menuItem.name, entry.notes),
                              child: Row(
                                children: <Widget>[
                                  const Icon(Icons.edit_note_rounded, size: 16, color: AppTheme.saffron),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      entry.notes != null && entry.notes!.isNotEmpty
                                          ? entry.notes!
                                          : s.itemNoteLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: entry.notes != null && entry.notes!.isNotEmpty
                                            ? AppTheme.saffronDark
                                            : AppTheme.muted,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 6),
                // Voucher Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(s.voucherCode, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                        const SizedBox(height: 8),
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: TextField(
                                controller: _voucherCtrl,
                                textCapitalization: TextCapitalization.characters,
                                decoration: InputDecoration(
                                  hintText: s.enterVoucher,
                                  prefixIcon: const Icon(Icons.local_offer_outlined, size: 18),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (cart.appliedVoucher != null)
                              OutlinedButton(
                                onPressed: () {
                                  cart.removeVoucher();
                                  _voucherCtrl.clear();
                                  setState(() => _voucherError = null);
                                },
                                child: Text(s.remove),
                              )
                            else
                              ElevatedButton(
                                onPressed: _applyingVoucher ? null : _applyVoucher,
                                child: Text(s.apply),
                              ),
                          ],
                        ),
                        if (_voucherError != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(_voucherError!, style: TextStyle(color: Colors.red.shade700, fontSize: 11.5)),
                          ),
                        if (cart.appliedVoucher != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              cart.appliedVoucher!.message,
                              style: const TextStyle(color: AppTheme.herb, fontSize: 11.5, fontWeight: FontWeight.w700),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                // Summary Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: <Widget>[
                        _billRow(s.subtotal, AppFormatters.formatPkr(cart.subtotal)),
                        if (cart.deliveryFee > 0)
                          _billRow(s.deliveryFee, AppFormatters.formatPkr(cart.deliveryFee)),
                        if (cart.discountAmount > 0)
                          _billRow(
                            '${s.discount}${cart.appliedVoucher != null ? ' (${cart.appliedVoucher!.code})' : ''}',
                            '-${AppFormatters.formatPkr(cart.discountAmount)}',
                            color: AppTheme.herb,
                          ),
                        const Divider(height: 20),
                        _billRow(s.total, AppFormatters.formatPkr(cart.total), bold: true),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: hasStockIssue ? null : () => context.push('/checkout'),
                            child: Text('${s.checkout} · ${AppFormatters.formatPkr(cart.total)}'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _billRow(String label, String value, {bool bold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Text(label, style: TextStyle(color: bold ? AppTheme.espresso : AppTheme.muted, fontWeight: bold ? FontWeight.w800 : FontWeight.w500)),
          Text(value, style: TextStyle(fontWeight: FontWeight.w800, fontSize: bold ? 17 : 13.5, color: color ?? (bold ? AppTheme.saffron : AppTheme.espresso))),
        ],
      ),
    );
  }
}
