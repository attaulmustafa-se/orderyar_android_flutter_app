import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/network/dio_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/menu_item.dart';
import '../../providers/auth_provider.dart';
import '../../providers/cart_provider.dart';
import '../../providers/customer_prefs_provider.dart';
import '../../providers/locale_provider.dart';
import '../../services/menu_service.dart';
import '../../services/order_service.dart';
import '../../widgets/common/dish_image.dart';
import '../../widgets/common/state_views.dart';

/// Stitch-styled Dish Details Screen with floating hero pills, admin-configured Spice Level, Add-Ons, Note & View in 3D.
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
  /// Maps group name -> set of selected option names (works for both multi checklists and single choices).
  final Map<String, Set<String>> _selectedAddons = <String, Set<String>>{};
  int _qty = 1;
  bool _loading = true;
  String? _error;

  static const List<String> _spiceLevels = <String>['Mild', 'Medium', 'Lahori Hot'];

  List<Map<String, dynamic>> _buildSelectedAddonPayload(MenuItem item) {
    final result = <Map<String, dynamic>>[];
    for (final group in item.addonGroups) {
      final chosen = _selectedAddons[group.name];
      if (chosen == null || chosen.isEmpty) continue;
      for (final opt in group.options) {
        if (chosen.contains(opt.name)) {
          result.add(<String, dynamic>{
            'group_name': group.name,
            'option_name': opt.name,
            'extra_price': opt.extraPrice,
          });
        }
      }
    }
    return result;
  }

  double _addonsUnitExtra(MenuItem item) {
    double sum = 0;
    for (final group in item.addonGroups) {
      final chosen = _selectedAddons[group.name];
      if (chosen == null || chosen.isEmpty) continue;
      for (final opt in group.options) {
        if (chosen.contains(opt.name)) {
          sum += opt.extraPrice;
        }
      }
    }
    return sum;
  }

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
            salePercent: dish.salePercent,
            effectivePrice: dish.effectivePrice,
            hasSpiceLevel: dish.hasSpiceLevel,
            addonGroups: dish.addonGroups,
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
            actions: <Widget>[
              Builder(builder: (ctx) {
                final prefs = ctx.watch<CustomerPrefsProvider>();
                final isFav = prefs.isFavorite(item.id);
                return Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () {
                      if (!ctx.read<AuthProvider>().isAuthenticated) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(content: Text('Please sign in to save favorites.')),
                        );
                        return;
                      }
                      prefs.toggleFavorite(item.id).catchError((_) => isFav);
                    },
                    child: Container(
                      height: 40,
                      width: 40,
                      decoration: BoxDecoration(
                        color: isDark ? AppTheme.darkSurface : Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: AppTheme.softShadow(false),
                      ),
                      child: Icon(
                        isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        color: isFav ? const Color(0xFFFF4D6D) : ink,
                        size: 20,
                      ),
                    ),
                  ),
                );
              }),
            ],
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
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () => context.push('/ar-view', extra: item),
                              borderRadius: BorderRadius.circular(99),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: <Color>[AppTheme.saffron, Color(0xFF8B2242)],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(color: AppTheme.amberWarm, width: 1.5),
                                  boxShadow: <BoxShadow>[
                                    BoxShadow(
                                      color: AppTheme.saffron.withValues(alpha: 0.45),
                                      blurRadius: 12,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    const Icon(Icons.view_in_ar_rounded, color: AppTheme.amberWarm, size: 17),
                                    const SizedBox(width: 6),
                                    Text(
                                      s.viewInAr,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.3,
                                      ),
                                    ),
                                  ],
                                ),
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
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: <Widget>[
                          if (item.isOnSale) ...<Widget>[
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              margin: const EdgeInsets.only(bottom: 3),
                              decoration: BoxDecoration(
                                color: AppTheme.crimsonPrice,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                '${item.salePercent.round()}% OFF',
                                style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                              ),
                            ),
                            Text(
                              AppFormatters.formatPkr(item.price),
                              style: TextStyle(
                                fontSize: 13,
                                decoration: TextDecoration.lineThrough,
                                color: muted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          Text(
                            AppFormatters.formatPkr(item.displayPrice),
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: isDark ? AppTheme.amberWarm : AppTheme.crimsonPrice,
                            ),
                          ),
                        ],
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
                    if (item.hasSpiceLevel) ...<Widget>[
                      const SizedBox(height: 18),
                      // Stitch Spice Level Selector Card (only when enabled by Admin)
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
                    ],
                    // Admin-configured Add-On Groups (checklists & single choices)
                    ...item.addonGroups.map((group) {
                      final chosenSet = _selectedAddons[group.name] ?? const <String>{};
                      return Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: Container(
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
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: <Widget>[
                                  Expanded(
                                    child: Text(
                                      group.name,
                                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: ink),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: isDark ? AppTheme.darkContainer : AppTheme.sandSoft,
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                    child: Text(
                                      group.isMulti ? 'Select any' : 'Optional · Pick 1',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: muted,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              ...group.options.map((opt) {
                                final isChecked = chosenSet.contains(opt.name);
                                return InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: () {
                                    setState(() {
                                      final next = Set<String>.from(_selectedAddons[group.name] ?? <String>{});
                                      if (group.isMulti) {
                                        if (isChecked) {
                                          next.remove(opt.name);
                                        } else {
                                          next.add(opt.name);
                                        }
                                      } else {
                                        if (isChecked) {
                                          next.clear();
                                        } else {
                                          next
                                            ..clear()
                                            ..add(opt.name);
                                        }
                                      }
                                      _selectedAddons[group.name] = next;
                                    });
                                  },
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 140),
                                    margin: const EdgeInsets.symmetric(vertical: 3),
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                                    decoration: BoxDecoration(
                                      color: isChecked
                                          ? (isDark
                                              ? AppTheme.saffron.withValues(alpha: 0.22)
                                              : AppTheme.sandSoft)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: isChecked ? AppTheme.saffron : borderClr.withValues(alpha: 0.6),
                                      ),
                                    ),
                                    child: Row(
                                      children: <Widget>[
                                        Icon(
                                          group.isMulti
                                              ? (isChecked
                                                  ? Icons.check_box_rounded
                                                  : Icons.check_box_outline_blank_rounded)
                                              : (isChecked
                                                  ? Icons.radio_button_checked_rounded
                                                  : Icons.radio_button_unchecked_rounded),
                                          size: 20,
                                          color: isChecked ? AppTheme.saffron : muted,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            opt.name,
                                            style: TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: isChecked ? FontWeight.w700 : FontWeight.w500,
                                              color: ink,
                                            ),
                                          ),
                                        ),
                                        if (opt.extraPrice > 0)
                                          Text(
                                            '+ ${AppFormatters.formatPkr(opt.extraPrice)}',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                              color: isDark ? AppTheme.amberWarm : AppTheme.crimsonPrice,
                                            ),
                                          )
                                        else
                                          Text(
                                            'Free',
                                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: muted),
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              }),
                            ],
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 14),
                    // Stitch Note Card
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
                          Text('Note', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: ink)),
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
                            if (item.hasSpiceLevel) 'Spice: $_spiceLevel',
                            if (rawNote.isNotEmpty) rawNote,
                          ];
                          final addonsPayload = _buildSelectedAddonPayload(item);
                          context.read<CartProvider>().addItem(
                                item,
                                quantity: _qty,
                                notes: noteParts.isNotEmpty ? noteParts.join(' · ') : null,
                                selectedAddons: addonsPayload,
                              );
                          final extras = <String>[
                            if (item.hasSpiceLevel) _spiceLevel,
                            if (addonsPayload.isNotEmpty) '${addonsPayload.length} add-on${addonsPayload.length > 1 ? 's' : ''}',
                          ];
                          final extraSuffix = extras.isNotEmpty ? ' (${extras.join(', ')})' : '';
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              SnackBar(
                                content: Text('Added $_qty × ${item.name}$extraSuffix'),
                                action: SnackBarAction(
                                  label: 'Cart',
                                  textColor: AppTheme.amberWarm,
                                  onPressed: () => context.push('/cart'),
                                ),
                              ),
                            );
                        },
                        child: Text(
                          '${s.addToCart} · ${AppFormatters.formatPkr((item.displayPrice + _addonsUnitExtra(item)) * _qty)}',
                        ),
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
