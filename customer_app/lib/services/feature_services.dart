import '../core/network/dio_client.dart';
import '../models/cart_item.dart';
import '../models/voucher_qr.dart';

/// Voucher, QR resolution, and order cancellation request services.
class VoucherService {
  VoucherService(this._client);
  final DioClient _client;

  Future<List<VoucherModel>> fetchAvailable() async {
    final res = await _client.dio.get<List<dynamic>>('/vouchers/available');
    return (res.data ?? const <dynamic>[])
        .map((e) => VoucherModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<VoucherValidationResult> validate({
    required String code,
    required List<CartItem> items,
    required String orderType,
  }) async {
    final res = await _client.dio.post<Map<String, dynamic>>(
      '/vouchers/validate',
      data: <String, dynamic>{
        'code': code.trim().toUpperCase(),
        'order_type': orderType,
        'items': items
            .map((e) => <String, dynamic>{
                  'menu_item_id': e.menuItem.id,
                  'quantity': e.quantity,
                })
            .toList(),
      },
    );
    return VoucherValidationResult.fromJson(res.data!);
  }
}

class QrService {
  QrService(this._client);
  final DioClient _client;

  Future<QrResolveResult> resolve(String qrPayload) async {
    final res = await _client.dio.post<Map<String, dynamic>>(
      '/qr/resolve',
      data: <String, dynamic>{'qr_payload': qrPayload.trim()},
    );
    return QrResolveResult.fromJson(res.data!);
  }
}

class CancellationService {
  CancellationService(this._client);
  final DioClient _client;

  Future<Map<String, dynamic>> submitRequest({
    required String orderNumber,
    required String reason,
    String? customReason,
  }) async {
    final res = await _client.dio.post<Map<String, dynamic>>(
      '/orders/${Uri.encodeComponent(orderNumber)}/cancellation-request',
      data: <String, dynamic>{
        'reason': reason,
        if (customReason != null && customReason.trim().isNotEmpty)
          'custom_reason': customReason.trim(),
      },
    );
    return res.data ?? <String, dynamic>{};
  }
}
