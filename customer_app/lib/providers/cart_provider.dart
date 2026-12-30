import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/cart_item.dart';
import '../models/menu_item.dart';
import '../models/voucher_qr.dart';

/// Locally persisted cart state provider with notes, order type, QR table binding,
/// and backend-verified voucher breakdown.
class CartProvider extends ChangeNotifier {
  static const String _cartKey = 'orderyar_cart_items_v1';
  static const String _budgetKey = 'orderyar_cart_budget_v1';

  final List<CartItem> _items = <CartItem>[];
  double? _budget;
  double? _backendSubtotal;
  bool _backendVerified = false;

  String _orderType = 'takeaway'; // 'dine_in' | 'takeaway' | 'delivery'
  String? _tableNumber;
  String? _qrToken;
  String _orderNotes = '';
  VoucherValidationResult? _appliedVoucher;

  List<CartItem> get items => List<CartItem>.unmodifiable(_items);
  double? get budget => _budget;
  double? get backendSubtotal => _backendSubtotal;
  bool get backendVerified => _backendVerified;
  String get orderType => _orderType;
  String? get tableNumber => _tableNumber;
  String? get qrToken => _qrToken;
  String get orderNotes => _orderNotes;
  VoucherValidationResult? get appliedVoucher => _appliedVoucher;

  int get itemCount => _items.fold<int>(0, (sum, item) => sum + item.quantity);

  double get subtotal => _appliedVoucher != null
      ? _appliedVoucher!.subtotal
      : (_backendVerified && _backendSubtotal != null
          ? _backendSubtotal!
          : _items.fold<double>(0, (sum, item) => sum + item.lineTotal));

  double get deliveryFee => _appliedVoucher != null
      ? _appliedVoucher!.deliveryFee
      : (_orderType == 'delivery' ? 150.0 : 0.0);

  double get discountAmount => _appliedVoucher?.discountAmount ?? 0.0;

  double get total {
    if (_appliedVoucher != null) return _appliedVoucher!.total;
    final raw = subtotal + deliveryFee - discountAmount;
    return raw < 0 ? 0.0 : raw;
  }

  bool? get isWithinBudget => _budget == null ? null : total <= _budget!;
  double? get budgetDifference => _budget == null ? null : _budget! - total;

