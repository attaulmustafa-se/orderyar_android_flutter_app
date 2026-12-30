/// Confirmation-gated draft order model mirroring FastAPI `OrderDraft`.
class OrderDraftItem {
  const OrderDraftItem({
    required this.menuItemId,
    required this.name,
    required this.unitPrice,
    required this.quantity,
    required this.lineTotal,
    required this.inStock,
    required this.availableStock,
    required this.isAvailable,
    this.notes,
  });

  final String menuItemId;
  final String name;
  final double unitPrice;
  final int quantity;
  final double lineTotal;
  final String? notes;
  final bool inStock;
  final int availableStock;
  final bool isAvailable;

  factory OrderDraftItem.fromJson(Map<String, dynamic> json) {
    return OrderDraftItem(
      menuItemId: json['menu_item_id'] as String,
      name: json['name'] as String,
      unitPrice: (json['unit_price'] as num).toDouble(),
      quantity: (json['quantity'] as num).toInt(),
      lineTotal: (json['line_total'] as num).toDouble(),
      notes: json['notes'] as String?,
      inStock: json['in_stock'] as bool? ?? true,
      availableStock: (json['available_stock'] as num?)?.toInt() ?? 0,
      isAvailable: json['is_available'] as bool? ?? true,
    );
  }
}

class DraftAlternative {
  const DraftAlternative({
    required this.menuItemId,
    required this.name,
    required this.price,
    required this.stockQuantity,
    required this.reason,
    this.categoryName,
  });

  final String menuItemId;
  final String name;
  final String? categoryName;
  final double price;
  final int stockQuantity;
  final String reason;

  factory DraftAlternative.fromJson(Map<String, dynamic> json) {
    return DraftAlternative(
      menuItemId: json['menu_item_id'] as String,
      name: json['name'] as String,
      categoryName: json['category_name'] as String?,
      price: (json['price'] as num).toDouble(),
      stockQuantity: (json['stock_quantity'] as num?)?.toInt() ?? 0,
      reason: json['reason'] as String? ?? '',
    );
  }
}

class OrderDraft {
  const OrderDraft({
    required this.draftId,
    required this.status,
    required this.items,
    required this.subtotal,
    required this.taxAmount,
    required this.total,
    required this.canConfirm,
    this.deliveryFee = 0,
    this.discountAmount = 0,
    this.voucherCode,
    this.voucherError,
    this.orderType = 'takeaway',
    this.tableNumber,
    this.orderNotes,
    this.budget,
    this.withinBudget,
    this.budgetDifference,
    this.alternatives = const <DraftAlternative>[],
  });

  final String draftId;
  final String status;
  final List<OrderDraftItem> items;
  final double subtotal;
  final double deliveryFee;
  final double taxAmount;
  final double discountAmount;
  final String? voucherCode;
  final String? voucherError;
  final double total;
  final String orderType;
  final String? tableNumber;
  final String? orderNotes;
  final double? budget;
  final bool? withinBudget;
  final double? budgetDifference;
  final bool canConfirm;
  final List<DraftAlternative> alternatives;

  factory OrderDraft.fromJson(Map<String, dynamic> json) {
    return OrderDraft(
      draftId: json['draft_id'] as String,
      status: json['status'] as String? ?? 'awaiting_confirmation',
      items: (json['items'] as List<dynamic>? ?? const <dynamic>[])
          .map((e) => OrderDraftItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      subtotal: (json['subtotal'] as num).toDouble(),
      deliveryFee: (json['delivery_fee'] as num?)?.toDouble() ?? 0,
      taxAmount: (json['tax_amount'] as num?)?.toDouble() ?? 0,
      discountAmount: (json['discount_amount'] as num?)?.toDouble() ?? 0,
      voucherCode: json['voucher_code'] as String?,
      voucherError: json['voucher_error'] as String?,
      total: (json['total'] as num).toDouble(),
      orderType: json['order_type'] as String? ?? 'takeaway',
      tableNumber: json['table_number'] as String?,
      orderNotes: json['order_notes'] as String?,
      budget: (json['budget'] as num?)?.toDouble(),
      withinBudget: json['within_budget'] as bool?,
      budgetDifference: (json['budget_difference'] as num?)?.toDouble(),
      canConfirm: json['can_confirm'] as bool? ?? false,
      alternatives: (json['alternatives'] as List<dynamic>? ?? const <dynamic>[])
          .map((e) => DraftAlternative.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
