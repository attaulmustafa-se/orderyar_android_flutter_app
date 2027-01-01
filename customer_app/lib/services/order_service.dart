import '../core/network/dio_client.dart';
import '../models/cart_item.dart';
import '../models/order.dart';

/// Orders & live inventory verification service connected to FastAPI.
class OrderService {
  OrderService(this._client);

  final DioClient _client;

  Future<Map<String, dynamic>> checkSingleStock(String menuItemId, {int quantity = 1}) async {
    final response = await _client.dio.get<Map<String, dynamic>>(
      '/inventory/check/$menuItemId',
      queryParameters: <String, dynamic>{'quantity': quantity},
    );
    return response.data ?? <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> checkBatchStock(List<CartItem> items) async {
    final response = await _client.dio.post<List<dynamic>>(
      '/inventory/check',
      data: <String, dynamic>{
        'items': items
            .map(
              (item) => <String, dynamic>{
                'menu_item_id': item.menuItem.id,
                'quantity': item.quantity,
              },
            )
            .toList(),
      },
    );
    return (response.data ?? const <dynamic>[]).cast<Map<String, dynamic>>();
  }

  /// Never sends client-computed prices; FastAPI calculates all totals & discounts from MongoDB.
  Future<OrderModel> createOrder({
    required List<CartItem> items,
    String paymentStatus = 'Cash_On_Pickup',
    String orderType = 'takeaway',
    String? tableNumber,
    String? qrToken,
    String? voucherCode,
    String? notes,
    Map<String, dynamic>? deliveryLocation,
  }) async {
    final response = await _client.dio.post<Map<String, dynamic>>(
      '/orders',
      data: <String, dynamic>{
        'items': items
            .map(
              (item) => <String, dynamic>{
                'menu_item_id': item.menuItem.id,
                'quantity': item.quantity,
                if (item.notes != null && item.notes!.trim().isNotEmpty) 'notes': item.notes!.trim(),
                if (item.selectedAddons.isNotEmpty)
                  'selected_addons': item.selectedAddons
                      .map(
                        (a) => <String, String>{
                          'group_name': a['group_name'].toString(),
                          'option_name': a['option_name'].toString(),
                        },
                      )
                      .toList(),
              },
            )
            .toList(),
        'payment_status': paymentStatus,
        'source': qrToken != null ? 'qr' : 'cart',
        'order_type': orderType,
        if (tableNumber != null && tableNumber.trim().isNotEmpty) 'table_number': tableNumber.trim(),
        if (qrToken != null && qrToken.trim().isNotEmpty) 'qr_token': qrToken.trim(),
        if (voucherCode != null && voucherCode.trim().isNotEmpty) 'voucher_code': voucherCode.trim(),
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
        if (deliveryLocation != null && deliveryLocation.isNotEmpty) 'delivery_location': deliveryLocation,
      },
    );
    return OrderModel.fromJson(response.data!);
  }

  Future<List<OrderModel>> fetchMyOrders({int limit = 50}) async {
    final response = await _client.dio.get<List<dynamic>>(
      '/orders/my',
      queryParameters: <String, dynamic>{'limit': limit},
    );
    return (response.data ?? const <dynamic>[])
        .map((e) => OrderModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<OrderModel> fetchOrderByRef(String orderRef) async {
    final response = await _client.dio.get<Map<String, dynamic>>(
      '/orders/${Uri.encodeComponent(orderRef)}',
    );
    return OrderModel.fromJson(response.data!);
  }
}
