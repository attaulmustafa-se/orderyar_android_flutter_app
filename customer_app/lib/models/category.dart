/// Food category model mirroring FastAPI `CategoryResponse`.
class FoodCategory {
  const FoodCategory({
    required this.id,
    required this.name,
    required this.slug,
    required this.displayOrder,
    required this.isActive,
    this.description,
  });

  final String id;
  final String name;
  final String slug;
  final String? description;
  final int displayOrder;
  final bool isActive;

  factory FoodCategory.fromJson(Map<String, dynamic> json) {
    return FoodCategory(
      id: json['id'] as String,
      name: json['name'] as String,
      slug: json['slug'] as String? ?? '',
      description: json['description'] as String?,
      displayOrder: (json['display_order'] as num?)?.toInt() ?? 0,
      isActive: json['is_active'] as bool? ?? true,
    );
  }
}
