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

/// Customer order reviews, per-dish ratings, and AI chat feedback service.
class FeedbackService {
  FeedbackService(this._client);

  final DioClient _client;

  Future<Map<String, dynamic>> submitOrderFeedback({
    required String orderNumber,
    required int rating,
    required List<Map<String, dynamic>> foodRatings,
    String? comment,
  }) async {
    final res = await _client.dio.post<Map<String, dynamic>>(
      '/orders/${Uri.encodeComponent(orderNumber)}/feedback',
      data: <String, dynamic>{
        'rating': rating,
        'food_ratings': foodRatings,
        if (comment != null && comment.trim().isNotEmpty) 'comment': comment.trim(),
      },
    );
    return res.data ?? <String, dynamic>{};
  }

  Future<Map<String, int>> fetchMyOrderRatings() async {
    final res = await _client.dio.get<List<dynamic>>('/feedback/my');
    final list = res.data ?? const <dynamic>[];
    final map = <String, int>{};
    for (final entry in list) {
      if (entry is Map<String, dynamic>) {
        final orderNo = entry['order_number']?.toString();
        final rating = (entry['rating'] as num?)?.toInt();
        if (orderNo != null && rating != null) map[orderNo] = rating;
      }
    }
    return map;
  }

  Future<void> submitAiFeedback({
    required String sessionId,
    required bool helpful,
    String? messageSnippet,
    String? comment,
  }) async {
    await _client.dio.post<Map<String, dynamic>>(
      '/agent/feedback',
      data: <String, dynamic>{
        'session_id': sessionId,
        'helpful': helpful,
        if (messageSnippet != null && messageSnippet.trim().isNotEmpty)
          'message_snippet': messageSnippet.trim().length > 240
              ? messageSnippet.trim().substring(0, 240)
              : messageSnippet.trim(),
        if (comment != null && comment.trim().isNotEmpty) 'comment': comment.trim(),
      },
    );
  }
}
