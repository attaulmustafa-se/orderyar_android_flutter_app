import 'menu_item.dart';

/// Client-side cart item with optional note & selected add-ons (backend always re-verifies price & stock).
class CartItem {
  const CartItem({
    required this.menuItem,
    required this.quantity,
    this.notes,
    this.selectedAddons = const <Map<String, dynamic>>[],
  });

  final MenuItem menuItem;
  final int quantity;
  final String? notes;
  final List<Map<String, dynamic>> selectedAddons;

  double get addonsUnitExtra => selectedAddons.fold<double>(
        0.0,
        (sum, addon) => sum + ((addon['extra_price'] as num?)?.toDouble() ?? 0.0),
      );

  double get unitPrice => menuItem.displayPrice + addonsUnitExtra;

  double get lineTotal => unitPrice * quantity;

  CartItem copyWith({
    MenuItem? menuItem,
    int? quantity,
    String? notes,
    List<Map<String, dynamic>>? selectedAddons,
    bool clearNotes = false,
  }) {
    return CartItem(
      menuItem: menuItem ?? this.menuItem,
      quantity: quantity ?? this.quantity,
      notes: clearNotes ? null : (notes ?? this.notes),
      selectedAddons: selectedAddons ?? this.selectedAddons,
    );
  }

  factory CartItem.fromJson(Map<String, dynamic> json) {
    final rawAddons = json['selected_addons'] as List<dynamic>? ?? const <dynamic>[];
    return CartItem(
      menuItem: MenuItem.fromJson(json['menu_item'] as Map<String, dynamic>),
      quantity: (json['quantity'] as num).toInt(),
      notes: json['notes'] as String?,
      selectedAddons: rawAddons
          .whereType<Map<String, dynamic>>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'menu_item': menuItem.toJson(),
      'quantity': quantity,
      'notes': notes,
      'selected_addons': selectedAddons,
    };
  }
}
