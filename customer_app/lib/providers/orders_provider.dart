import 'package:flutter/foundation.dart';

import '../core/network/dio_client.dart';
import '../models/order.dart';
import '../services/order_service.dart';

/// Shared live orders state so confirming an order (Cart or AI Draft) immediately
/// refreshes the Order Tracking screen.
class OrdersProvider extends ChangeNotifier {
  OrdersProvider(this._orderService);

  final OrderService _orderService;

  List<OrderModel> _orders = <OrderModel>[];
  bool _loading = false;
  String? _error;

  List<OrderModel> get orders => List<OrderModel>.unmodifiable(_orders);
  bool get loading => _loading;
  String? get error => _error;
  bool get hasActiveOrder => _orders.any((o) => o.status != 'Completed');

  Future<void> loadOrders({bool silent = false}) async {
    if (!silent) {
      _loading = true;
      _error = null;
      notifyListeners();
    }
    try {
      _orders = await _orderService.fetchMyOrders();
      _error = null;
    } catch (err) {
      if (!silent) _error = DioClient.extractErrorMessage(err);
    } finally {
      if (!silent) _loading = false;
      notifyListeners();
    }
  }

  void recordConfirmedOrder(OrderModel order) {
    _orders.removeWhere((o) => o.id == order.id);
    _orders.insert(0, order);
    notifyListeners();
  }

  void clear() {
    _orders = <OrderModel>[];
    _error = null;
    _loading = false;
    notifyListeners();
  }
}
