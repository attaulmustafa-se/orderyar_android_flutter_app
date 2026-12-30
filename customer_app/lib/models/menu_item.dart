/// Menu item model mirroring FastAPI `MenuItemResponse` including optional AR/3D model fields.
class MenuItem {
  const MenuItem({
    required this.id,
    required this.name,
    required this.slug,
    required this.description,
    required this.categoryId,
    required this.price,
    required this.currency,
    required this.isAvailable,
    required this.imageUrl,
    this.categoryName,
    this.stockQuantity,
    this.lowStockThreshold,
    this.arEnabled = false,
    this.model3dUrl,
    this.tags = const <String>[],
    this.prepTimeMinutes = 15,
  });

  final String id;
  final String name;
  final String slug;
  final String description;
  final String categoryId;
  final String? categoryName;
  final double price;
  final String currency;
  final bool isAvailable;
  final String imageUrl;
  final int? stockQuantity;
  final int? lowStockThreshold;
  final bool arEnabled;
  final String? model3dUrl;
  final List<String> tags;
  final int prepTimeMinutes;

  bool get canOrder => isAvailable && (stockQuantity ?? 0) > 0;
  bool get hasArModel => arEnabled && model3dUrl != null && model3dUrl!.trim().isNotEmpty;

  factory MenuItem.fromJson(Map<String, dynamic> json) {
    return MenuItem(
      id: json['id'] as String,
      name: json['name'] as String,
      slug: json['slug'] as String? ?? '',
      description: json['description'] as String? ?? '',
      categoryId: json['category_id'] as String,
      categoryName: json['category_name'] as String?,
      price: (json['price'] as num).toDouble(),
      currency: json['currency'] as String? ?? 'PKR',
      isAvailable: json['is_available'] as bool? ?? false,
      imageUrl: json['image_url'] as String? ?? '',
      stockQuantity: (json['stock_quantity'] as num?)?.toInt(),
      lowStockThreshold: (json['low_stock_threshold'] as num?)?.toInt(),
      arEnabled: json['ar_enabled'] as bool? ?? false,
      model3dUrl: json['model_3d_url'] as String?,
      tags: (json['tags'] as List<dynamic>? ?? const <dynamic>[])
          .map((e) => e.toString())
          .toList(),
      prepTimeMinutes: (json['prep_time_minutes'] as num?)?.toInt() ?? 15,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'slug': slug,
      'description': description,
      'category_id': categoryId,
      'category_name': categoryName,
      'price': price,
      'currency': currency,
      'is_available': isAvailable,
      'image_url': imageUrl,
      'stock_quantity': stockQuantity,
      'low_stock_threshold': lowStockThreshold,
      'ar_enabled': arEnabled,
      'model_3d_url': model3dUrl,
      'tags': tags,
      'prep_time_minutes': prepTimeMinutes,
    };
  }
}
