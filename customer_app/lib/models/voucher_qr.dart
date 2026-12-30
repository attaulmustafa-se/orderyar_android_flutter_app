/// Voucher & QR resolution models mirroring FastAPI schemas.
class VoucherModel {
  const VoucherModel({
    required this.id,
    required this.code,
    required this.description,
    required this.discountType,
    required this.discountValue,
    required this.minOrderAmount,
    this.maxDiscount,
    this.expiryDate,
  });

  final String id;
  final String code;
  final String description;
  final String discountType; // percentage | fixed_pkr | free_delivery
  final double discountValue;
  final double minOrderAmount;
  final double? maxDiscount;
  final DateTime? expiryDate;

  String get badgeLabel {
    if (discountType == 'percentage') return '${discountValue.toInt()}% OFF';
    if (discountType == 'fixed_pkr') return 'Rs. ${discountValue.toInt()} OFF';
    return 'FREE DELIVERY';
  }

  factory VoucherModel.fromJson(Map<String, dynamic> json) {
    return VoucherModel(
      id: json['id'] as String,
      code: json['code'] as String,
      description: json['description'] as String? ?? '',
      discountType: json['discount_type'] as String,
      discountValue: (json['discount_value'] as num?)?.toDouble() ?? 0,
      minOrderAmount: (json['min_order_amount'] as num?)?.toDouble() ?? 0,
      maxDiscount: (json['max_discount'] as num?)?.toDouble(),
      expiryDate: json['expiry_date'] != null
          ? DateTime.tryParse(json['expiry_date'] as String)
          : null,
    );
  }
}

class VoucherValidationResult {
  const VoucherValidationResult({
    required this.code,
    required this.subtotal,
    required this.deliveryFee,
    required this.taxAmount,
    required this.discountAmount,
    required this.total,
    required this.message,
  });

  final String code;
  final double subtotal;
  final double deliveryFee;
  final double taxAmount;
  final double discountAmount;
  final double total;
  final String message;

  factory VoucherValidationResult.fromJson(Map<String, dynamic> json) {
    return VoucherValidationResult(
      code: json['code'] as String,
      subtotal: (json['subtotal'] as num).toDouble(),
      deliveryFee: (json['delivery_fee'] as num?)?.toDouble() ?? 0,
      taxAmount: (json['tax_amount'] as num?)?.toDouble() ?? 0,
      discountAmount: (json['discount_amount'] as num?)?.toDouble() ?? 0,
      total: (json['total'] as num).toDouble(),
      message: json['message'] as String? ?? '',
    );
  }
}

class QrResolveResult {
  const QrResolveResult({
    required this.token,
    required this.qrType,
    required this.restaurantName,
    required this.label,
    required this.suggestedOrderType,
    required this.requiresTableConfirmation,
    this.tableNumber,
  });

  final String token;
  final String qrType;
  final String restaurantName;
  final String label;
  final String? tableNumber;
  final String suggestedOrderType;
  final bool requiresTableConfirmation;

  factory QrResolveResult.fromJson(Map<String, dynamic> json) {
    return QrResolveResult(
      token: json['token'] as String,
      qrType: json['qr_type'] as String,
      restaurantName: json['restaurant_name'] as String,
      label: json['label'] as String,
      tableNumber: json['table_number'] as String?,
      suggestedOrderType: json['suggested_order_type'] as String? ?? 'takeaway',
      requiresTableConfirmation: json['requires_table_confirmation'] as bool? ?? false,
    );
  }
}