  Future<void> restoreCart() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cartKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List<dynamic>;
        _items
          ..clear()
          ..addAll(decoded.map((e) => CartItem.fromJson(e as Map<String, dynamic>)));
      }
      final savedBudget = prefs.getDouble(_budgetKey);
      _budget = (savedBudget != null && savedBudget > 0) ? savedBudget : null;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _cartKey,
        jsonEncode(_items.map((e) => e.toJson()).toList()),
      );
      if (_budget != null && _budget! > 0) {
        await prefs.setDouble(_budgetKey, _budget!);
      } else {
        await prefs.remove(_budgetKey);
      }
    } catch (_) {}
  }

  void setBudget(double? value) {
    _budget = value;
    _persist();
    notifyListeners();
  }

  void setOrderType(String nextType) {
    if (nextType != 'dine_in' && nextType != 'takeaway' && nextType != 'delivery') return;
    _orderType = nextType;
    if (nextType != 'dine_in') {
      _tableNumber = null;
      _qrToken = null;
    }
    _appliedVoucher = null; // Re-validate voucher on order type change
    notifyListeners();
  }

  void setTableFromQr({required String qrToken, String? tableNumber}) {
    _qrToken = qrToken;
    if (tableNumber != null && tableNumber.trim().isNotEmpty) {
      _tableNumber = tableNumber.trim();
      _orderType = 'dine_in';
    }
    notifyListeners();
  }

  void clearTableQr() {
    _qrToken = null;
    _tableNumber = null;
    notifyListeners();
  }

  void setOrderNotes(String value) {
    _orderNotes = value.length > 400 ? value.substring(0, 400) : value;
    notifyListeners();
  }

  void applyVoucherResult(VoucherValidationResult result) {
    _appliedVoucher = result;
    notifyListeners();
  }

  void removeVoucher() {
    _appliedVoucher = null;
    notifyListeners();
  }

  int quantityOf(String menuItemId) {
    final idx = _items.indexWhere((e) => e.menuItem.id == menuItemId);
    return idx >= 0 ? _items[idx].quantity : 0;
  }

  /// Adds an item capped to its live stock quantity. Returns false if unavailable.
  bool addItem(
    MenuItem menuItem, {
    int quantity = 1,
    String? notes,
    List<Map<String, dynamic>> selectedAddons = const <Map<String, dynamic>>[],
  }) {
    if (!menuItem.canOrder || quantity <= 0) return false;
    final cleanNote = (notes != null && notes.trim().isNotEmpty)
        ? notes.trim().substring(0, notes.trim().length.clamp(0, 200))
        : null;
    final cleanAddons = selectedAddons
        .map((a) => Map<String, dynamic>.from(a))
        .toList();
    final idx = _items.indexWhere((e) => e.menuItem.id == menuItem.id);
    final maxStock = menuItem.stockQuantity ?? 99;
    if (idx >= 0) {
      final nextQty = (_items[idx].quantity + quantity).clamp(1, maxStock);
      _items[idx] = _items[idx].copyWith(
        menuItem: menuItem,
        quantity: nextQty,
        notes: cleanNote ?? _items[idx].notes,
        selectedAddons: cleanAddons.isNotEmpty ? cleanAddons : _items[idx].selectedAddons,
      );
    } else {
      _items.add(
        CartItem(
          menuItem: menuItem,
          quantity: quantity.clamp(1, maxStock),
          notes: cleanNote,
          selectedAddons: cleanAddons,
        ),
      );
    }
    _backendVerified = false;
    _appliedVoucher = null;
    _persist();
    notifyListeners();
    return true;
  }

  void updateItemNotes(String menuItemId, String? notes) {
    final idx = _items.indexWhere((e) => e.menuItem.id == menuItemId);
    if (idx < 0) return;
    final clean = (notes != null && notes.trim().isNotEmpty)
        ? notes.trim().substring(0, notes.trim().length.clamp(0, 200))
        : null;
    _items[idx] = _items[idx].copyWith(notes: clean, clearNotes: clean == null);
    _persist();
    notifyListeners();
  }

  void updateQuantity(String menuItemId, int quantity) {
    final idx = _items.indexWhere((e) => e.menuItem.id == menuItemId);
    if (idx < 0) return;
    if (quantity <= 0) {
      _items.removeAt(idx);
    } else {
      final maxStock = _items[idx].menuItem.stockQuantity ?? 99;
      _items[idx] = _items[idx].copyWith(quantity: quantity.clamp(1, maxStock));
    }
    _backendVerified = false;
    _appliedVoucher = null;
    _persist();
    notifyListeners();
  }

  void syncStockResults(List<Map<String, dynamic>> stockResults) {
    final byId = <String, Map<String, dynamic>>{
      for (final row in stockResults) row['menu_item_id'].toString(): row,
    };
    double verifiedSum = 0;
    for (var i = 0; i < _items.length; i++) {
      final current = _items[i];
      final live = byId[current.menuItem.id];
      if (live == null) continue;
      final livePrice = (live['unit_price'] as num).toDouble();
      final refreshed = MenuItem(
        id: current.menuItem.id,
        name: live['name']?.toString() ?? current.menuItem.name,
        slug: current.menuItem.slug,
        description: current.menuItem.description,
        categoryId: current.menuItem.categoryId,
        categoryName: current.menuItem.categoryName,
        price: livePrice,
        currency: current.menuItem.currency,
        isAvailable: live['is_menu_available'] as bool? ?? false,
        imageUrl: current.menuItem.imageUrl,
        stockQuantity: (live['available_stock'] as num?)?.toInt() ?? 0,
        lowStockThreshold: current.menuItem.lowStockThreshold,
        arEnabled: current.menuItem.arEnabled,
        model3dUrl: current.menuItem.model3dUrl,
        salePercent: current.menuItem.salePercent,
        effectivePrice: current.menuItem.effectivePrice,
        hasSpiceLevel: current.menuItem.hasSpiceLevel,
        addonGroups: current.menuItem.addonGroups,
        tags: current.menuItem.tags,
        prepTimeMinutes: current.menuItem.prepTimeMinutes,
      );
      _items[i] = current.copyWith(menuItem: refreshed);
      verifiedSum += _items[i].lineTotal;
    }
    _backendSubtotal = double.parse(verifiedSum.toStringAsFixed(2));
    _backendVerified = true;
    _persist();
    notifyListeners();
  }

  void removeItem(String menuItemId) {
    _items.removeWhere((e) => e.menuItem.id == menuItemId);
    _backendVerified = false;
    _appliedVoucher = null;
    _persist();
    notifyListeners();
  }

  void clear() {
    _items.clear();
    _backendSubtotal = null;
    _backendVerified = false;
    _appliedVoucher = null;
    _orderNotes = '';
    _persist();
    notifyListeners();
  }
}
