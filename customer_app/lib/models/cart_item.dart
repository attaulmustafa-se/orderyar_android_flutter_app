import 'menu_item.dart';

/// Client-side cart item with optional item-level note (backend always re-verifies price & stock).
class CartItem {
  const CartItem({
    required this.menuItem,
    required this.quantity,
    this.notes,
  });

  final MenuItem menuItem;
  final int quantity;
  final String? notes;

  double get lineTotal => menuItem.price * quantity;

  CartItem copyWith({MenuItem? menuItem, int? quantity, String? notes, bool clearNotes = false}) {
    return CartItem(
      menuItem: menuItem ?? this.menuItem,
      quantity: quantity ?? this.quantity,
      notes: clearNotes ? null : (notes ?? this.notes),
    );
  }

  factory CartItem.fromJson(Map<String, dynamic> json) {
    return CartItem(
      menuItem: MenuItem.fromJson(json['menu_item'] as Map<String, dynamic>),
      quantity: (json['quantity'] as num).toInt(),
      notes: json['notes'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'menu_item': menuItem.toJson(),
      'quantity': quantity,
      'notes': notes,
    };
  }
}
