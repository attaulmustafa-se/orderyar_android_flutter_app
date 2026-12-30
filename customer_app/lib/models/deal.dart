/// One menu item + quantity paired inside an exclusive deal.
class DealItemEntry {
  const DealItemEntry({
    required this.menuItemId,
    required this.name,
    this.quantity = 1,
  });

  final String menuItemId;
  final String name;
  final int quantity;

  factory DealItemEntry.fromJson(Map<String, dynamic> json) {
    return DealItemEntry(
      menuItemId: json['menu_item_id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      quantity: (json['quantity'] as num?)?.toInt() ?? 1,
    );
  }
}

/// Admin-created exclusive combo/bundle deal displayed on the Home screen.
class DealModel {
  const DealModel({
    required this.id,
    required this.title,
    required this.originalPrice,
    required this.dealPrice,
    required this.items,
    this.description = '',
    this.imageUrl,
    this.savingsAmount = 0,
    this.savingsPercent = 0,
  });

  final String id;
  final String title;
  final String description;
  final String? imageUrl;
  final double originalPrice;
  final double dealPrice;
  final double savingsAmount;
  final double savingsPercent;
  final List<DealItemEntry> items;

  factory DealModel.fromJson(Map<String, dynamic> json) {
    return DealModel(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      imageUrl: json['image_url'] as String?,
      originalPrice: (json['original_price'] as num?)?.toDouble() ?? 0,
      dealPrice: (json['deal_price'] as num?)?.toDouble() ?? 0,
      savingsAmount: (json['savings_amount'] as num?)?.toDouble() ?? 0,
      savingsPercent: (json['savings_percent'] as num?)?.toDouble() ?? 0,
      items: (json['items'] as List<dynamic>? ?? const <dynamic>[])
          .map((e) => DealItemEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
