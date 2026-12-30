import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/menu_item.dart';
import '../../providers/cart_provider.dart';
import '../common/dish_image.dart';
import '../common/state_views.dart';

/// Reusable rounded food card displaying live MongoDB price, stock badge, and quick add.
class FoodCard extends StatelessWidget {
  const FoodCard({super.key, required this.item});

  final MenuItem item;

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final qty = cart.quantityOf(item.id);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/menu/${item.id}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // Food Photo
            AspectRatio(
              aspectRatio: 16 / 11,
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  Hero(
                    tag: 'dish-${item.id}',
                    child: DishImage(url: item.imageUrl, fit: BoxFit.cover),
                  ),
                  if (!item.canOrder)
                    Container(color: Colors.black.withValues(alpha: 0.25)),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: StockBadge(
                      isAvailable: item.isAvailable,
                      stockQuantity: item.stockQuantity,
                      lowStockThreshold: item.lowStockThreshold ?? 5,
                    ),
                  ),
                  if (item.hasArModel)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppTheme.espresso.withValues(alpha: 0.88),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(Icons.view_in_ar_rounded, color: AppTheme.goldAccent, size: 11),
                            SizedBox(width: 3),
                            Text(
                              '3D',
                              style: TextStyle(
                                color: AppTheme.goldAccent,
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // Body
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (item.categoryName != null)
                      Text(
                        item.categoryName!.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                          color: AppTheme.saffron,
                        ),
                      ),
                    const SizedBox(height: 2),
                    Text(
                      item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.espresso,
                        height: 1.2,
                      ),
                    ),
                    const Spacer(),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            AppFormatters.formatPkr(item.price),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.espresso,
                            ),
                          ),
                        ),
                        if (!item.canOrder)
                          const Text(
                            'Out',
                            style: TextStyle(fontSize: 11, color: AppTheme.muted, fontWeight: FontWeight.w600),
                          )
                        else if (qty > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppTheme.saffronSoft,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '×$qty',
                              style: const TextStyle(
                                color: AppTheme.saffron,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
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
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              height: 30,
                              width: 30,
                              decoration: BoxDecoration(
                                color: AppTheme.espresso,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(Icons.add_rounded, color: Colors.white, size: 18),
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
