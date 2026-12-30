/// Admin-configurable add-on option (e.g. Extra Cheese +Rs. 150).
class AddonOption {
  const AddonOption({
    required this.name,
    this.extraPrice = 0,
  });

  final String name;
  final double extraPrice;

  factory AddonOption.fromJson(Map<String, dynamic> json) {
    return AddonOption(
      name: json['name']?.toString() ?? '',
      extraPrice: (json['extra_price'] as num?)?.toDouble() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'extra_price': extraPrice,
      };
}

/// Admin-configurable add-on group (checklist `multi` or choice `single`).
class AddonGroup {
  const AddonGroup({
    required this.name,
    this.selectionType = 'multi',
    this.options = const <AddonOption>[],
  });

  final String name;
  final String selectionType; // 'multi' | 'single'
  final List<AddonOption> options;

  bool get isMulti => selectionType != 'single';

  factory AddonGroup.fromJson(Map<String, dynamic> json) {
    return AddonGroup(
      name: json['name']?.toString() ?? '',
      selectionType: json['selection_type']?.toString() == 'single' ? 'single' : 'multi',
      options: (json['options'] as List<dynamic>? ?? const <dynamic>[])
          .map((e) => AddonOption.fromJson(e as Map<String, dynamic>))
          .where((o) => o.name.trim().isNotEmpty)
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'selection_type': selectionType,
        'options': options.map((o) => o.toJson()).toList(),
      };
}

/// Menu item model mirroring FastAPI `MenuItemResponse` including optional AR/3D and add-on fields.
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
    this.salePercent = 0,
    this.effectivePrice,
    this.hasSpiceLevel = false,
    this.addonGroups = const <AddonGroup>[],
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
  final double salePercent;
  final double? effectivePrice;
  final bool hasSpiceLevel;
  final List<AddonGroup> addonGroups;
  final List<String> tags;
  final int prepTimeMinutes;

  bool get isOnSale => salePercent > 0;
  double get displayPrice {
    if (effectivePrice != null && effectivePrice! >= 0) return effectivePrice!;
    if (salePercent > 0) return price * (1.0 - salePercent / 100.0);
    return price;
  }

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
      salePercent: (json['sale_percent'] as num?)?.toDouble() ?? 0,
      effectivePrice: (json['effective_price'] as num?)?.toDouble(),
      hasSpiceLevel: json['has_spice_level'] as bool? ?? false,
      addonGroups: (json['addon_groups'] as List<dynamic>? ?? const <dynamic>[])
          .map((e) => AddonGroup.fromJson(e as Map<String, dynamic>))
          .where((g) => g.name.trim().isNotEmpty && g.options.isNotEmpty)
          .toList(),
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
      'sale_percent': salePercent,
      'effective_price': effectivePrice,
      'has_spice_level': hasSpiceLevel,
      'addon_groups': addonGroups.map((g) => g.toJson()).toList(),
      'tags': tags,
      'prep_time_minutes': prepTimeMinutes,
    };
  }
}
