/// Order item snapshot, status history, and order models mirroring FastAPI `OrderResponse`.
class OrderItemSnapshot {
  const OrderItemSnapshot({
    required this.menuItemId,
    required this.name,
    required this.unitPrice,
    required this.quantity,
    required this.lineTotal,
    this.notes,
    this.selectedAddons = const <Map<String, dynamic>>[],
  });

  final String menuItemId;
  final String name;
  final double unitPrice;
  final int quantity;
  final double lineTotal;
  final String? notes;
  final List<Map<String, dynamic>> selectedAddons;

  factory OrderItemSnapshot.fromJson(Map<String, dynamic> json) {
    final rawAddons = json['selected_addons'] as List<dynamic>? ?? const <dynamic>[];
    return OrderItemSnapshot(
      menuItemId: json['menu_item_id'] as String,
      name: json['name'] as String,
      unitPrice: (json['unit_price'] as num).toDouble(),
      quantity: (json['quantity'] as num).toInt(),
      lineTotal: (json['line_total'] as num).toDouble(),
      notes: json['notes'] as String?,
      selectedAddons: rawAddons
          .whereType<Map<String, dynamic>>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(),
    );
  }
}

class OrderStatusHistoryEntry {
  const OrderStatusHistoryEntry({
    required this.status,
    required this.changedAt,
    this.note,
  });

  final String status;
  final DateTime changedAt;
  final String? note;

  factory OrderStatusHistoryEntry.fromJson(Map<String, dynamic> json) {
    return OrderStatusHistoryEntry(
      status: json['status'] as String,
      changedAt: DateTime.parse(json['changed_at'] as String),
      note: json['note'] as String?,
    );
  }
}

class OrderModel {
  const OrderModel({
    required this.id,
    required this.orderNumber,
    required this.status,
    required this.paymentStatus,
    required this.source,
    required this.subtotal,
    required this.taxAmount,
    required this.total,
    required this.currency,
    required this.items,
    required this.createdAt,
    this.deliveryFee = 0,
    this.discountAmount = 0,
    this.voucherCode,
    this.orderType = 'takeaway',
    this.tableNumber,
    this.cancellationStatus = 'No Request',
    this.notes,
    this.estimatedMinutes,
    this.deliveryAreaLabel,
    this.deliveryAddressText,
    this.statusHistory = const <OrderStatusHistoryEntry>[],
  });

  final String id;
  final String orderNumber;
  final String status;
  final String paymentStatus;
  final String source;
  final String orderType;
  final String? tableNumber;
  final String cancellationStatus;
  final double subtotal;
  final double deliveryFee;
  final double taxAmount;
  final double discountAmount;
  final String? voucherCode;
  final double total;
  final String currency;
  final List<OrderItemSnapshot> items;
  final DateTime createdAt;
  final String? notes;
  final int? estimatedMinutes;
  final String? deliveryAreaLabel;
  final String? deliveryAddressText;
  final List<OrderStatusHistoryEntry> statusHistory;

  bool get canRequestCancellation =>
      status != 'Completed' &&
      status != 'Cancelled' &&
      cancellationStatus != 'Pending Approval';

  factory OrderModel.fromJson(Map<String, dynamic> json) {
    return OrderModel(
      id: json['id'] as String,
      orderNumber: json['order_number'] as String,
      status: json['status'] as String,
      paymentStatus: json['payment_status'] as String? ?? 'Cash_On_Pickup',
      source: json['source'] as String? ?? 'cart',
      orderType: json['order_type'] as String? ?? 'takeaway',
      tableNumber: json['table_number'] as String?,
      cancellationStatus: json['cancellation_status'] as String? ?? 'No Request',
      subtotal: (json['subtotal'] as num).toDouble(),
      deliveryFee: (json['delivery_fee'] as num?)?.toDouble() ?? 0,
      taxAmount: (json['tax_amount'] as num?)?.toDouble() ?? 0,
      discountAmount: (json['discount_amount'] as num?)?.toDouble() ?? 0,
      voucherCode: json['voucher_code'] as String?,
      total: (json['total'] as num).toDouble(),
      currency: json['currency'] as String? ?? 'PKR',
      items: (json['items'] as List<dynamic>? ?? const <dynamic>[])
          .map((e) => OrderItemSnapshot.fromJson(e as Map<String, dynamic>))
          .toList(),
      createdAt: DateTime.parse(json['created_at'] as String),
      notes: json['notes'] as String?,
      estimatedMinutes: (json['estimated_minutes'] as num?)?.toInt(),
      deliveryAreaLabel: (json['delivery_location'] as Map<String, dynamic>?)?['area_label'] as String?,
      deliveryAddressText: (json['delivery_location'] as Map<String, dynamic>?)?['address_text'] as String?,
      statusHistory: (json['status_history'] as List<dynamic>? ?? const <dynamic>[])
          .map((e) => OrderStatusHistoryEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
