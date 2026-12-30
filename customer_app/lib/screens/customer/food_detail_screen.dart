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

/// Stitch-styled Dish Details Screen with floating hero pills, Spice Level selector, Kitchen Note & View in 3D.
class FoodDetailScreen extends StatefulWidget {
  const FoodDetailScreen({super.key, required this.itemId});

  final String itemId;

  @override
  State<FoodDetailScreen> createState() => _FoodDetailScreenState();
}

class _FoodDetailScreenState extends State<FoodDetailScreen> {
  final TextEditingController _noteCtrl = TextEditingController();
  MenuItem? _item;
  String _spiceLevel = 'Medium';
  int _qty = 1;
  bool _loading = true;
  String? _error;

  static const List<String> _spiceLevels = <String>['Mild', 'Medium', 'Lahori Hot'];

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
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
    final cardBg = isDark ? AppTheme.darkSurface : Colors.white;
    final borderClr = isDark ? AppTheme.darkBorder : AppTheme.sandBorder;
    final ink = isDark ? AppTheme.darkText : AppTheme.espresso;
    final muted = isDark ? AppTheme.darkMuted : AppTheme.muted;

    return Scaffold(
      body: CustomScrollView(
        slivers: <Widget>[
          SliverAppBar(
            expandedHeight: 300,
            pinned: true,
            backgroundColor: AppTheme.saffron,
            automaticallyImplyLeading: false,
            leadingWidth: 64,
            leading: Padding(
              padding: const EdgeInsets.only(left: 14),
              child: Center(
                child: InkWell(
                  onTap: () => context.pop(),
                  borderRadius: BorderRadius.circular(99),
                  child: Container(
                    height: 40,
                    width: 40,
                    decoration: BoxDecoration(
                      color: isDark ? AppTheme.darkSurface : Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: AppTheme.softShadow(false),
                    ),
                    child: Icon(Icons.arrow_back_rounded, color: ink, size: 20),
                  ),
                ),
              ),
            ),
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  Hero(
                    tag: 'dish-${item.id}',
                    child: DishImage(url: item.imageUrl, fit: BoxFit.cover),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: <Color>[
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.45),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 16,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: item.canOrder ? AppTheme.herb : Colors.red.shade700,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(
                                item.canOrder ? Icons.check_circle_outline_rounded : Icons.error_outline_rounded,
                                color: Colors.white,
                                size: 14,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                item.canOrder ? 'In Stock · $maxStock left' : s.outOfStock,
                                style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                        if (item.hasArModel)
                          InkWell(
                            onTap: () => context.push('/ar-view', extra: item),
                            borderRadius: BorderRadius.circular(99),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(99),
                                boxShadow: AppTheme.softShadow(false),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  const Icon(Icons.view_in_ar_rounded, color: AppTheme.saffron, size: 15),
                                  const SizedBox(width: 5),
                                  Text(
                                    s.viewInAr,
                                    style: const TextStyle(color: AppTheme.espresso, fontSize: 11.5, fontWeight: FontWeight.w800),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 100),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          item.name,
                          style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: ink, height: 1.15),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        AppFormatters.formatPkr(item.price),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: isDark ? AppTheme.amberWarm : AppTheme.crimsonPrice,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Icon(Icons.schedule_rounded, size: 15, color: AppTheme.saffron),
                          const SizedBox(width: 4),
                          Text('${item.prepTimeMinutes} mins prep', style: TextStyle(fontSize: 12.5, color: muted, fontWeight: FontWeight.w600)),
                        ],
                      ),
                      if (item.categoryName != null)
                        Text('·  ${item.categoryName}', style: TextStyle(fontSize: 12.5, color: muted, fontWeight: FontWeight.w600)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    item.description,
                    style: TextStyle(fontSize: 14.5, color: muted, height: 1.5),
                  ),
                  if (item.canOrder) ...<Widget>[
                    const SizedBox(height: 18),
                    // Stitch Spice Level Selector Card
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: borderClr),
                        boxShadow: AppTheme.softShadow(isDark),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text('Spice Level', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: ink)),
                          const SizedBox(height: 10),
                          Row(
                            children: _spiceLevels.map((lvl) {
                              final selected = _spiceLevel == lvl;
                              return Expanded(
                                child: Padding(
                                  padding: EdgeInsets.only(right: lvl == _spiceLevels.last ? 0 : 8),
                                  child: InkWell(
                                    onTap: () => setState(() => _spiceLevel = lvl),
                                    borderRadius: BorderRadius.circular(99),
                                    child: AnimatedContainer(
                                      duration: const Duration(milliseconds: 160),
                                      padding: const EdgeInsets.symmetric(vertical: 10),
                                      decoration: BoxDecoration(
                                        color: selected
                                            ? AppTheme.saffron
                                            : (isDark ? AppTheme.darkContainer : AppTheme.sandSoft),
                                        borderRadius: BorderRadius.circular(99),
                                      ),
                                      child: Text(
                                        lvl,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: selected ? Colors.white : (isDark ? AppTheme.darkText : AppTheme.espresso),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    // Stitch Kitchen Note Card
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: borderClr),
                        boxShadow: AppTheme.softShadow(isDark),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text('Kitchen Note', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: ink)),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _noteCtrl,
                            maxLength: 200,
                            maxLines: 2,
                            decoration: InputDecoration(
                              hintText: s.itemNoteHint,
                              fillColor: isDark ? AppTheme.darkBg : AppTheme.cream,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide(color: borderClr),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide(color: borderClr),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: BoxDecoration(
            color: cardBg,
            border: Border(top: BorderSide(color: borderClr)),
          ),
          child: item.canOrder
              ? Row(
                  children: <Widget>[
                    // Stitch Blush Quantity Stepper Pill
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      decoration: BoxDecoration(
                        color: isDark ? AppTheme.darkContainer : AppTheme.sandSoft,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Row(
                        children: <Widget>[
                          _QtyCircleBtn(
                            icon: Icons.remove_rounded,
                            bg: isDark ? AppTheme.darkSurface : Colors.white,
                            fg: ink,
                            onTap: _qty > 1 ? () => setState(() => _qty--) : null,
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Text('$_qty', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: ink)),
                          ),
                          _QtyCircleBtn(
                            icon: Icons.add_rounded,
                            bg: AppTheme.saffron,
                            fg: Colors.white,
                            onTap: _qty < maxStock ? () => setState(() => _qty++) : null,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          final rawNote = _noteCtrl.text.trim();
                          final noteParts = <String>[
                            'Spice: $_spiceLevel',
                            if (rawNote.isNotEmpty) rawNote,
                          ];
                          context.read<CartProvider>().addItem(
                                item,
                                quantity: _qty,
                                notes: noteParts.join(' · '),
                              );
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              SnackBar(
                                content: Text('Added $_qty × ${item.name} ($_spiceLevel)'),
                                action: SnackBarAction(
                                  label: 'Cart',
                                  textColor: AppTheme.amberWarm,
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
                    style: TextStyle(color: muted, fontWeight: FontWeight.w600),
                  ),
                ),
        ),
      ),
    );
  }
}

class _QtyCircleBtn extends StatelessWidget {
  const _QtyCircleBtn({
    required this.icon,
    required this.bg,
    required this.fg,
    required this.onTap,
  });

  final IconData icon;
  final Color bg;
  final Color fg;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(99),
      child: Opacity(
        opacity: onTap == null ? 0.4 : 1.0,
        child: Container(
          height: 32,
          width: 32,
          decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
          child: Icon(icon, color: fg, size: 18),
        ),
      ),
    );
  }
}
