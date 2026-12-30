import '../core/network/dio_client.dart';
import '../models/agent_message.dart';
import '../models/order.dart';
import '../models/order_draft.dart';

/// AI Ordering Agent service calling ONLY the FastAPI backend.
/// No Gemini API keys or agent logic ever live inside Flutter.
class AgentService {
  AgentService(this._client);

  final DioClient _client;

  Future<Map<String, dynamic>> sendMessage({
    required String message,
    String? sessionId,
    String? language,
    String? orderType,
    String? tableNumber,
  }) async {
    final response = await _client.dio.post<Map<String, dynamic>>(
      '/agent/chat',
      data: <String, dynamic>{
        'message': message,
        if (sessionId != null && sessionId.isNotEmpty) 'session_id': sessionId,
        if (language != null && language.isNotEmpty) 'language': language,
        if (orderType != null && orderType.isNotEmpty) 'order_type': orderType,
        if (tableNumber != null && tableNumber.isNotEmpty) 'table_number': tableNumber,
      },
    );
    return response.data ?? <String, dynamic>{};
  }

  Future<({List<AgentMessage> messages, OrderDraft? draft})> fetchSession(
    String sessionId,
  ) async {
    final response = await _client.dio.get<Map<String, dynamic>>(
      '/agent/sessions/${Uri.encodeComponent(sessionId)}',
    );
    final data = response.data ?? <String, dynamic>{};
    final msgs = (data['messages'] as List<dynamic>? ?? const <dynamic>[])
        .map((e) => AgentMessage.fromJson(e as Map<String, dynamic>))
        .toList();
    final rawDraft = data['active_draft'] as Map<String, dynamic>?;
    final draft = rawDraft != null ? OrderDraft.fromJson(rawDraft) : null;
    return (messages: msgs, draft: draft);
  }

  Future<OrderModel> confirmDraft({
    required String sessionId,
    required String draftId,
    String paymentStatus = 'Cash_On_Pickup',
    String? orderType,
    String? tableNumber,
    String? qrToken,
    String? voucherCode,
    String? notes,
  }) async {
    final response = await _client.dio.post<Map<String, dynamic>>(
      '/agent/confirm-draft',
      data: <String, dynamic>{
        'session_id': sessionId,
        'draft_id': draftId,
        'payment_status': paymentStatus,
        if (orderType != null && orderType.isNotEmpty) 'order_type': orderType,
        if (tableNumber != null && tableNumber.isNotEmpty) 'table_number': tableNumber,
        if (qrToken != null && qrToken.isNotEmpty) 'qr_token': qrToken,
        if (voucherCode != null && voucherCode.trim().isNotEmpty) 'voucher_code': voucherCode.trim(),
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
    );
    return OrderModel.fromJson(
      response.data!['order'] as Map<String, dynamic>,
    );
  }

  Future<void> discardDraft(String sessionId) async {
    await _client.dio.delete<void>(
      '/agent/sessions/${Uri.encodeComponent(sessionId)}/draft',
    );
  }
}
