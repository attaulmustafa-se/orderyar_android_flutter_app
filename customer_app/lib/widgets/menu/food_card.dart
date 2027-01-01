import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/menu_item.dart';
import '../../providers/auth_provider.dart';
import '../../providers/cart_provider.dart';
import '../../providers/customer_prefs_provider.dart';
import '../common/dish_image.dart';

/// Stitch-styled 2-column food card: rounded photo, mint stock pill, Crimson price, circular Burgundy `+` button.
class FoodCard extends StatelessWidget {
  const FoodCard({super.key, required this.item});

  final MenuItem item;

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final auth = context.watch<AuthProvider>();
    final prefs = context.watch<CustomerPrefsProvider>();
    final isFav = prefs.isFavorite(item.id);
    final qty = cart.quantityOf(item.id);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final stock = item.stockQuantity ?? 0;
    final isLow = item.canOrder && stock > 0 && stock <= (item.lowStockThreshold ?? 5);

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isDark ? AppTheme.darkBorder : AppTheme.sandBorder),
        boxShadow: AppTheme.softShadow(isDark),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/menu/${item.id}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // Dish Photo with top-left Mint/Gold stock pill
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: AspectRatio(
                aspectRatio: 16 / 11.5,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      Hero(
                        tag: 'dish-${item.id}',
                        child: DishImage(url: item.imageUrl, fit: BoxFit.cover),
                      ),
                      if (!item.canOrder)
                        Container(color: Colors.black.withValues(alpha: 0.35)),
                      Positioned(
                        top: 6,
                        left: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: !item.canOrder
                                ? Colors.red.shade700
                                : (isLow ? AppTheme.amberWarm : AppTheme.herbSoft),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            !item.canOrder
                                ? 'Sold Out'
                                : (isLow ? '$stock Left' : 'In Stock'),
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: !item.canOrder
                                  ? Colors.white
                                  : (isLow ? AppTheme.espresso : const Color(0xFF002112)),
                            ),
                          ),
                        ),
                      ),
                        if (item.isOnSale)
                        Positioned(
                          top: 6,
                          right: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppTheme.crimsonPrice,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              '-${item.salePercent.round()}%',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        )
                      else if (item.hasArModel)
                        Positioned(
                          top: 6,
                          right: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.92),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Icon(Icons.view_in_ar_rounded, color: AppTheme.saffron, size: 11),
                                SizedBox(width: 2),
                                Text(
                                  '3D',
                                  style: TextStyle(
                                    color: AppTheme.saffron,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      // Favorite Heart Toggle (bottom-right of dish photo)
                      Positioned(
                        bottom: 6,
                        right: 6,
                        child: Material(
                          color: Colors.black.withValues(alpha: 0.45),
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () {
                              if (!auth.isAuthenticated) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Please sign in to save favorites.')),
                                );
                                return;
                              }
                              prefs.toggleFavorite(item.id).catchError((_) => isFav);
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(5.5),
                              child: Icon(
                                isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                size: 15,
                                color: isFav ? const Color(0xFFFF5C77) : Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Card Body
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(11, 9, 11, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: isDark ? AppTheme.darkText : AppTheme.espresso,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${item.prepTimeMinutes} mins · ${item.categoryName ?? 'Signature'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? AppTheme.darkMuted : AppTheme.muted,
                      ),
                    ),
                    const Spacer(),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              if (item.isOnSale)
                                Text(
                                  AppFormatters.formatPkr(item.price),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    decoration: TextDecoration.lineThrough,
                                    color: isDark ? AppTheme.darkMuted : AppTheme.muted,
                                  ),
                                ),
                              Text(
                                AppFormatters.formatPkr(item.displayPrice),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  color: isDark ? AppTheme.amberWarm : AppTheme.crimsonPrice,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!item.canOrder)
                          Text(
                            'Out',
                            style: TextStyle(
                              fontSize: 11,
                              color: isDark ? AppTheme.darkMuted : AppTheme.muted,
                              fontWeight: FontWeight.w600,
                            ),
                          )
                        else if (qty > 0)
                          InkWell(
                            onTap: () => cart.addItem(item),
                            borderRadius: BorderRadius.circular(99),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                              decoration: BoxDecoration(
                                color: AppTheme.saffron,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                '$qty',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          )
                        else
                          InkWell(
                            onTap: () {
                              final ok = cart.addItem(item);
                              if (ok) {
                                ScaffoldMessenger.of(context)
                                  ..hideCurrentSnackBar()
                                  ..showSnackBar(
                                    SnackBar(content: Text('Added ${item.name} to cart')),
                                  );
                              }
                            },
                            borderRadius: BorderRadius.circular(99),
                            child: Container(
                              height: 32,
                              width: 32,
                              decoration: const BoxDecoration(
                                color: AppTheme.saffron,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.add_rounded, color: Colors.white, size: 19),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
