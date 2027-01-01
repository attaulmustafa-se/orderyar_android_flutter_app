/// Structured suggested item card returned inside AI chat replies.
class SuggestedItemCard {
  const SuggestedItemCard({
    required this.menuItemId,
    required this.name,
    required this.price,
    required this.effectivePrice,
    this.categoryName,
    this.salePercent = 0,
    this.imageUrl,
    this.isAvailable = true,
    this.stockQuantity = 0,
    this.hasSpiceLevel = false,
    this.addonSummary,
  });

  final String menuItemId;
  final String name;
  final String? categoryName;
  final double price;
  final double salePercent;
  final double effectivePrice;
  final String? imageUrl;
  final bool isAvailable;
  final int stockQuantity;
  final bool hasSpiceLevel;
  final String? addonSummary;

  factory SuggestedItemCard.fromJson(Map<String, dynamic> json) => SuggestedItemCard(
        menuItemId: json['menu_item_id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        categoryName: json['category_name'] as String?,
        price: (json['price'] as num?)?.toDouble() ?? 0,
        salePercent: (json['sale_percent'] as num?)?.toDouble() ?? 0,
        effectivePrice: (json['effective_price'] as num?)?.toDouble() ??
            (json['price'] as num?)?.toDouble() ??
            0,
        imageUrl: json['image_url'] as String?,
        isAvailable: json['is_available'] != false,
        stockQuantity: (json['stock_quantity'] as num?)?.toInt() ?? 0,
        hasSpiceLevel: json['has_spice_level'] == true,
        addonSummary: json['addon_summary'] as String?,
      );
}

/// Structured suggested combo deal card returned inside AI chat replies.
class SuggestedDealCard {
  const SuggestedDealCard({
    required this.dealId,
    required this.title,
    required this.originalPrice,
    required this.dealPrice,
    this.description,
    this.imageUrl,
    this.savingsPercent = 0,
    this.items = const <Map<String, dynamic>>[],
  });

  final String dealId;
  final String title;
  final String? description;
  final String? imageUrl;
  final double originalPrice;
  final double dealPrice;
  final double savingsPercent;
  final List<Map<String, dynamic>> items;

  factory SuggestedDealCard.fromJson(Map<String, dynamic> json) => SuggestedDealCard(
        dealId: json['deal_id']?.toString() ?? '',
        title: json['title']?.toString() ?? '',
        description: json['description'] as String?,
        imageUrl: json['image_url'] as String?,
        originalPrice: (json['original_price'] as num?)?.toDouble() ?? 0,
        dealPrice: (json['deal_price'] as num?)?.toDouble() ?? 0,
        savingsPercent: (json['savings_percent'] as num?)?.toDouble() ?? 0,
        items: (json['items'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<Map<String, dynamic>>()
            .toList(),
      );
}

/// Chat turn model mirroring FastAPI `AgentMessageEntry`.
class AgentMessage {
  const AgentMessage({
    required this.role,
    required this.text,
    required this.createdAt,
    this.toolsUsed = const <String>[],
    this.suggestedItems = const <SuggestedItemCard>[],
    this.suggestedDeals = const <SuggestedDealCard>[],
  });

  final String role;
  final String text;
  final DateTime createdAt;
  final List<String> toolsUsed;
  final List<SuggestedItemCard> suggestedItems;
  final List<SuggestedDealCard> suggestedDeals;

  bool get isUser => role == 'user';

  factory AgentMessage.fromJson(Map<String, dynamic> json) {
    return AgentMessage(
      role: json['role'] as String? ?? 'assistant',
      text: json['text'] as String? ?? '',
      createdAt: DateTime.parse(json['created_at'] as String),
      toolsUsed: (json['tools_used'] as List<dynamic>? ?? const <dynamic>[])
          .map((e) => e is Map<String, dynamic> ? (e['tool_name']?.toString() ?? '') : e.toString())
          .where((name) => name.isNotEmpty)
          .toList(),
    );
  }
}
