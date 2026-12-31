/// Food category model mirroring FastAPI `CategoryResponse` with optional image URL
/// and generated local studio photo fallbacks for the default categories.
class FoodCategory {
  const FoodCategory({
    required this.id,
    required this.name,
    required this.slug,
    required this.displayOrder,
    required this.isActive,
    this.description,
    this.imageUrl,
  });

  final String id;
  final String name;
  final String slug;
  final String? description;
  final String? imageUrl;
  final int displayOrder;
  final bool isActive;

  /// Returns a crisp generated studio food photo asset matching the category name.
  String? get fallbackAsset {
    final lower = name.toLowerCase();
    if (lower.contains('bbq') || lower.contains('grill') || lower.contains('tikka')) {
      return 'assets/categories/bbq_grill.jpg';
    }
    if (lower.contains('karahi') || lower.contains('handi') || lower.contains('curry') || lower.contains('desi')) {
      return 'assets/categories/karahi_handi.jpg';
    }
    if (lower.contains('biryani') || lower.contains('rice') || lower.contains('pulao')) {
      return 'assets/categories/biryani_rice.jpg';
    }
    if (lower.contains('burger') || lower.contains('fast') || lower.contains('wrap') || lower.contains('pizza')) {
      return 'assets/categories/burgers_fast_food.jpg';
    }
    if (lower.contains('tandoor') || lower.contains('bread') || lower.contains('naan') || lower.contains('roti')) {
      return 'assets/categories/tandoor_breads.jpg';
    }
    if (lower.contains('bever') || lower.contains('drink') || lower.contains('lassi') || lower.contains('chai')) {
      return 'assets/categories/beverages.jpg';
    }
    if (lower.contains('dessert') || lower.contains('sweet') || lower.contains('cake') || lower.contains('gulab')) {
      return 'assets/categories/desserts.jpg';
    }
    return null;
  }

  factory FoodCategory.fromJson(Map<String, dynamic> json) {
    final rawImg = json['image_url'] as String?;
    return FoodCategory(
      id: json['id'] as String,
      name: json['name'] as String,
      slug: json['slug'] as String? ?? '',
      description: json['description'] as String?,
      imageUrl: (rawImg != null && rawImg.trim().isNotEmpty) ? rawImg.trim() : null,
      displayOrder: (json['display_order'] as num?)?.toInt() ?? 0,
      isActive: json['is_active'] as bool? ?? true,
    );
  }
}
