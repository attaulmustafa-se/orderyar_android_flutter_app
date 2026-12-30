import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/network/dio_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/menu_item.dart';
import '../../providers/cart_provider.dart';
import '../../providers/locale_provider.dart';
import '../../services/menu_service.dart';
import '../../services/order_service.dart';
import '../../widgets/common/dish_image.dart';
import '../../widgets/common/state_views.dart';

/// Food Details Screen with live stock, custom item notes, and optional 3D / AR dish viewer.
class FoodDetailScreen extends StatefulWidget {
  const FoodDetailScreen({super.key, required this.itemId});

  final String itemId;

  @override
  State<FoodDetailScreen> createState() => _FoodDetailScreenState();
}

class _FoodDetailScreenState extends State<FoodDetailScreen> {
  final TextEditingController _noteCtrl = TextEditingController();
  MenuItem? _item;
  int _qty = 1;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final menuSvc = context.read<MenuService>();
      final orderSvc = context.read<OrderService>();
      final results = await Future.wait<dynamic>(<Future<dynamic>>[
        menuSvc.fetchMenuItemById(widget.itemId),
        orderSvc.checkSingleStock(widget.itemId),
      ]);
      final dish = results[0] as MenuItem;
      final stock = results[1] as Map<String, dynamic>;
      if (mounted) {
        setState(() {
          _item = MenuItem(
            id: dish.id,
            name: dish.name,
            slug: dish.slug,
            description: dish.description,
            categoryId: dish.categoryId,
            categoryName: dish.categoryName,
            price: (stock['unit_price'] as num?)?.toDouble() ?? dish.price,
            currency: dish.currency,
            isAvailable: stock['is_menu_available'] as bool? ?? dish.isAvailable,
            imageUrl: dish.imageUrl,
            stockQuantity: (stock['available_stock'] as num?)?.toInt() ?? dish.stockQuantity,
            lowStockThreshold: dish.lowStockThreshold,
            arEnabled: dish.arEnabled,
            model3dUrl: dish.model3dUrl,
            tags: dish.tags,
            prepTimeMinutes: dish.prepTimeMinutes,
          );
        });
      }
    } catch (err) {
      if (mounted) setState(() => _error = DioClient.extractErrorMessage(err));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<LocaleProvider>().strings;
    if (_loading) {
      return Scaffold(appBar: AppBar(), body: LoadingView(message: s.loading));
    }
    if (_error != null || _item == null) {
      return Scaffold(
        appBar: AppBar(),
        body: ErrorStateView(message: _error ?? 'Dish not found.', onRetry: _load),
      );
    }

    final item = _item!;
    final maxStock = item.stockQuantity ?? 0;

    return Scaffold(
      body: CustomScrollView(
        slivers: <Widget>[
          SliverAppBar(
            expandedHeight: 280,
            pinned: true,
            backgroundColor: AppTheme.espresso,
            foregroundColor: Colors.white,
            flexibleSpace: FlexibleSpaceBar(
              background: Hero(
                tag: 'dish-${item.id}',
                child: DishImage(url: item.imageUrl, fit: BoxFit.cover),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      if (item.categoryName != null)
                        Text(
                          item.categoryName!.toUpperCase(),
                          style: const TextStyle(
                            color: AppTheme.saffron,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.1,
                          ),
                        ),
                      StockBadge(
                        isAvailable: item.isAvailable,
                        stockQuantity: item.stockQuantity,
                        lowStockThreshold: item.lowStockThreshold ?? 5,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    item.name,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.espresso,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    item.description,
                    style: const TextStyle(fontSize: 14.5, color: AppTheme.muted, height: 1.5),
                  ),
                  if (item.hasArModel) ...<Widget>[
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: AppTheme.espresso,
                          foregroundColor: AppTheme.goldAccent,
                          side: BorderSide.none,
                        ),
                        onPressed: () => context.push('/ar-view', extra: item),
                        icon: const Icon(Icons.view_in_ar_rounded),
                        label: Text(s.viewInAr),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      Chip(
                        avatar: const Icon(Icons.schedule_rounded, size: 16, color: AppTheme.saffron),
                        label: Text('${item.prepTimeMinutes} min prep'),
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: AppTheme.sandBorder),
                      ),
                      Chip(
                        avatar: const Icon(Icons.verified_outlined, size: 16, color: AppTheme.herb),
                        label: Text(item.canOrder ? '$maxStock live in stock' : s.outOfStock),
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: AppTheme.sandBorder),
                      ),
                      ...item.tags.map(
                        (tag) => Chip(
                          label: Text('#$tag'),
                          backgroundColor: AppTheme.sandSoft,
                          side: BorderSide.none,
                        ),
                      ),
                    ],
                  ),
                  if (item.canOrder) ...<Widget>[
                    const SizedBox(height: 20),
                    Text(
                      s.itemNoteLabel,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.espresso),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _noteCtrl,
                      maxLength: 200,
                      maxLines: 2,
                      decoration: InputDecoration(
                        hintText: s.itemNoteHint,
                        prefixIcon: const Icon(Icons.edit_note_rounded, color: AppTheme.saffron),
                      ),
                    ),
                  ],
                  const SizedBox(height: 80),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppTheme.sandBorder)),
          ),
          child: item.canOrder
              ? Row(
                  children: <Widget>[
                    Container(
                      decoration: BoxDecoration(
                        color: AppTheme.cream,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppTheme.sandBorder),
                      ),
                      child: Row(
                        children: <Widget>[
                          IconButton(
                            onPressed: _qty > 1 ? () => setState(() => _qty--) : null,
                            icon: const Icon(Icons.remove_rounded, size: 18),
                          ),
                          Text('$_qty', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                          IconButton(
                            onPressed: _qty < maxStock ? () => setState(() => _qty++) : null,
                            icon: const Icon(Icons.add_rounded, size: 18),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          context.read<CartProvider>().addItem(
                                item,
                                quantity: _qty,
                                notes: _noteCtrl.text.trim(),
                              );
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              SnackBar(
                                content: Text('Added $_qty × ${item.name}'),
                                action: SnackBarAction(
                                  label: 'Cart',
                                  textColor: AppTheme.goldAccent,
                                  onPressed: () => context.push('/cart'),
                                ),
                              ),
                            );
                        },
                        child: Text('${s.addToCart} · ${AppFormatters.formatPkr(item.price * _qty)}'),
                      ),
                    ),
                  ],
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    s.outOfStock,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppTheme.muted, fontWeight: FontWeight.w600),
                  ),
                ),
        ),
      ),
    );
  }
}
